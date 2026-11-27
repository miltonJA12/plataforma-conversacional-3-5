-- 01_esquema.sql | Practica 3.5 Plataforma conversacional

-- MySQL 8 (Amazon RDS). DEMO con UN usuario fijo (id=1), monitor publico.

-- Ejecutar solo en una base nueva de laboratorio; no es una migracion de datos.

CREATE DATABASE IF NOT EXISTS plataforma_conversacional

  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

USE plataforma_conversacional;

SET time_zone = '+00:00';

CREATE TABLE IF NOT EXISTS usuarios (

  id TINYINT UNSIGNED NOT NULL,

  nombre VARCHAR(120) NOT NULL,

  creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

  PRIMARY KEY (id),

  CONSTRAINT ck_usuario_unico CHECK (id = 1)

) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS temas (

  id SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,

  clave VARCHAR(40) NOT NULL,

  nombre VARCHAR(90) NOT NULL,

  PRIMARY KEY (id),

  UNIQUE KEY uq_temas_clave (clave)

) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS conversaciones (

  id CHAR(36) NOT NULL,

  usuario_id TINYINT UNSIGNED NOT NULL DEFAULT 1,

  tema_id SMALLINT UNSIGNED NOT NULL,

  titulo VARCHAR(180) NOT NULL,

  estado ENUM('activa','archivada') NOT NULL DEFAULT 'activa',

  creada_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

  actualizada_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6)

    ON UPDATE CURRENT_TIMESTAMP(6),

  PRIMARY KEY (id),

  KEY ix_conv_usuario_fecha (usuario_id, actualizada_en),

  KEY ix_conv_tema_fecha (tema_id, creada_en),

  CONSTRAINT fk_conv_usuario FOREIGN KEY (usuario_id)

    REFERENCES usuarios(id) ON DELETE RESTRICT,

  CONSTRAINT fk_conv_tema FOREIGN KEY (tema_id)

    REFERENCES temas(id) ON DELETE RESTRICT,

  CONSTRAINT ck_conversacion_usuario_unico CHECK (usuario_id = 1)

) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS mensajes (

  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,

  conversacion_id CHAR(36) NOT NULL,

  rol ENUM('user','assistant') NOT NULL,

  contenido TEXT NOT NULL,

  request_id CHAR(36) NULL,

  estado ENUM('recibido','completado','error') NOT NULL DEFAULT 'completado',

  creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

  PRIMARY KEY (id),

  UNIQUE KEY uq_mensaje_request (request_id),

  KEY ix_mensaje_conv_fecha (conversacion_id, creado_en, id),

  CONSTRAINT fk_mensaje_conv FOREIGN KEY (conversacion_id)

    REFERENCES conversaciones(id) ON DELETE CASCADE

) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS eventos (

  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,

  conversacion_id CHAR(36) NULL,

  tipo VARCHAR(45) NOT NULL,

  metadatos JSON NULL,

  creado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

  PRIMARY KEY (id),

  KEY ix_evento_fecha (creado_en),

  KEY ix_evento_tipo (tipo),

  CONSTRAINT fk_evento_conv FOREIGN KEY (conversacion_id)

    REFERENCES conversaciones(id) ON DELETE SET NULL

) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS ws_conexiones (

  connection_id VARCHAR(200) NOT NULL,

  conectado_en DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

  expira_en DATETIME(6) NOT NULL,

  PRIMARY KEY (connection_id),

  KEY ix_ws_expira (expira_en)

) ENGINE=InnoDB;

-- Seis tablas. No existe ws_tickets; el Monitor es publico y no tiene usuarios.

SHOW TABLES;

SHOW CREATE TABLE usuarios;

SHOW CREATE TABLE conversaciones;

SHOW CREATE TABLE mensajes;

-- FIN 01_esquema.sql
