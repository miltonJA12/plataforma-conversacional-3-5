import json
import os
import re
import ssl
from pathlib import Path

import pymysql

# PRACTICA 3.5 - DATOS DEMO
# Solo admite los cinco INSERT IGNORE esperados.

EXPECTED = {
    "usuarios": 1,
    "temas": 5,
    "conversaciones": 2,
    "mensajes": 8,
    "eventos": 2,
    "ws_conexiones": 0,
}

INSERT_TABLES = {
    "usuarios",
    "temas",
    "conversaciones",
    "mensajes",
    "eventos",
}


def response(status, payload):
    return {
        "statusCode": status,
        "headers": {
            "Content-Type": "application/json"
        },
        "body": json.dumps(
            payload,
            ensure_ascii=False
        ),
    }


def lambda_handler(event, context):
    sql_file = Path(__file__).with_name(
        "02_datos_prueba.sql"
    )

    content = sql_file.read_text(
        encoding="utf-8-sig"
    )

    # Quitar comentarios de linea.
    lines = [
        line for line in content.splitlines()
        if not line.lstrip().startswith("--")
    ]

    statements = [
        statement.strip()
        for statement in "\n".join(lines).split(";")
        if statement.strip()
    ]

    inserts = []
    found = []

    for statement in statements:
        match = re.match(
            r"(?is)^INSERT\s+IGNORE\s+INTO\s+`?(\w+)`?\b",
            statement
        )

        if match:
            table = match.group(1)

            if table not in INSERT_TABLES:
                return response(400, {
                    "ok": False,
                    "mensaje": "Tabla no autorizada"
                })

            found.append(table)
            inserts.append(statement)

        elif not re.match(
            r"(?is)^(USE\s+plataforma_conversacional"
            r"|SET\s+time_zone|SELECT\b)",
            statement
        ):
            return response(400, {
                "ok": False,
                "mensaje": "SQL no autorizado"
            })

    if len(inserts) != 5 or set(found) != INSERT_TABLES:
        return response(400, {
            "ok": False,
            "mensaje": "Se esperaban cinco INSERT IGNORE"
        })

    host = os.environ.get("DB_HOST")
    user = os.environ.get("DB_USER")
    password = os.environ.get("DB_PASSWORD")

    if not all((host, user, password)):
        return response(500, {
            "ok": False,
            "mensaje": "Faltan variables MySQL"
        })

    cert = Path(__file__).with_name(
        "global-bundle.pem"
    )

    ssl_context = ssl.create_default_context(
        cafile=str(cert)
    )

    try:
        with pymysql.connect(
            host=host,
            port=int(os.environ.get("DB_PORT", "3306")),
            user=user,
            password=password,
            database="plataforma_conversacional",
            ssl=ssl_context,
            connect_timeout=8,
            read_timeout=8,
            write_timeout=8,
            autocommit=False,
        ) as connection:

            with connection.cursor() as cursor:
                cursor.execute(
                    "SET time_zone = '+00:00'"
                )

                def counts():
                    result = {}

                    for table in EXPECTED:
                        cursor.execute(
                            f"SELECT COUNT(*) FROM `{table}`"
                        )
                        result[table] = cursor.fetchone()[0]

                    return result

                before = counts()

                if before == EXPECTED:
                    return response(200, {
                        "ok": True,
                        "mensaje": "Datos DEMO ya existentes",
                        "conteos": before,
                    })

                if any(before.values()):
                    return response(409, {
                        "ok": False,
                        "mensaje": "Existen datos previos. No se modifico nada.",
                        "conteos": before,
                    })

                try:
                    for statement in inserts:
                        cursor.execute(statement)

                    after = counts()

                    if after != EXPECTED:
                        connection.rollback()

                        return response(500, {
                            "ok": False,
                            "mensaje": "Conteos incorrectos; rollback",
                            "conteos": after,
                        })

                    connection.commit()

                except Exception:
                    connection.rollback()
                    raise

                return response(200, {
                    "ok": True,
                    "mensaje": "Datos DEMO insertados",
                    "conteos": after,
                })

    except pymysql.MySQLError as error:
        code = (
            error.args[0]
            if error.args
            and isinstance(error.args[0], int)
            else None
        )

        print("Error MySQL:", code)

        return response(500, {
            "ok": False,
            "mensaje": "Error de MySQL",
            "codigo_mysql": code,
        })

    except Exception as error:
        print(
            "Error de instalacion:",
            type(error).__name__
        )

        return response(500, {
            "ok": False,
            "mensaje": "No se pudieron cargar los datos",
            "tipo_error": type(error).__name__,
        })