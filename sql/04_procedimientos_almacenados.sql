-- 04_procedimientos_almacenados.sql

-- Practica 3.5 Plataforma conversacional | MySQL 8 / Amazon RDS

-- Ejecutar despues de 01_esquema.sql y 02_datos_prueba.sql.

-- Modalidad DEMO: UN usuario fijo (id=1) para todas las conversaciones; Monitor publico sin usuarios.

-- Las rutas internas son autenticadas por Lambda mediante X-Lab-Key ANTES de CALL.

-- Cada CALL debe ejecutar con una conexion de Lambda y SET time_zone = '+00:00'.

-- Usa el esquema simplificado de 6 tablas (Anexo A, version de un solo usuario).

-- Para ejecutar desde mysql CLI: mysql -h <ENDPOINT> -u <USUARIO> -p --ssl-mode=REQUIRED < 04_procedimientos_almacenados.sql

USE plataforma_conversacional;

SET time_zone = '+00:00';

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_pc35_listar_temas$$

CREATE PROCEDURE sp_pc35_listar_temas()

READS SQL DATA

BEGIN

    SELECT id, clave, nombre FROM temas ORDER BY id;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_crear_conversacion$$

CREATE PROCEDURE sp_pc35_crear_conversacion(

    IN p_id CHAR(36), IN p_tema_id SMALLINT UNSIGNED, IN p_titulo VARCHAR(180)

)

MODIFIES SQL DATA

BEGIN

    DECLARE v_existe INT DEFAULT 0;

    DECLARE v_evento BIGINT UNSIGNED;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_id IS NULL OR p_id NOT REGEXP '^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[1-8][[:xdigit:]]{3}-[89abAB][[:xdigit:]]{3}-[[:xdigit:]]{12}$' THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_CONVERSATION_ID';

    END IF;

    IF p_titulo IS NULL OR CHAR_LENGTH(TRIM(p_titulo)) = 0 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_TITLE';

    END IF;

    SELECT COUNT(*) INTO v_existe FROM temas WHERE id = p_tema_id;

    IF v_existe <> 1 THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_TOPIC'; END IF;

    START TRANSACTION;

        INSERT INTO conversaciones(id,usuario_id,tema_id,titulo)

        VALUES(p_id,1,p_tema_id,TRIM(p_titulo));

        INSERT INTO eventos(conversacion_id,tipo,metadatos)

        VALUES(p_id,'conversation.created',JSON_OBJECT('conversation_id',p_id));

        SET v_evento = LAST_INSERT_ID();

    COMMIT;

    SELECT c.id,c.tema_id,c.titulo,c.estado,c.creada_en,c.actualizada_en,

           v_evento AS event_id

    FROM conversaciones c WHERE c.id = p_id;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_listar_conversaciones$$

CREATE PROCEDURE sp_pc35_listar_conversaciones(IN p_limit INT, IN p_offset INT)

READS SQL DATA

BEGIN

    IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 OR p_offset IS NULL OR p_offset < 0 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_PAGINATION';

    END IF;

    SELECT c.id,c.tema_id,t.nombre AS tema,c.titulo,c.estado,

           c.creada_en,c.actualizada_en,

           (SELECT COUNT(*) FROM mensajes m WHERE m.conversacion_id=c.id) AS total_mensajes

    FROM conversaciones c JOIN temas t ON t.id=c.tema_id

    ORDER BY c.actualizada_en DESC,c.id DESC

    LIMIT p_limit OFFSET p_offset;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_obtener_conversacion$$

CREATE PROCEDURE sp_pc35_obtener_conversacion(IN p_id CHAR(36))

READS SQL DATA

BEGIN

    SELECT c.id,c.tema_id,t.nombre AS tema,c.titulo,c.estado,c.creada_en,c.actualizada_en

    FROM conversaciones c JOIN temas t ON t.id=c.tema_id

    WHERE c.id=p_id;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_listar_mensajes$$

CREATE PROCEDURE sp_pc35_listar_mensajes(

    IN p_conversacion_id CHAR(36), IN p_limit INT, IN p_offset INT

)

READS SQL DATA

BEGIN

    IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 OR p_offset IS NULL OR p_offset < 0 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_PAGINATION';

    END IF;

    SELECT id,conversacion_id,rol,contenido,request_id,estado,creado_en

    FROM mensajes WHERE conversacion_id=p_conversacion_id

    ORDER BY creado_en ASC,id ASC LIMIT p_limit OFFSET p_offset;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_preparar_mensaje$$

CREATE PROCEDURE sp_pc35_preparar_mensaje(

    IN p_conversacion_id CHAR(36), IN p_request_id CHAR(36), IN p_pregunta TEXT,

    IN p_historial_limit INT

)

MODIFIES SQL DATA

BEGIN

    DECLARE v_conversation_found CHAR(36) DEFAULT NULL;

    DECLARE v_id BIGINT UNSIGNED DEFAULT NULL;

    DECLARE v_estado VARCHAR(15) DEFAULT NULL;

    DECLARE v_conversacion CHAR(36) DEFAULT NULL;

    DECLARE v_texto TEXT DEFAULT NULL;

    DECLARE v_evento BIGINT UNSIGNED DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_request_id IS NULL OR p_request_id NOT REGEXP '^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[1-8][[:xdigit:]]{3}-[89abAB][[:xdigit:]]{3}-[[:xdigit:]]{12}$' THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_REQUEST_ID';

    END IF;

    IF p_pregunta IS NULL OR CHAR_LENGTH(TRIM(p_pregunta))=0 OR CHAR_LENGTH(p_pregunta)>4000 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_QUESTION';

    END IF;

    IF p_historial_limit IS NULL OR p_historial_limit < 1 OR p_historial_limit > 100 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_HISTORY_LIMIT';

    END IF;

    START TRANSACTION;

      SELECT id INTO v_conversation_found FROM conversaciones

      WHERE id=p_conversacion_id AND estado='activa' FOR UPDATE;

      IF v_conversation_found IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='CONVERSATION_NOT_FOUND'; END IF;

      SELECT id,conversacion_id,contenido,estado

        INTO v_id,v_conversacion,v_texto,v_estado

      FROM mensajes WHERE request_id=p_request_id FOR UPDATE;

      IF v_id IS NULL THEN

        INSERT INTO mensajes(conversacion_id,rol,contenido,request_id,estado)

        VALUES(p_conversacion_id,'user',TRIM(p_pregunta),p_request_id,'recibido');

        SET v_id=LAST_INSERT_ID();

        SET v_estado='recibido';

        INSERT INTO eventos(conversacion_id,tipo,metadatos)

        VALUES(p_conversacion_id,'message.created',

               JSON_OBJECT('request_id',p_request_id,'message_user_id',v_id));

        SET v_evento=LAST_INSERT_ID();

      ELSEIF v_conversacion<>p_conversacion_id OR v_texto<>TRIM(p_pregunta) THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='REQUEST_ID_CONFLICT';

      END IF;

    COMMIT;

    SELECT p_conversacion_id AS conversation_id,p_request_id AS request_id,

           v_id AS message_user_id,v_estado AS estado,v_evento AS event_id,

           t.nombre AS tema

    FROM conversaciones c JOIN temas t ON t.id=c.tema_id WHERE c.id=p_conversacion_id;

    -- Segundo result set: historial ANTERIOR a la pregunta actual.

    -- Se recuperan solo turnos completos; Lambda anade la pregunta actual una vez.

    SELECT q.id,q.rol,q.contenido,q.creado_en

    FROM (

        SELECT m.id,m.rol,m.contenido,m.creado_en

        FROM mensajes m

        WHERE m.conversacion_id=p_conversacion_id

          AND m.id < v_id AND m.estado='completado'

        ORDER BY m.id DESC LIMIT p_historial_limit

    ) AS q ORDER BY q.id ASC;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_estado_solicitud$$

CREATE PROCEDURE sp_pc35_estado_solicitud(

    IN p_conversacion_id CHAR(36),IN p_request_id CHAR(36)

)

READS SQL DATA

BEGIN

    SELECT m.id AS message_user_id,m.conversacion_id AS conversation_id,m.request_id,

           m.estado,e.id AS event_id,

           CAST(JSON_UNQUOTE(JSON_EXTRACT(e.metadatos,'$.message_assistant_id')) AS UNSIGNED) AS message_assistant_id,

           a.contenido AS respuesta,a.creado_en AS creada_en

    FROM mensajes m

    LEFT JOIN eventos e ON e.id=(

       SELECT MAX(ev.id) FROM eventos ev

       WHERE ev.conversacion_id=m.conversacion_id AND ev.tipo='message.completed'

         AND JSON_UNQUOTE(JSON_EXTRACT(ev.metadatos,'$.request_id'))=m.request_id

    )

    LEFT JOIN mensajes a ON a.id=CAST(JSON_UNQUOTE(JSON_EXTRACT(e.metadatos,'$.message_assistant_id')) AS UNSIGNED)

    WHERE m.conversacion_id=p_conversacion_id AND m.request_id=p_request_id AND m.rol='user';

END$$

DROP PROCEDURE IF EXISTS sp_pc35_completar_mensaje$$

CREATE PROCEDURE sp_pc35_completar_mensaje(

    IN p_conversacion_id CHAR(36), IN p_request_id CHAR(36),

    IN p_respuesta TEXT, IN p_modelo VARCHAR(120)

)

MODIFIES SQL DATA

BEGIN

    DECLARE v_id BIGINT UNSIGNED DEFAULT NULL;

        DECLARE v_assistant_id BIGINT UNSIGNED DEFAULT NULL;

    DECLARE v_event_id BIGINT UNSIGNED DEFAULT NULL;

    DECLARE v_estado VARCHAR(15) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_respuesta IS NULL OR CHAR_LENGTH(TRIM(p_respuesta))=0 OR CHAR_LENGTH(p_respuesta)>16000 THEN

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='INVALID_ANSWER';

    END IF;

    START TRANSACTION;

      SELECT m.id,m.estado INTO v_id,v_estado

      FROM mensajes m

      WHERE m.request_id=p_request_id AND m.conversacion_id=p_conversacion_id

        AND m.rol='user' FOR UPDATE;

      IF v_id IS NULL THEN SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='REQUEST_NOT_FOUND'; END IF;

      IF v_estado='completado' THEN

        SELECT e.id,

               CAST(JSON_UNQUOTE(JSON_EXTRACT(e.metadatos,'$.message_assistant_id')) AS UNSIGNED)

        INTO v_event_id,v_assistant_id

        FROM eventos e

        WHERE e.conversacion_id=p_conversacion_id AND e.tipo='message.completed'

          AND JSON_UNQUOTE(JSON_EXTRACT(e.metadatos,'$.request_id'))=p_request_id

        ORDER BY e.id DESC LIMIT 1;

        IF v_assistant_id IS NULL THEN

          SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='COMPLETION_EVENT_MISSING';

        END IF;

      ELSEIF v_estado='recibido' THEN

        INSERT INTO mensajes(conversacion_id,rol,contenido,request_id,estado)

        VALUES(p_conversacion_id,'assistant',TRIM(p_respuesta),NULL,'completado');

        SET v_assistant_id=LAST_INSERT_ID();

        UPDATE mensajes SET estado='completado' WHERE id=v_id;

        INSERT INTO eventos(conversacion_id,tipo,metadatos)

        VALUES(p_conversacion_id,'message.completed',

               JSON_OBJECT('request_id',p_request_id,

                           'message_user_id',v_id,

                           'message_assistant_id',v_assistant_id,

                           'modelo',COALESCE(p_modelo,'no_especificado')));

        SET v_event_id=LAST_INSERT_ID();

      ELSE

        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='REQUEST_NOT_COMPLETABLE';

      END IF;

    COMMIT;

    SELECT p_conversacion_id AS conversation_id,p_request_id AS request_id,

           'completado' AS estado,v_event_id AS event_id,

           a.id AS message_assistant_id,a.contenido AS respuesta,a.creado_en

    FROM mensajes a WHERE a.id=v_assistant_id;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_resumen_monitor$$

CREATE PROCEDURE sp_pc35_resumen_monitor()

READS SQL DATA

BEGIN

    SELECT (SELECT COUNT(*) FROM conversaciones) AS total_conversaciones,

           (SELECT COUNT(*) FROM mensajes) AS total_mensajes,

           (SELECT COUNT(*) FROM temas) AS total_temas,

           (SELECT COUNT(*) FROM eventos WHERE creado_en >= UTC_TIMESTAMP() - INTERVAL 24 HOUR) AS actividad_24h;

    SELECT DATE(creado_en) AS fecha_utc,COUNT(*) AS total_mensajes

    FROM mensajes GROUP BY DATE(creado_en) ORDER BY fecha_utc DESC LIMIT 30;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_resumen_temas$$

CREATE PROCEDURE sp_pc35_resumen_temas()

READS SQL DATA

BEGIN

    SELECT t.id AS tema_id,t.clave,t.nombre AS tema,COUNT(c.id) AS total_conversaciones

    FROM temas t LEFT JOIN conversaciones c ON c.tema_id=t.id

    GROUP BY t.id,t.clave,t.nombre ORDER BY t.id;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_monitor_conversaciones$$

CREATE PROCEDURE sp_pc35_monitor_conversaciones(

    IN p_tema_id SMALLINT UNSIGNED,IN p_desde DATETIME,

    IN p_hasta DATETIME,IN p_limit INT,IN p_offset INT

)

READS SQL DATA

BEGIN

    IF p_limit IS NULL OR p_limit < 1 OR p_limit>100 OR p_offset IS NULL OR p_offset<0 THEN

      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='INVALID_PAGINATION';

    END IF;

    SELECT c.id,c.titulo,c.tema_id,t.nombre AS tema,c.creada_en,c.actualizada_en,

           (SELECT COUNT(*) FROM mensajes m WHERE m.conversacion_id=c.id) AS total_mensajes

    FROM conversaciones c JOIN temas t ON t.id=c.tema_id

    WHERE (p_tema_id IS NULL OR c.tema_id=p_tema_id)

      AND (p_desde IS NULL OR c.creada_en>=p_desde)

      AND (p_hasta IS NULL OR c.creada_en<=p_hasta)

    ORDER BY c.creada_en DESC,c.id DESC LIMIT p_limit OFFSET p_offset;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_ws_conectar$$

CREATE PROCEDURE sp_pc35_ws_conectar(

    IN p_connection_id VARCHAR(200),IN p_vida_minutos INT

)

MODIFIES SQL DATA

BEGIN

    IF p_connection_id IS NULL OR CHAR_LENGTH(TRIM(p_connection_id))=0 OR

       p_vida_minutos IS NULL OR p_vida_minutos<1 OR p_vida_minutos>1440 THEN

       SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='INVALID_WS_CONNECTION';

    END IF;

    INSERT INTO ws_conexiones(connection_id,conectado_en,expira_en)

    VALUES(p_connection_id,UTC_TIMESTAMP(6),UTC_TIMESTAMP(6)+INTERVAL p_vida_minutos MINUTE)

    ON DUPLICATE KEY UPDATE conectado_en=VALUES(conectado_en), expira_en=VALUES(expira_en);

    SELECT p_connection_id AS connection_id,'connected' AS estado;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_ws_desconectar$$

CREATE PROCEDURE sp_pc35_ws_desconectar(IN p_connection_id VARCHAR(200))

MODIFIES SQL DATA

BEGIN

    DELETE FROM ws_conexiones WHERE connection_id=p_connection_id;

    SELECT ROW_COUNT() AS eliminadas;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_ws_listar_activas$$

CREATE PROCEDURE sp_pc35_ws_listar_activas()

READS SQL DATA

BEGIN

    SELECT connection_id,conectado_en,expira_en

    FROM ws_conexiones WHERE expira_en>UTC_TIMESTAMP(6)

    ORDER BY conectado_en DESC;

END$$

DROP PROCEDURE IF EXISTS sp_pc35_ws_limpiar_expiradas$$

CREATE PROCEDURE sp_pc35_ws_limpiar_expiradas()

MODIFIES SQL DATA

BEGIN

    DELETE FROM ws_conexiones WHERE expira_en<=UTC_TIMESTAMP(6);

    SELECT ROW_COUNT() AS eliminadas;

END$$

DELIMITER ;

-- Consultas de verificacion (NO ejecutar llamadas de escritura como parte del despliegue)

SHOW PROCEDURE STATUS WHERE Db='plataforma_conversacional';

CALL sp_pc35_listar_temas();

CALL sp_pc35_resumen_monitor();

CALL sp_pc35_resumen_temas();

-- Prueba de escritura SOLO con un UUID nuevo que no exista en la BD:

-- CALL sp_pc35_crear_conversacion(UUID(),2,'Prueba SP desde MySQL');

-- Todas las conversaciones nuevas usan usuario_id=1; Monitor no requiere usuario ni ticket.

-- Lambda debe recuperar todos los result sets del cursor (cursor.nextset()).

-- FIN 04_procedimientos_almacenados.sql
