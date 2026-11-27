-- 02_datos_prueba.sql | Practica 3.5 Plataforma conversacional

-- Ejecutar DESPUES de 01_esquema.sql. Solo datos ficticios de laboratorio.

USE plataforma_conversacional;

SET time_zone = '+00:00';

INSERT IGNORE INTO usuarios (id, nombre) VALUES (1, 'Usuario Demo');

INSERT IGNORE INTO temas (id, clave, nombre) VALUES

 (1, 'ia', 'Inteligencia artificial'),

 (2, 'redes', 'Redes'),

 (3, 'programacion', 'Programación'),

 (4, 'bases_datos', 'Bases de datos'),

 (5, 'iot', 'Internet de las cosas');

-- DOS conversaciones del MISMO y UNICO usuario (id=1).

INSERT IGNORE INTO conversaciones

 (id, usuario_id, tema_id, titulo, estado, creada_en) VALUES

 ('11111111-1111-4111-8111-111111111111', 1, 2,

  'Conceptos de VPC', 'activa', UTC_TIMESTAMP(6) - INTERVAL 90 MINUTE),

 ('22222222-2222-4222-8222-222222222222', 1, 5,

  'Sensores para IoT', 'activa', UTC_TIMESTAMP(6) - INTERVAL 45 MINUTE);

INSERT IGNORE INTO mensajes

 (id, conversacion_id, rol, contenido, request_id, estado, creado_en) VALUES

 (1001,'11111111-1111-4111-8111-111111111111','user',

  '¿Qué es una VPC?', 'aaaaaaa1-aaaa-4aaa-8aaa-aaaaaaaaaaa1',

  'completado', UTC_TIMESTAMP(6) - INTERVAL 88 MINUTE),

 (1002,'11111111-1111-4111-8111-111111111111','assistant',

  'Una VPC es una red virtual privada aislada dentro de AWS.', NULL,

  'completado', UTC_TIMESTAMP(6) - INTERVAL 87 MINUTE),

 (1003,'11111111-1111-4111-8111-111111111111','user',

  '¿Cómo conecto dos de ellas?', 'aaaaaaa2-aaaa-4aaa-8aaa-aaaaaaaaaaa2',

  'completado', UTC_TIMESTAMP(6) - INTERVAL 86 MINUTE),

 (1004,'11111111-1111-4111-8111-111111111111','assistant',

  'Puedes usar VPC Peering si las redes no tienen CIDR superpuestos.', NULL,

  'completado', UTC_TIMESTAMP(6) - INTERVAL 85 MINUTE),

 (1005,'22222222-2222-4222-8222-222222222222','user',

  '¿Para qué sirve un sensor ultrasónico?', 'bbbbbbb1-bbbb-4bbb-8bbb-bbbbbbbbbbb1',

  'completado', UTC_TIMESTAMP(6) - INTERVAL 43 MINUTE),

 (1006,'22222222-2222-4222-8222-222222222222','assistant',

  'Permite estimar distancia a un objeto mediante el tiempo de eco.', NULL,

  'completado', UTC_TIMESTAMP(6) - INTERVAL 42 MINUTE),

 (1007,'22222222-2222-4222-8222-222222222222','user',

  '¿Cómo lo aplico a un carro IoT?', 'bbbbbbb2-bbbb-4bbb-8bbb-bbbbbbbbbbb2',

  'completado', UTC_TIMESTAMP(6) - INTERVAL 41 MINUTE),

 (1008,'22222222-2222-4222-8222-222222222222','assistant',

  'Puedes detener el vehículo cuando la distancia medida sea menor al umbral.', NULL,

  'completado', UTC_TIMESTAMP(6) - INTERVAL 40 MINUTE);

INSERT IGNORE INTO eventos

 (id, conversacion_id, tipo, metadatos, creado_en) VALUES

 (9001,'11111111-1111-4111-8111-111111111111',

  'conversation.created', JSON_OBJECT('origen','demo'),

  UTC_TIMESTAMP(6) - INTERVAL 90 MINUTE),

 (9002,'22222222-2222-4222-8222-222222222222',

  'conversation.created', JSON_OBJECT('origen','demo'),

  UTC_TIMESTAMP(6) - INTERVAL 45 MINUTE);

-- Esperado en una base NUEVA: 1 usuario, 5 temas, 2 conversaciones,

-- 8 mensajes (4 preguntas, 4 respuestas), 2 eventos, 0 conexiones WebSocket.

SELECT (SELECT COUNT(*) FROM usuarios) AS usuarios,

       (SELECT COUNT(*) FROM temas) AS temas,

       (SELECT COUNT(*) FROM conversaciones) AS conversaciones,

       (SELECT COUNT(*) FROM mensajes) AS mensajes,

       (SELECT COUNT(*) FROM eventos) AS eventos,

       (SELECT COUNT(*) FROM ws_conexiones) AS conexiones_ws;

-- FIN 02_datos_prueba.sql
