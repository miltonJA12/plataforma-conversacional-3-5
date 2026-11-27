import json
import os
import re
import ssl
from pathlib import Path

import pymysql

DB = "plataforma_conversacional"

EXPECTED = {
    "sp_pc35_listar_temas",
    "sp_pc35_crear_conversacion",
    "sp_pc35_listar_conversaciones",
    "sp_pc35_obtener_conversacion",
    "sp_pc35_listar_mensajes",
    "sp_pc35_preparar_mensaje",
    "sp_pc35_estado_solicitud",
    "sp_pc35_completar_mensaje",
    "sp_pc35_resumen_monitor",
    "sp_pc35_resumen_temas",
    "sp_pc35_monitor_conversaciones",
    "sp_pc35_ws_conectar",
    "sp_pc35_ws_desconectar",
    "sp_pc35_ws_listar_activas",
    "sp_pc35_ws_limpiar_expiradas",
}


def response(code, data):
    return {
        "statusCode": code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(data, ensure_ascii=False),
    }


def parse_procedures(path):
    text = path.read_text(encoding="utf-8-sig")

    sections = re.split(
        r"(?im)^[ \t]*DELIMITER[ \t]+\$\$[ \t]*\r?$",
        text,
        maxsplit=1,
    )

    if len(sections) != 2:
        raise ValueError("No se encontro DELIMITER $$")

    end_sections = re.split(
        r"(?im)^[ \t]*DELIMITER[ \t]+;[ \t]*\r?$",
        sections[1],
        maxsplit=1,
    )

    if len(end_sections) != 2:
        raise ValueError("No se encontro DELIMITER ;")

    # Solamente procesar la zona entre delimitadores.
    # No ejecutar CALL ni SHOW posteriores.
    statements = [
        item.strip()
        for item in end_sections[0].split("$$")
        if item.strip()
    ]

    creates = []
    drops = []

    for statement in statements:
        create = re.match(
            r"(?is)^CREATE\s+PROCEDURE\s+`?(\w+)`?\s*\(",
            statement,
        )

        drop = re.fullmatch(
            r"(?is)DROP\s+PROCEDURE\s+IF\s+EXISTS\s+`?(\w+)`?",
            statement,
        )

        if create:
            creates.append((create.group(1), statement))

        elif drop:
            drops.append(drop.group(1))

        else:
            raise ValueError(
                "Instruccion no permitida en el script"
            )

    names = [name for name, _ in creates]

    if (
        len(creates) != 15
        or len(drops) != 15
        or len(set(names)) != 15
        or set(names) != EXPECTED
        or set(drops) != EXPECTED
    ):
        raise ValueError(
            "El archivo no contiene las 15 definiciones esperadas"
        )

    return creates


def mysql_error_code(error):
    if error.args and isinstance(error.args[0], int):
        return error.args[0]
    return None


def lambda_handler(event, context):
    try:
        archivo = Path(__file__).with_name(
            "04_procedimientos_almacenados.sql"
        )

        procedures = parse_procedures(archivo)

        host = os.environ.get("DB_HOST")
        user = os.environ.get("DB_USER")
        password = os.environ.get("DB_PASSWORD")
        port = int(os.environ.get("DB_PORT", "3306"))

        if not all((host, user, password)):
            return response(500, {
                "ok": False,
                "mensaje": "Faltan variables MySQL",
            })

        cert = Path(__file__).with_name(
            "global-bundle.pem"
        )

        tls = ssl.create_default_context(
            cafile=str(cert)
        )

        with pymysql.connect(
            host=host,
            port=port,
            user=user,
            password=password,
            database=DB,
            ssl=tls,
            connect_timeout=8,
            read_timeout=10,
            write_timeout=10,
            autocommit=True,
        ) as connection:

            with connection.cursor() as cursor:
                cursor.execute(
                    "SET time_zone = '+00:00'"
                )

                def existing_procedures():
                    cursor.execute(
                        """
                        SELECT ROUTINE_NAME
                        FROM information_schema.ROUTINES
                        WHERE ROUTINE_SCHEMA = %s
                        AND ROUTINE_TYPE = 'PROCEDURE'
                        """,
                        (DB,),
                    )

                    return {
                        row[0] for row in cursor.fetchall()
                    }

                existing = existing_procedures()
                found = existing.intersection(EXPECTED)

                if found == EXPECTED:
                    return response(200, {
                        "ok": True,
                        "mensaje": "Los 15 procedimientos ya existen",
                        "total": 15,
                        "procedimientos": sorted(found),
                    })

                if found:
                    return response(409, {
                        "ok": False,
                        "mensaje": (
                            "Hay procedimientos preexistentes. "
                            "No se reemplazo ninguno."
                        ),
                        "existentes": sorted(found),
                        "faltantes": sorted(EXPECTED - found),
                    })

                created = []

                for name, statement in procedures:
                    try:
                        # Ejecutar CREATE completo.
                        # No ejecutar DROP.
                        cursor.execute(statement)
                        created.append(name)

                    except pymysql.MySQLError as error:
                        print(
                            "Error al crear:",
                            name,
                            mysql_error_code(error),
                        )

                        return response(500, {
                            "ok": False,
                            "mensaje": "Error creando procedimiento",
                            "procedimiento": name,
                            "codigo_mysql": mysql_error_code(error),
                            "creados_antes_del_error": created,
                        })

                final = existing_procedures()
                installed = final.intersection(EXPECTED)

                return response(
                    200 if installed == EXPECTED else 500,
                    {
                        "ok": installed == EXPECTED,
                        "mensaje": (
                            "Procedimientos instalados"
                            if installed == EXPECTED
                            else "Instalacion incompleta"
                        ),
                        "total": len(installed),
                        "procedimientos": sorted(installed),
                    },
                )

    except pymysql.MySQLError as error:
        print(
            "Error MySQL:",
            mysql_error_code(error),
        )

        return response(500, {
            "ok": False,
            "mensaje": "Error de conexion MySQL",
            "codigo_mysql": mysql_error_code(error),
        })

    except Exception as error:
        print(
            "Error de instalacion:",
            type(error).__name__,
        )

        return response(500, {
            "ok": False,
            "mensaje": "Error preparando procedimientos",
            "tipo_error": type(error).__name__,
        })