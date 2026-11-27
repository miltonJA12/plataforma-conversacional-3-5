import base64
import hmac
import json
import os
import re
import ssl
from pathlib import Path
from uuid import UUID, uuid4

import pymysql
from pymysql.cursors import DictCursor


DATABASE = "plataforma_conversacional"


def responder(status, datos):
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json",
            "Cache-Control": "no-store"
        },
        "body": json.dumps(
            datos,
            ensure_ascii=False,
            default=str
        )
    }


def autorizado(event):
    headers = event.get("headers") or {}

    token = next(
        (
            str(valor)
            for clave, valor in headers.items()
            if clave.lower() == "x-lab-key"
        ),
        ""
    )

    esperado = os.environ.get("LAB_API_KEY", "")

    if not esperado:
        return None

    return hmac.compare_digest(token, esperado)


def exigir_autorizacion(event):
    permiso = autorizado(event)

    if permiso is None:
        return responder(503, {
            "ok": False,
            "mensaje": "Falta configurar LAB_API_KEY"
        })

    if not permiso:
        return responder(401, {
            "ok": False,
            "mensaje": "No autorizado"
        })

    return None


def conectar():
    certificado = Path(__file__).with_name(
        "global-bundle.pem"
    )

    tls = ssl.create_default_context(
        cafile=str(certificado)
    )

    return pymysql.connect(
        host=os.environ["DB_HOST"],
        port=int(os.environ.get("DB_PORT", "3306")),
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=DATABASE,
        ssl=tls,
        cursorclass=DictCursor,
        connect_timeout=8,
        read_timeout=10,
        write_timeout=10,
        autocommit=True
    )


def procedimiento(cursor, sentencia, parametros=()):
    cursor.execute(sentencia, parametros)

    conjuntos = []

    while True:
        if cursor.description:
            conjuntos.append(cursor.fetchall())

        if not cursor.nextset():
            break

    return conjuntos


def numero(query, nombre, defecto, minimo, maximo):
    valor = int(query.get(nombre, defecto))

    if not minimo <= valor <= maximo:
        raise ValueError(nombre)

    return valor


def obtener_json(event):
    body = event.get("body")

    if isinstance(body, dict):
        return body

    if not isinstance(body, str):
        raise ValueError("BODY_INVALIDO")

    if event.get("isBase64Encoded"):
        body = base64.b64decode(
            body, validate=True
        ).decode("utf-8")

    datos = json.loads(body)

    if not isinstance(datos, dict):
        raise ValueError("JSON_INVALIDO")

    return datos


def preparar_creacion(event):
    try:
        datos = obtener_json(event)

        tema_id = datos.get("tema_id")
        titulo = datos.get("titulo")

        if (
            isinstance(tema_id, bool)
            or not isinstance(tema_id, int)
            or not 1 <= tema_id <= 65535
        ):
            raise ValueError("TEMA_INVALIDO")

        if not isinstance(titulo, str):
            raise ValueError("TITULO_INVALIDO")

        titulo = titulo.strip()

        if not 1 <= len(titulo) <= 180:
            raise ValueError("TITULO_INVALIDO")

        return tema_id, titulo, None

    except Exception:
        return None, None, responder(400, {
            "ok": False,
            "mensaje": "JSON, tema_id o titulo invalidos"
        })


def lambda_handler(event, context):
    event = event or {}

    metodo = (
        (event.get("requestContext") or {})
        .get("http", {})
        .get("method")
        or event.get("httpMethod")
        or "GET"
    ).upper()

    ruta = (
        event.get("rawPath")
        or event.get("path")
        or "/health"
    )

    # ----------------------------------------
    # RUTA PUBLICA DE SALUD
    # ----------------------------------------
    if metodo == "GET" and ruta == "/health":
        return responder(200, {
            "ok": True,
            "servicio": "pc35-data",
            "api": "REST",
            "version": "3.5"
        })

    # ----------------------------------------
    # CREAR CONVERSACION - PRIVADO
    # ----------------------------------------
    if metodo == "POST" and ruta == "/conversaciones":
        error_auth = exigir_autorizacion(event)

        if error_auth is not None:
            return error_auth

        tema_id, titulo, error = preparar_creacion(event)

        if error is not None:
            return error

        nuevo_id = str(uuid4())

        try:
            with conectar() as conexion:
                with conexion.cursor() as cursor:
                    cursor.execute(
                        "SET time_zone = '+00:00'"
                    )

                    conjuntos = procedimiento(
                        cursor,
                        "CALL sp_pc35_crear_conversacion(%s,%s,%s)",
                        (nuevo_id, tema_id, titulo)
                    )

                    if not conjuntos or not conjuntos[0]:
                        return responder(500, {
                            "ok": False,
                            "mensaje": "No se recibio la conversacion"
                        })

                    conversacion = conjuntos[0][0]

            return responder(201, {
                "ok": True,
                "mensaje": "Conversacion creada",
                "datos": conversacion
            })

        except pymysql.MySQLError as error:
            codigo = (
                error.args[0]
                if error.args
                and isinstance(error.args[0], int)
                else None
            )

            print("Error MySQL:", codigo)

            if codigo == 1644:
                return responder(400, {
                    "ok": False,
                    "mensaje": "Tema o datos invalidos"
                })

            return responder(500, {
                "ok": False,
                "mensaje": "Error creando conversacion",
                "codigo_mysql": codigo
            })

        except Exception as error:
            print(
                "Error interno:",
                type(error).__name__
            )

            return responder(500, {
                "ok": False,
                "mensaje": "Error interno"
            })

    # ----------------------------------------
    # ========================================
    # PREPARAR MENSAJE PARA N8N
    # POST /internal/messages/prepare
    # ========================================
    if metodo == "POST" and ruta == "/internal/messages/prepare":

        error_auth = exigir_autorizacion(event)

        if error_auth is not None:
            return error_auth

        try:
            datos = obtener_json(event)

            conversation_id = datos.get("conversation_id")
            request_id = datos.get("request_id")
            pregunta = datos.get("pregunta")
            historial_limit = datos.get("historial_limit", 20)

            if not isinstance(conversation_id, str):
                raise ValueError("CONVERSATION_ID")

            if not isinstance(request_id, str):
                raise ValueError("REQUEST_ID")

            conversation_id = str(UUID(conversation_id))
            request_id = str(UUID(request_id))

            if not isinstance(pregunta, str):
                raise ValueError("PREGUNTA")

            pregunta = pregunta.strip()

            if not 1 <= len(pregunta) <= 4000:
                raise ValueError("PREGUNTA")

            if (
                isinstance(historial_limit, bool)
                or not isinstance(historial_limit, int)
                or not 1 <= historial_limit <= 100
            ):
                raise ValueError("HISTORIAL_LIMIT")

        except (ValueError, TypeError, KeyError):
            return responder(400, {
                "ok": False,
                "mensaje": "Datos del mensaje invalidos"
            })

        try:
            with conectar() as conexion:
                with conexion.cursor() as cursor:

                    cursor.execute(
                        "SET time_zone = '+00:00'"
                    )

                    conjuntos = procedimiento(
                        cursor,
                        "CALL sp_pc35_preparar_mensaje(%s,%s,%s,%s)",
                        (
                            conversation_id,
                            request_id,
                            pregunta,
                            historial_limit
                        )
                    )

            if not conjuntos or not conjuntos[0]:
                return responder(500, {
                    "ok": False,
                    "mensaje": "MySQL no devolvio informacion"
                })

            informacion = conjuntos[0][0]

            historial = (
                conjuntos[1]
                if len(conjuntos) > 1
                else []
            )

            return responder(200, {
                "ok": True,
                "mensaje": "Mensaje preparado",
                "datos": informacion,
                "historial": historial
            })

        except pymysql.MySQLError as error:
            codigo = (
                error.args[0]
                if error.args
                and isinstance(error.args[0], int)
                else None
            )

            detalle = (
                str(error.args[1])
                if len(error.args) > 1
                else ""
            )

            print("Error MySQL:", codigo)

            if codigo == 1644:
                if "CONVERSATION_NOT_FOUND" in detalle:
                    return responder(404, {
                        "ok": False,
                        "mensaje": "Conversacion no encontrada o inactiva"
                    })

                if "REQUEST_ID_CONFLICT" in detalle:
                    return responder(409, {
                        "ok": False,
                        "mensaje": "Request ID utilizado con otros datos"
                    })

                return responder(400, {
                    "ok": False,
                    "mensaje": "Datos rechazados por MySQL"
                })

            return responder(500, {
                "ok": False,
                "mensaje": "Error al preparar mensaje",
                "codigo_mysql": codigo
            })

        except Exception as error:
            print(
                "Error interno:",
                type(error).__name__
            )

            return responder(500, {
                "ok": False,
                "mensaje": "Error interno preparando mensaje"
            })

    # ============================================
    # CONSULTAR ESTADO Y COMPLETAR MENSAJE
    # Rutas privadas para n8n
    # ============================================

    if metodo == "POST" and ruta in (
        "/internal/messages/status",
        "/internal/messages/complete"
    ):

        error_auth = exigir_autorizacion(event)

        if error_auth is not None:
            return error_auth

        completar = ruta == "/internal/messages/complete"

        try:
            datos = obtener_json(event)

            conversation_id = str(
                UUID(datos["conversation_id"])
            )

            request_id = str(
                UUID(datos["request_id"])
            )

            if completar:
                respuesta_ia = datos.get("respuesta")
                modelo = datos.get("modelo", "no_especificado")

                if (
                    not isinstance(respuesta_ia, str)
                    or not 1 <= len(respuesta_ia.strip()) <= 16000
                ):
                    raise ValueError("RESPUESTA_INVALIDA")

                if (
                    not isinstance(modelo, str)
                    or not 1 <= len(modelo.strip()) <= 120
                ):
                    raise ValueError("MODELO_INVALIDO")

                parametros = (
                    conversation_id,
                    request_id,
                    respuesta_ia.strip(),
                    modelo.strip()
                )

                sentencia = (
                    "CALL sp_pc35_completar_mensaje(%s,%s,%s,%s)"
                )

            else:
                parametros = (
                    conversation_id,
                    request_id
                )

                sentencia = (
                    "CALL sp_pc35_estado_solicitud(%s,%s)"
                )

        except (ValueError, TypeError, KeyError):
            return responder(400, {
                "ok": False,
                "mensaje": "Datos de solicitud invalidos"
            })

        try:
            with conectar() as conexion:
                with conexion.cursor() as cursor:
                    cursor.execute(
                        "SET time_zone = '+00:00'"
                    )

                    conjuntos = procedimiento(
                        cursor,
                        sentencia,
                        parametros
                    )

            if not conjuntos or not conjuntos[0]:
                return responder(
                    500 if completar else 404,
                    {
                        "ok": False,
                        "mensaje": (
                            "No se recibio confirmacion"
                            if completar
                            else "Solicitud no encontrada"
                        )
                    }
                )

            return responder(200, {
                "ok": True,
                "mensaje": (
                    "Mensaje completado"
                    if completar
                    else "Estado consultado"
                ),
                "datos": conjuntos[0][0]
            })

        except pymysql.MySQLError as error:
            codigo = (
                error.args[0]
                if error.args
                and isinstance(error.args[0], int)
                else None
            )

            detalle = (
                str(error.args[1])
                if len(error.args) > 1
                else ""
            )

            print("Error MySQL:", codigo)

            if codigo == 1644:
                if "REQUEST_NOT_FOUND" in detalle:
                    return responder(404, {
                        "ok": False,
                        "mensaje": "Solicitud no encontrada"
                    })

                if "REQUEST_NOT_COMPLETABLE" in detalle:
                    return responder(409, {
                        "ok": False,
                        "mensaje": "Solicitud no completable"
                    })

                return responder(400, {
                    "ok": False,
                    "mensaje": "Solicitud rechazada por MySQL"
                })

            return responder(500, {
                "ok": False,
                "mensaje": "Error ejecutando procedimiento"
            })

        except Exception as error:
            print(
                "Error interno:",
                type(error).__name__
            )

            return responder(500, {
                "ok": False,
                "mensaje": "Error interno"
            })

    # RUTAS GET
    # ----------------------------------------
    if metodo != "GET":
        return responder(405, {
            "ok": False,
            "mensaje": "Metodo no permitido"
        })

    query = event.get("queryStringParameters") or {}

    consultas = {
        "/temas": "CALL sp_pc35_listar_temas()",
        "/monitor/resumen": "CALL sp_pc35_resumen_monitor()",
        "/monitor/temas": "CALL sp_pc35_resumen_temas()"
    }

    sentencia = consultas.get(ruta)
    parametros = ()

    # Historial privado
    if sentencia is None and (
        ruta == "/conversaciones"
        or ruta.startswith("/conversaciones/")
    ):
        error_auth = exigir_autorizacion(event)

        if error_auth is not None:
            return error_auth

        try:
            if ruta == "/conversaciones":
                limite = numero(
                    query, "limit", 20, 1, 50
                )
                offset = numero(
                    query, "offset", 0, 0, 10000
                )

                sentencia = (
                    "CALL sp_pc35_listar_conversaciones(%s,%s)"
                )
                parametros = (limite, offset)

            else:
                detalle = re.fullmatch(
                    r"/conversaciones/([^/]+)(/mensajes)?",
                    ruta
                )

                if not detalle:
                    return responder(404, {
                        "ok": False,
                        "mensaje": "Ruta no encontrada"
                    })

                identificador = str(
                    UUID(detalle.group(1))
                )

                if detalle.group(2):
                    limite = numero(
                        query, "limit", 30, 1, 50
                    )
                    offset = numero(
                        query, "offset", 0, 0, 10000
                    )

                    sentencia = (
                        "CALL sp_pc35_listar_mensajes(%s,%s,%s)"
                    )
                    parametros = (
                        identificador, limite, offset
                    )

                else:
                    sentencia = (
                        "CALL sp_pc35_obtener_conversacion(%s)"
                    )
                    parametros = (identificador,)

        except (ValueError, TypeError):
            return responder(400, {
                "ok": False,
                "mensaje": "Parametros invalidos"
            })

    if sentencia is None:
        return responder(404, {
            "ok": False,
            "mensaje": "Ruta no encontrada"
        })

    try:
        with conectar() as conexion:
            with conexion.cursor() as cursor:
                cursor.execute(
                    "SET time_zone = '+00:00'"
                )

                conjuntos = procedimiento(
                    cursor, sentencia, parametros
                )

                datos = {
                    "ok": True,
                    "datos": conjuntos[0] if conjuntos else []
                }

                if len(conjuntos) > 1:
                    datos["resultados"] = conjuntos

                return responder(200, datos)

    except pymysql.MySQLError as error:
        codigo = (
            error.args[0]
            if error.args
            and isinstance(error.args[0], int)
            else None
        )

        print("Error MySQL:", codigo)

        return responder(500, {
            "ok": False,
            "mensaje": "Error consultando MySQL",
            "codigo_mysql": codigo
        })

    except Exception as error:
        print("Error:", type(error).__name__)

        return responder(500, {
            "ok": False,
            "mensaje": "Error interno"
        })