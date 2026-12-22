
-- ============================================================================
-- 00_admin_system.sql
-- À exécuter UNE SEULE FOIS avec le compte SYSTEM sur FREEPDB1.
--
-- Prépare les droits et le répertoire nécessaires au projet SQL.
-- ============================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE
SET ECHO ON
SET FEEDBACK ON

-- 1. Répertoire Oracle correspondant aux données du projet
CREATE OR REPLACE DIRECTORY dir_projet
AS '/data';

GRANT READ ON DIRECTORY dir_projet TO CLUB_SPORT;

-- 2. Privilèges nécessaires à l'administration du schéma
GRANT CREATE SESSION TO CLUB_SPORT;
GRANT CREATE TABLE TO CLUB_SPORT;
GRANT CREATE VIEW TO CLUB_SPORT;
GRANT CREATE SEQUENCE TO CLUB_SPORT;
GRANT CREATE PROCEDURE TO CLUB_SPORT;
GRANT CREATE TRIGGER TO CLUB_SPORT;
GRANT CREATE TYPE TO CLUB_SPORT;
GRANT CREATE SYNONYM TO CLUB_SPORT;
GRANT CREATE MATERIALIZED VIEW TO CLUB_SPORT;
GRANT CREATE DATABASE LINK TO CLUB_SPORT;

-- 3. Accès aux informations du dictionnaire Oracle
GRANT SELECT_CATALOG_ROLE TO CLUB_SPORT;

PROMPT ============================================================
PROMPT Configuration administrative du projet terminee.
PROMPT Repertoire DIR_PROJET et droits CLUB_SPORT verifies.
PROMPT ============================================================

EXIT;
