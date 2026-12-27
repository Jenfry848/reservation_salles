-- Recommandation en SQL (auto-jointure sur RESERVATION), &p = id_personne. Lecture seule.
SET LINESIZE 150 PAGESIZE 100 FEEDBACK OFF VERIFY OFF TIMING OFF
SET STATEMENTCACHE 50
WHENEVER SQLERROR EXIT SQL.SQLCODE
ALTER SESSION SET statistics_level = ALL;
PROMPT ### Recommandation SQL, personne &p
WITH mes_cours AS (
    SELECT DISTINCT r.id_cours
    FROM adherent a JOIN reservation r ON r.id_adherent = a.id_adherent
    WHERE a.id_personne = &p AND r.statut = 'CONFIRMEE'
), voisins AS (
    SELECT DISTINCT a.id_personne
    FROM mes_cours m
    JOIN reservation r ON r.id_cours = m.id_cours AND r.statut = 'CONFIRMEE'
    JOIN adherent a ON a.id_adherent = r.id_adherent
    WHERE a.id_personne <> &p
)
SELECT r.id_cours, COUNT(DISTINCT v.id_personne) AS score
FROM voisins v
JOIN adherent a ON a.id_personne = v.id_personne
JOIN reservation r ON r.id_adherent = a.id_adherent AND r.statut = 'CONFIRMEE'
WHERE r.id_cours NOT IN (SELECT id_cours FROM mes_cours)
GROUP BY r.id_cours
ORDER BY score DESC, r.id_cours
FETCH FIRST 10 ROWS ONLY;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'BASIC ROWS IOSTATS LAST'));
