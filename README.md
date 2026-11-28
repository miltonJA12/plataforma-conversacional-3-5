# NEXUS TIC | Práctica 3.5 — Plataforma conversacional

**Proyecto académico de Ingeniería en Tecnologías de la Información y Comunicaciones**

**Autor:** Milton Juarez Austria  
**Institución:** Tecnológico Nacional de México  
**Año:** 2026

## Aplicaciones públicas

- **Chat — Aula de consultas:** https://miltonja12.github.io/plataforma-conversacional-3-5/
- **Monitor — Centro de control (repositorio independiente):** https://miltonja12.github.io/nexus-tic-monitor-3-5/
- **Repositorio de Monitor:** https://github.com/miltonJA12/nexus-tic-monitor-3-5

## Descripción

NEXUS TIC es un laboratorio académico que integra una interfaz web conversacional con inteligencia artificial, orquestación visual, funciones serverless, almacenamiento privado de demostración y un tablero de seguimiento en tiempo real.

El Chat permite enviar preguntas de tecnología a n8n mediante un Webhook HTTPS. El flujo consulta AWS Lambda por medio de API Gateway, recupera el contexto previo desde Amazon RDS MySQL, solicita la respuesta a OpenAI (nodo nativo o Responses API por HTTP Request), guarda el resultado y devuelve la contestación. Después de confirmar el guardado, se envía una notificación WebSocket para que el Monitor actualice sus estadísticas.

## Tecnologías utilizadas

- **Frontend:** HTML5, CSS3 y JavaScript; publicación estática mediante GitHub Pages.
- **Automatización e IA:** n8n Cloud, OpenAI nativo y HTTP Request a Responses API.
- **Backend:** AWS Lambda con Python y Amazon API Gateway HTTP.
- **Persistencia:** Amazon RDS MySQL privado, consultas y procedimientos almacenados.
- **Actualización en vivo:** API Gateway WebSocket, Lambda y notificaciones hacia Monitor.
- **Seguridad de laboratorio:** encabezado interno `X-Lab-Key` entre n8n y Lambda, CORS y credenciales fuera del navegador.

## Estructura del repositorio

```text
backend/  Funciones y material de desarrollo de Lambda
chat/     Archivos de desarrollo de la interfaz conversacional
docs/     Versión publicada en GitHub Pages (Chat)
monitor/  Material de desarrollo del tablero original
sql/      Esquema, datos de prueba, procedimientos y verificaciones
tests/    Casos de prueba del laboratorio
```

> La copia publicada en GitHub Pages del Chat está en `docs/`. El Monitor dispone de su propio repositorio independiente.

## Arquitectura

```text
Chat (GitHub Pages)
  → Webhook n8n
  → API Gateway HTTP → AWS Lambda Python → RDS MySQL privado
  → n8n / OpenAI (nativo o Responses API)
  → Lambda guarda el mensaje y confirma la operación
  → n8n responde al Chat y envía metadatos WebSocket
  → Monitor (GitHub Pages) actualiza el resumen vía REST
```

## Alcance y seguridad

El proyecto se diseñó únicamente como **demostración académica**. Los datos son ficticios y compartidos; no hay autenticación de visitantes. No introducir información personal, credenciales ni secretos. Los endpoints publicados no deben considerarse una arquitectura preparada para producción. Al terminar la evaluación deben desactivarse los recursos innecesarios para controlar costos.

## Autor y créditos

**Milton Juarez Austria**  
Ingeniería en Tecnologías de la Información y Comunicaciones  
**Tecnológico Nacional de México · 2026**
