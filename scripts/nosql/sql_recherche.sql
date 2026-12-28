-- La meme recherche en SQL (compte club, lecture seule), plan reel et blocs lus.
SET SQLBLANKLINES ON
SET LINESIZE 150 PAGESIZE 100 FEEDBACK OFF VERIFY OFF
SET STATEMENTCACHE 50
WHENEVER SQLERROR EXIT SQL.SQLCODE
ALTER SESSION SET statistics_level = ALL;
COL libelle FORMAT A28
COL ville FORMAT A14
COL debut FORMAT A20

PROMPT ### Q1a : LIKE avec la faute de frappe
SELECT COUNT(*) AS total FROM cours WHERE LOWER(libelle) LIKE '%natasion%';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC ROWS IOSTATS LAST'));

PROMPT ### Q1b : LIKE sans la faute
SELECT c.libelle, s.ville, TO_CHAR(c.debut, 'YYYY-MM-DD HH24:MI') AS debut, COUNT(*) OVER () AS total
FROM cours c JOIN salle s ON s.id_salle = c.id_salle
WHERE LOWER(c.libelle) LIKE '%natation%'
FETCH FIRST 5 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC ROWS IOSTATS LAST'));

PROMPT ### Q2 : site + categorie
SELECT c.libelle, s.ville, TO_CHAR(c.debut, 'YYYY-MM-DD HH24:MI') AS debut, COUNT(*) OVER () AS total
FROM cours c
JOIN salle s ON s.id_salle = c.id_salle
JOIN categorie_cours g ON g.id_categorie = c.id_categorie
WHERE s.ville = 'Vénissieux' AND g.libelle = 'yoga'
ORDER BY c.debut, c.id_cours
FETCH FIRST 5 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC ROWS IOSTATS LAST'));

PROMPT ### Q3 : janvier 2026
SELECT c.libelle, s.ville, TO_CHAR(c.debut, 'YYYY-MM-DD HH24:MI') AS debut, COUNT(*) OVER () AS total
FROM cours c JOIN salle s ON s.id_salle = c.id_salle
WHERE c.debut >= TIMESTAMP '2026-01-01 00:00:00' AND c.debut < TIMESTAMP '2026-02-01 00:00:00'
ORDER BY c.debut, c.id_cours
FETCH FIRST 5 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC ROWS IOSTATS LAST'));
