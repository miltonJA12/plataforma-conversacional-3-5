-- 03_verificacion.sql | Consultas de comprobacion

USE plataforma_conversacional;

SET time_zone = '+00:00';

SELECT COUNT(*) AS total_usuarios FROM usuarios; -- 1 en base limpia

SELECT COUNT(*) AS total_conversaciones FROM conversaciones; -- 2

SELECT COUNT(*) AS total_mensajes FROM mensajes; -- 8

SELECT SUM(rol='user') AS preguntas, SUM(rol='assistant') AS respuestas

  FROM mensajes;

SELECT t.id AS tema_id,t.nombre AS tema,COUNT(c.id) AS conversaciones

  FROM temas t LEFT JOIN conversaciones c ON c.tema_id=t.id

  GROUP BY t.id,t.nombre ORDER BY t.id;

SELECT DATE(creado_en) AS fecha_utc,COUNT(*) AS mensajes

  FROM mensajes GROUP BY DATE(creado_en) ORDER BY fecha_utc DESC;

SELECT c.id,c.titulo,t.nombre AS tema,u.nombre AS usuario,

       c.creada_en,c.actualizada_en,

       (SELECT COUNT(*) FROM mensajes m WHERE m.conversacion_id=c.id) AS mensajes

  FROM conversaciones c

  JOIN temas t ON t.id=c.tema_id

  JOIN usuarios u ON u.id=c.usuario_id

  ORDER BY c.actualizada_en DESC;

SELECT m.id,m.rol,m.contenido,m.estado,m.creado_en

  FROM mensajes m

 WHERE m.conversacion_id='11111111-1111-4111-8111-111111111111'

 ORDER BY m.creado_en,m.id;

-- Todas las conversaciones deben pertenecer al usuario 1.

SELECT COUNT(*) AS conversaciones_de_otro_usuario

  FROM conversaciones WHERE usuario_id <> 1;

SHOW PROCEDURE STATUS WHERE Db='plataforma_conversacional'; -- 15 tras script 04

-- FIN 03_verificacion.sql
