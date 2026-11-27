# Práctica 3.5 — Plataforma conversacional (DEMO)

Material inicial preparado a partir del documento proporcionado por el estudiante.
Esta carpeta puede vivir dentro de `nexus-aula-vr` sin modificar la aplicación VR existente.
No incluye servicios AWS/n8n configurados ni una plataforma funcional todavía.

## Estructura

- `sql/`: anexos SQL originales del documento (6 tablas y 15 procedimientos).
- `backend/lambda_data/`: primer ejemplo de Lambda con `GET /health` (sin RDS todavía).
- `backend/lambda_ws/`: reservado para conexiones WebSocket dentro de VPC.
- `backend/lambda_ws_notify/`: reservado para notificación fuera de VPC.
- `chat/`: aplicación web independiente (pendiente de implementar).
- `monitor/`: aplicación web independiente (pendiente de implementar).
- `tests/`: evento de prueba para Lambda.
- `docs/`: evidencias de implementación (sin credenciales).

## Orden SQL obligatorio

1. `sql/01_esquema.sql`
2. `sql/02_datos_prueba.sql`
3. `sql/04_procedimientos_almacenados.sql`
4. `sql/03_verificacion.sql`

Los SQL deben ejecutarse en un **RDS MySQL 8 nuevo y privado** desde un cliente autorizado dentro de la VPC. **No** ejecutar contra bases de producción.

Conteos esperados en una BD nueva luego de los datos DEMO: 1 usuario, 5 temas, 2 conversaciones, 8 mensajes, 2 eventos, 0 conexiones WebSocket. Se verifican 15 procedimientos `sp_pc35_*`.

## Arquitectura requerida

Chat (GitHub Pages) → n8n HTTPS → API Gateway HTTP → pc35-data (Lambda VPC) → RDS MySQL 8 → OpenAI mediante n8n → Lambda confirma COMMIT → n8n notifica a `pc35-ws-notify` fuera de VPC → API Gateway WebSocket → Monitor.

Chat y Monitor serán sitios estáticos independientes y, según rúbrica, deben entregarse en repositorios y URLs de GitHub Pages separados. Esta carpeta es **solo el espacio de desarrollo inicial**.

## Seguridad y presupuesto

- No incluir contraseñas SQL, claves OpenAI ni X-Lab-Key en GitHub, HTML, JS o capturas.
- El monitor es DEMO público y no tiene login; nunca introducir datos reales.
- RDS no debe tener acceso público; SG 3306 solo desde Lambda/cliente privado autorizado.
- Antes de crear recursos AWS, comprobar presupuesto y costos; el uso de RDS, EC2, NAT y endpoints puede generar cargos.
- Mantener los servicios hasta evaluación y planear su limpieza.
