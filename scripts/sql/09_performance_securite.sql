-- L5 : mesures avant/apres, vue materialisee et securite (compte club, apres 01 a 07 et 09a).
SET SQLBLANKLINES ON
SET FEEDBACK ON
SET SERVEROUTPUT OFF
SET LINESIZE 200
SET TRIMSPOOL ON
SET PAGESIZE 1000
SET ARRAYSIZE 500
-- STATEMENTCACHE : garde le curseur ouvert, sinon certains plans disparaissent du cache
SET STATEMENTCACHE 50
SET VERIFY OFF
-- sql_id et numero de curseur de la requete mesuree, retrouves par son commentaire
COLUMN sql_id NEW_VALUE m_sql_id
COLUMN child_number NEW_VALUE m_child
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
ALTER SESSION SET STATISTICS_LEVEL = ALL;

BEGIN
    FOR p IN (SELECT object_name, policy_name FROM user_policies WHERE policy_name LIKE 'VPD_SITE%') LOOP
        DBMS_RLS.DROP_POLICY(USER, p.object_name, p.policy_name);
    END LOOP;
END;
/
DROP FUNCTION IF EXISTS f_vpd_site;
DROP MATERIALIZED VIEW IF EXISTS mv_ca_site_jour;
DROP INDEX IF EXISTS idx_res_couvrant;
DROP VIEW IF EXISTS v_adherent_accueil;
DROP VIEW IF EXISTS v_stat_activite_categorie;
DROP VIEW IF EXISTS v_stat_adherents_site;

-- index couvrant pour C6 et Q7, cree INVISIBLE pour ne pas fausser les mesures "avant"
CREATE INDEX idx_res_couvrant
    ON reservation (id_cours, statut, date_reservation, montant, id_adherent)
    COMPRESS 2 INVISIBLE;

SELECT segment_name, blocks FROM user_segments
WHERE segment_name IN ('RESERVATION', 'IDX_RES_COUVRANT') ORDER BY segment_name;

PROMPT ### MESURE C6-avant
SET TERMOUT OFF
TIMING START mesure
WITH personnes_sites AS (
  SELECT /* mesure_C6_avant */ DISTINCT
         CASE
           WHEN a.email IS NULL OR TRIM(a.email) IS NULL
             THEN 'SANS_EMAIL_' || TO_CHAR(a.id_adherent)
           ELSE LOWER(REGEXP_REPLACE(a.email, '[[:space:]]', ''))
         END AS personne,
         c.id_salle
  FROM reservation r
  JOIN cours c ON c.id_cours = r.id_cours
  JOIN adherent a ON a.id_adherent = r.id_adherent
  WHERE r.montant >= 0
    AND r.date_reservation <= c.debut
)
SELECT COUNT(*) AS c6
FROM (SELECT personne FROM personnes_sites GROUP BY personne HAVING COUNT(DISTINCT id_salle) >= 2);
SET TERMOUT ON
PROMPT ================ C6-avant ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_C6_avant */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE Q7-avant
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q7_avant */ ville, id_cours, libelle, chiffre_affaires,
       RANK() OVER (PARTITION BY ville ORDER BY chiffre_affaires DESC) AS rang_site
FROM (
  SELECT s.ville, c.id_cours, c.libelle, SUM(r.montant) AS chiffre_affaires
  FROM cours c
  JOIN salle s ON s.id_salle = c.id_salle
  JOIN reservation r ON r.id_cours = c.id_cours
  WHERE r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY s.ville, c.id_cours, c.libelle
);
SET TERMOUT ON
PROMPT ================ Q7-avant ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q7_avant */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

ALTER INDEX idx_res_couvrant VISIBLE;

PROMPT ### MESURE C6-apres-index
SET TERMOUT OFF
TIMING START mesure
WITH personnes_sites AS (
  SELECT /* mesure_C6_apres_index */ DISTINCT
         CASE
           WHEN a.email IS NULL OR TRIM(a.email) IS NULL
             THEN 'SANS_EMAIL_' || TO_CHAR(a.id_adherent)
           ELSE LOWER(REGEXP_REPLACE(a.email, '[[:space:]]', ''))
         END AS personne,
         c.id_salle
  FROM reservation r
  JOIN cours c ON c.id_cours = r.id_cours
  JOIN adherent a ON a.id_adherent = r.id_adherent
  WHERE r.montant >= 0
    AND r.date_reservation <= c.debut
)
SELECT COUNT(*) AS c6
FROM (SELECT personne FROM personnes_sites GROUP BY personne HAVING COUNT(DISTINCT id_salle) >= 2);
SET TERMOUT ON
PROMPT ================ C6-apres-index ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_C6_apres_index */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE C6-apres-index-reecriture
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_C6_apres_index_reecriture */ COUNT(*) AS c6
FROM (SELECT a.id_personne
      FROM reservation r
      JOIN cours c ON c.id_cours = r.id_cours
      JOIN adherent a ON a.id_adherent = r.id_adherent
      WHERE r.montant >= 0
        AND r.date_reservation <= c.debut
      GROUP BY a.id_personne
      HAVING COUNT(DISTINCT c.id_salle) >= 2);
SET TERMOUT ON
PROMPT ================ C6-apres-index-reecriture ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_C6_apres_index_reecriture */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE Q7-apres-index
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q7_apres_index */ ville, id_cours, libelle, chiffre_affaires,
       RANK() OVER (PARTITION BY ville ORDER BY chiffre_affaires DESC) AS rang_site
FROM (
  SELECT s.ville, c.id_cours, c.libelle, SUM(r.montant) AS chiffre_affaires
  FROM cours c
  JOIN salle s ON s.id_salle = c.id_salle
  JOIN reservation r ON r.id_cours = c.id_cours
  WHERE r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY s.ville, c.id_cours, c.libelle
);
SET TERMOUT ON
PROMPT ================ Q7-apres-index ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q7_apres_index */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

-- Q8 d'origine trop lente sur tous les groupes (+ de 7 min) : mesuree sur 10 groupes
ALTER INDEX idx_res_groupe INVISIBLE;
ALTER INDEX idx_res_cours INVISIBLE;
ALTER INDEX idx_res_adherent INVISIBLE;
ALTER INDEX idx_cours_salle INVISIBLE;
ALTER INDEX idx_res_couvrant INVISIBLE;

PROMPT ### MESURE Q8-10-origine-sans-index
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q8_10_origine_sans_index */ g.id_groupe
FROM groupe_reservation g
WHERE g.id_groupe IN (SELECT id_groupe FROM groupe_reservation ORDER BY id_groupe FETCH FIRST 10 ROWS ONLY)
  AND NOT EXISTS (
  SELECT 1
  FROM (SELECT DISTINCT id_salle FROM cours) sites
    WHERE NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
);
SET TERMOUT ON
PROMPT ================ Q8-10-origine-sans-index ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q8_10_origine_sans_index */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

ALTER INDEX idx_res_groupe VISIBLE;
ALTER INDEX idx_res_cours VISIBLE;
ALTER INDEX idx_res_adherent VISIBLE;
ALTER INDEX idx_cours_salle VISIBLE;
ALTER INDEX idx_res_couvrant VISIBLE;

PROMPT ### MESURE Q8-10-origine-avec-index
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q8_10_origine_avec_index */ g.id_groupe
FROM groupe_reservation g
WHERE g.id_groupe IN (SELECT id_groupe FROM groupe_reservation ORDER BY id_groupe FETCH FIRST 10 ROWS ONLY)
  AND NOT EXISTS (
  SELECT 1
  FROM (SELECT DISTINCT id_salle FROM cours) sites
    WHERE NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
);
SET TERMOUT ON
PROMPT ================ Q8-10-origine-avec-index ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q8_10_origine_avec_index */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE Q8-10-corrigee
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q8_10_corrigee */ g.id_groupe
FROM groupe_reservation g
WHERE g.id_groupe IN (SELECT id_groupe FROM groupe_reservation ORDER BY id_groupe FETCH FIRST 10 ROWS ONLY)
  AND NOT EXISTS (
  SELECT 1
  FROM salle sites
  WHERE sites.role = 'SITE'
    AND NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
);
SET TERMOUT ON
PROMPT ================ Q8-10-corrigee ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q8_10_corrigee */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE Q8-tous-corrigee
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q8_tous_corrigee */ g.id_groupe
FROM groupe_reservation g
WHERE NOT EXISTS (
  SELECT 1
  FROM salle sites
  WHERE sites.role = 'SITE'
    AND NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
);
SET TERMOUT ON
PROMPT ================ Q8-tous-corrigee ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q8_tous_corrigee */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE Q8-tous-reecrite
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_Q8_tous_reecrite */ r.id_groupe
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle AND s.role = 'SITE'
WHERE r.id_groupe IS NOT NULL
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY r.id_groupe
HAVING COUNT(DISTINCT c.id_salle) = (SELECT COUNT(*) FROM salle WHERE role = 'SITE');
SET TERMOUT ON
PROMPT ================ Q8-tous-reecrite ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_Q8_tous_reecrite */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

-- Les reecritures doivent rendre les memes resultats que les requetes actuelles
DECLARE
    v_diff NUMBER;
    v_c6   NUMBER;
    v_c6r  NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_diff FROM (
        (SELECT g.id_groupe
FROM groupe_reservation g
WHERE NOT EXISTS (
  SELECT 1
  FROM salle sites
  WHERE sites.role = 'SITE'
    AND NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
)
         MINUS
         SELECT r.id_groupe
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle AND s.role = 'SITE'
WHERE r.id_groupe IS NOT NULL
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY r.id_groupe
HAVING COUNT(DISTINCT c.id_salle) = (SELECT COUNT(*) FROM salle WHERE role = 'SITE'))
        UNION ALL
        (SELECT r.id_groupe
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle AND s.role = 'SITE'
WHERE r.id_groupe IS NOT NULL
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY r.id_groupe
HAVING COUNT(DISTINCT c.id_salle) = (SELECT COUNT(*) FROM salle WHERE role = 'SITE')
         MINUS
         SELECT g.id_groupe
FROM groupe_reservation g
WHERE NOT EXISTS (
  SELECT 1
  FROM salle sites
  WHERE sites.role = 'SITE'
    AND NOT EXISTS (
    SELECT 1
    FROM reservation r
    JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
)));
    WITH personnes_sites AS (
  SELECT DISTINCT
         CASE
           WHEN a.email IS NULL OR TRIM(a.email) IS NULL
             THEN 'SANS_EMAIL_' || TO_CHAR(a.id_adherent)
           ELSE LOWER(REGEXP_REPLACE(a.email, '[[:space:]]', ''))
         END AS personne,
         c.id_salle
  FROM reservation r
  JOIN cours c ON c.id_cours = r.id_cours
  JOIN adherent a ON a.id_adherent = r.id_adherent
  WHERE r.montant >= 0
    AND r.date_reservation <= c.debut
)
SELECT COUNT(*) INTO v_c6
FROM (SELECT personne FROM personnes_sites GROUP BY personne HAVING COUNT(DISTINCT id_salle) >= 2);
    SELECT COUNT(*) INTO v_c6r
FROM (SELECT a.id_personne
      FROM reservation r
      JOIN cours c ON c.id_cours = r.id_cours
      JOIN adherent a ON a.id_adherent = r.id_adherent
      WHERE r.montant >= 0
        AND r.date_reservation <= c.debut
      GROUP BY a.id_personne
      HAVING COUNT(DISTINCT c.id_salle) >= 2);
    IF v_diff <> 0 OR v_c6 <> v_c6r THEN
        RAISE_APPLICATION_ERROR(-20099, 'Reecriture non equivalente');
    END IF;
END;
/
PROMPT Controle : C6 et Q8 reecrites donnent les memes resultats que les originales.

TIMING START creation_vue
CREATE MATERIALIZED VIEW mv_ca_site_jour
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
    ENABLE QUERY REWRITE
AS
SELECT s.id_salle, s.ville, TRUNC(r.date_reservation) AS jour,
       SUM(r.montant) AS chiffre_affaires, COUNT(*) AS nb_operations
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY s.id_salle, s.ville, TRUNC(r.date_reservation);
TIMING STOP

SELECT segment_name, blocks FROM user_segments WHERE segment_name = 'MV_CA_SITE_JOUR';

PROMPT ### MESURE CA-sans-vue
SET TERMOUT OFF
TIMING START mesure
SELECT /*+ NO_REWRITE */ /* mesure_CA_sans_vue */ s.ville, TRUNC(r.date_reservation) AS jour, SUM(r.montant) AS chiffre_affaires
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
  AND TRUNC(r.date_reservation) BETWEEN DATE '2026-01-01' AND DATE '2026-01-31'
GROUP BY s.ville, TRUNC(r.date_reservation)
ORDER BY jour, ville;
SET TERMOUT ON
PROMPT ================ CA-sans-vue ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_CA_sans_vue */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ### MESURE CA-avec-vue
SET TERMOUT OFF
TIMING START mesure
SELECT /* mesure_CA_avec_vue */ s.ville, TRUNC(r.date_reservation) AS jour, SUM(r.montant) AS chiffre_affaires
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
  AND TRUNC(r.date_reservation) BETWEEN DATE '2026-01-01' AND DATE '2026-01-31'
GROUP BY s.ville, TRUNC(r.date_reservation)
ORDER BY jour, ville;
SET TERMOUT ON
PROMPT ================ CA-avec-vue ================
TIMING STOP
DEFINE m_sql_id = absent
DEFINE m_child = -1
SET TERMOUT OFF
SELECT sql_id, child_number FROM v$sql
WHERE sql_text LIKE '%/* mesure' || '_CA_avec_vue */%' AND sql_text NOT LIKE '%v$sql%'
ORDER BY last_active_time DESC, child_number DESC FETCH FIRST 1 ROW ONLY;
SET TERMOUT ON
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR('&m_sql_id', &m_child, 'ALLSTATS LAST'));

PROMPT ================ Temps de rafraichissement complet ================
TIMING START rafraichissement
EXEC DBMS_MVIEW.REFRESH('MV_CA_SITE_JOUR', 'C')
TIMING STOP

PROMPT ================ Limite : vue perimee apres une ecriture ================
-- Une reservation de plus sur le cours 1, validee, puis retiree.
INSERT INTO reservation (id_reservation, date_reservation, nb_places, montant, statut, id_cours, id_adherent)
SELECT 999999, CAST(debut AS DATE) - 1, 1, prix_unitaire, 'CONFIRMEE', id_cours, 1
FROM cours WHERE id_cours = 1;
COMMIT;

SELECT 'tables' AS source, SUM(r.montant) AS ca_total
FROM reservation r JOIN cours c ON c.id_cours = r.id_cours
WHERE r.statut = 'CONFIRMEE' AND r.montant >= 0 AND r.date_reservation <= c.debut
UNION ALL
SELECT 'vue materialisee', SUM(chiffre_affaires) FROM mv_ca_site_jour;

SELECT staleness FROM user_mviews WHERE mview_name = 'MV_CA_SITE_JOUR';
EXPLAIN PLAN FOR
SELECT s.ville, TRUNC(r.date_reservation) AS jour, SUM(r.montant) AS chiffre_affaires
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
  AND TRUNC(r.date_reservation) BETWEEN DATE '2026-01-01' AND DATE '2026-01-31'
GROUP BY s.ville, TRUNC(r.date_reservation)
ORDER BY jour, ville;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'BASIC'));

DELETE FROM reservation WHERE id_reservation = 999999;
COMMIT;
EXEC DBMS_MVIEW.REFRESH('MV_CA_SITE_JOUR', 'C')
SELECT staleness FROM user_mviews WHERE mview_name = 'MV_CA_SITE_JOUR';

-- Accueil : ni nom, ni e-mail, ni telephone
CREATE VIEW v_adherent_accueil AS
SELECT a.id_adherent, p.prenom, s.ville AS site, a.date_inscription
FROM adherent a
JOIN personne p ON p.id_personne = a.id_personne
JOIN salle s ON s.id_salle = a.id_salle;

-- Analyste : agregats seulement
CREATE VIEW v_stat_activite_categorie AS
SELECT cat.libelle AS categorie, TRUNC(r.date_reservation, 'MM') AS mois,
       COUNT(*) AS nb_operations, SUM(r.nb_places) AS nb_places, SUM(r.montant) AS chiffre_affaires
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN categorie_cours cat ON cat.id_categorie = c.id_categorie
WHERE r.statut = 'CONFIRMEE' AND r.montant >= 0 AND r.date_reservation <= c.debut
GROUP BY cat.libelle, TRUNC(r.date_reservation, 'MM');

CREATE VIEW v_stat_adherents_site AS
SELECT s.ville AS site, EXTRACT(YEAR FROM a.date_inscription) AS annee_inscription, COUNT(*) AS nb_adherents
FROM adherent a
JOIN salle s ON s.id_salle = a.id_salle
GROUP BY s.ville, EXTRACT(YEAR FROM a.date_inscription);

GRANT SELECT ON v_adherent_accueil TO role_accueil;
GRANT SELECT ON mv_ca_site_jour TO role_analyste;
GRANT SELECT ON v_stat_activite_categorie TO role_analyste;
GRANT SELECT ON v_stat_adherents_site TO role_analyste;
GRANT SELECT ON cours TO role_site_lyon;
GRANT SELECT ON reservation TO role_site_lyon;

-- VPD : le predicat ne s'applique qu'au compte du site de Lyon (salle 4)
CREATE FUNCTION f_vpd_site(p_schema IN VARCHAR2, p_objet IN VARCHAR2) RETURN VARCHAR2 IS
BEGIN
    IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'U_SITE_LYON' THEN
        RETURN NULL;
    END IF;
    IF p_objet = 'COURS' THEN
        RETURN 'id_salle = 4';
    END IF;
    RETURN 'id_cours IN (SELECT id_cours FROM club.cours WHERE id_salle = 4)';
END;
/
BEGIN
    DBMS_RLS.ADD_POLICY(object_schema => USER, object_name => 'COURS', policy_name => 'VPD_SITE_COURS',
        function_schema => USER, policy_function => 'F_VPD_SITE', statement_types => 'SELECT');
    DBMS_RLS.ADD_POLICY(object_schema => USER, object_name => 'RESERVATION', policy_name => 'VPD_SITE_RESERVATION',
        function_schema => USER, policy_function => 'F_VPD_SITE', statement_types => 'SELECT');
END;
/

PROMPT ================ Reecriture de requete une fois la VPD en place (club) ================
EXPLAIN PLAN FOR
SELECT s.ville, TRUNC(r.date_reservation) AS jour, SUM(r.montant) AS chiffre_affaires
FROM reservation r
JOIN cours c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
  AND TRUNC(r.date_reservation) BETWEEN DATE '2026-01-01' AND DATE '2026-01-31'
GROUP BY s.ville, TRUNC(r.date_reservation)
ORDER BY jour, ville;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'BASIC'));
EXEC DBMS_MVIEW.REFRESH('MV_CA_SITE_JOUR', 'C')

PROMPT ================ Reference (club, sans restriction) ================
SELECT c.id_salle, COUNT(DISTINCT c.id_cours) AS nb_cours, COUNT(r.id_reservation) AS nb_reservations
FROM cours c LEFT JOIN reservation r ON r.id_cours = c.id_cours
GROUP BY c.id_salle ORDER BY c.id_salle;

CONNECT u_accueil/Test_accueil_2026@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
PROMPT ================ CONNECTE : u_accueil ================
SHOW USER
SELECT column_name FROM all_tab_columns
WHERE owner = 'CLUB' AND table_name = 'V_ADHERENT_ACCUEIL' ORDER BY column_id;
SELECT COUNT(*) AS lignes_visibles FROM club.v_adherent_accueil;
SELECT * FROM club.v_adherent_accueil ORDER BY id_adherent FETCH FIRST 3 ROWS ONLY;
DECLARE
    PROCEDURE essai(p_sql VARCHAR2) IS
        v_accepte BOOLEAN := FALSE;
    BEGIN
        BEGIN
            EXECUTE IMMEDIATE p_sql;
            v_accepte := TRUE;
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('REFUSE ' || p_sql);
                DBMS_OUTPUT.PUT_LINE('    -> ' || REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+'));
        END;
        IF v_accepte THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20099, 'Acces accepte a tort : ' || p_sql);
        END IF;
    END;
BEGIN
    essai(q'[SELECT COUNT(email) FROM club.v_adherent_accueil]');
    essai(q'[SELECT COUNT(*) FROM club.adherent]');
    essai(q'[SELECT COUNT(*) FROM club.personne]');
    essai(q'[UPDATE club.v_adherent_accueil SET prenom = 'x']');
    essai(q'[SELECT COUNT(*) FROM club.mv_ca_site_jour]');
END;
/

CONNECT u_analyste/Test_analyste_2026@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
PROMPT ================ CONNECTE : u_analyste ================
SHOW USER
SELECT COUNT(*) AS lignes_mv, SUM(chiffre_affaires) AS ca FROM club.mv_ca_site_jour;
SELECT COUNT(*) AS lignes_categorie_mois FROM club.v_stat_activite_categorie;
SELECT * FROM club.v_stat_adherents_site ORDER BY site, annee_inscription FETCH FIRST 3 ROWS ONLY;
DECLARE
    PROCEDURE essai(p_sql VARCHAR2) IS
        v_accepte BOOLEAN := FALSE;
    BEGIN
        BEGIN
            EXECUTE IMMEDIATE p_sql;
            v_accepte := TRUE;
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('REFUSE ' || p_sql);
                DBMS_OUTPUT.PUT_LINE('    -> ' || REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+'));
        END;
        IF v_accepte THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20099, 'Acces accepte a tort : ' || p_sql);
        END IF;
    END;
BEGIN
    essai(q'[SELECT COUNT(*) FROM club.v_adherent_accueil]');
    essai(q'[SELECT COUNT(*) FROM club.personne]');
    essai(q'[SELECT COUNT(*) FROM club.adherent]');
    essai(q'[SELECT COUNT(*) FROM club.reservation]');
    essai(q'[DELETE FROM club.mv_ca_site_jour]');
END;
/

CONNECT u_site_lyon/Test_lyon_2026@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
PROMPT ================ CONNECTE : u_site_lyon ================
SHOW USER
SELECT id_salle, COUNT(*) AS nb_cours FROM club.cours GROUP BY id_salle;
SELECT COUNT(*) AS reservations_visibles FROM club.reservation;
SELECT COUNT(*) AS cours_autres_sites FROM club.cours WHERE id_salle <> 4;
DECLARE
    PROCEDURE essai(p_sql VARCHAR2) IS
        v_accepte BOOLEAN := FALSE;
    BEGIN
        BEGIN
            EXECUTE IMMEDIATE p_sql;
            v_accepte := TRUE;
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('REFUSE ' || p_sql);
                DBMS_OUTPUT.PUT_LINE('    -> ' || REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+'));
        END;
        IF v_accepte THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20099, 'Acces accepte a tort : ' || p_sql);
        END IF;
    END;
BEGIN
    essai(q'[SELECT COUNT(*) FROM club.adherent]');
    essai(q'[SELECT COUNT(*) FROM club.personne]');
    essai(q'[UPDATE club.reservation SET statut = 'ANNULEE']');
    essai(q'[DELETE FROM club.cours]');
END;
/

CONNECT club/club@localhost:1521/FREEPDB1
SELECT COUNT(*) AS reservations_fin FROM reservation;
