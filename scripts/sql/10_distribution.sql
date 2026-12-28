-- L6 : fragmentation par site, liens et vues globales (compte club, apres 10a).
SET SQLBLANKLINES ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET VERIFY OFF
SET LINESIZE 160
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE

DROP VIEW IF EXISTS v_cours_global;
DROP VIEW IF EXISTS v_reservation_global;
DROP DATABASE LINK IF EXISTS lk_vil;
DROP DATABASE LINK IF EXISTS lk_ven;
DROP DATABASE LINK IF EXISTS lk_lyo;
CREATE DATABASE LINK lk_vil CONNECT TO site_vil IDENTIFIED BY "Site_vil_2026" USING '//localhost:1521/FREEPDB1';
CREATE DATABASE LINK lk_ven CONNECT TO site_ven IDENTIFIED BY "Site_ven_2026" USING '//localhost:1521/FREEPDB1';
CREATE DATABASE LINK lk_lyo CONNECT TO site_lyo IDENTIFIED BY "Site_lyo_2026" USING '//localhost:1521/FREEPDB1';

CONNECT site_vil/Site_vil_2026@localhost:1521/FREEPDB1
@@10_fragment_site.sql 2
CONNECT site_ven/Site_ven_2026@localhost:1521/FREEPDB1
@@10_fragment_site.sql 3
CONNECT site_lyo/Site_lyo_2026@localhost:1521/FREEPDB1
@@10_fragment_site.sql 4

-- une seule transaction repartie sur les trois sites
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON

SELECT id_salle, ville, role FROM salle ORDER BY id_salle;

INSERT INTO cours@lk_vil SELECT id_cours, libelle, debut, duree_minutes, capacite, prix_unitaire, id_categorie, id_salle FROM cours WHERE id_salle = 2;
INSERT INTO cours@lk_ven SELECT id_cours, libelle, debut, duree_minutes, capacite, prix_unitaire, id_categorie, id_salle FROM cours WHERE id_salle = 3;
INSERT INTO cours@lk_lyo SELECT id_cours, libelle, debut, duree_minutes, capacite, prix_unitaire, id_categorie, id_salle FROM cours WHERE id_salle = 4;

INSERT INTO reservation@lk_vil
SELECT r.id_reservation, r.date_reservation, r.nb_places, r.montant, r.statut, r.id_groupe, r.id_cours, r.id_adherent
FROM reservation r JOIN cours c ON c.id_cours = r.id_cours WHERE c.id_salle = 2;
INSERT INTO reservation@lk_ven
SELECT r.id_reservation, r.date_reservation, r.nb_places, r.montant, r.statut, r.id_groupe, r.id_cours, r.id_adherent
FROM reservation r JOIN cours c ON c.id_cours = r.id_cours WHERE c.id_salle = 3;
INSERT INTO reservation@lk_lyo
SELECT r.id_reservation, r.date_reservation, r.nb_places, r.montant, r.statut, r.id_groupe, r.id_cours, r.id_adherent
FROM reservation r JOIN cours c ON c.id_cours = r.id_cours WHERE c.id_salle = 4;
COMMIT;

-- fragments disjoints : UNION ALL suffit
CREATE VIEW v_cours_global AS
          SELECT * FROM cours@lk_vil
UNION ALL SELECT * FROM cours@lk_ven
UNION ALL SELECT * FROM cours@lk_lyo;

CREATE VIEW v_reservation_global AS
          SELECT * FROM reservation@lk_vil
UNION ALL SELECT * FROM reservation@lk_ven
UNION ALL SELECT * FROM reservation@lk_lyo;

SELECT 'site_vil' AS site, (SELECT COUNT(*) FROM cours@lk_vil) AS cours, (SELECT COUNT(*) FROM reservation@lk_vil) AS reservations FROM dual
UNION ALL SELECT 'site_ven', (SELECT COUNT(*) FROM cours@lk_ven), (SELECT COUNT(*) FROM reservation@lk_ven) FROM dual
UNION ALL SELECT 'site_lyo', (SELECT COUNT(*) FROM cours@lk_lyo), (SELECT COUNT(*) FROM reservation@lk_lyo) FROM dual;

SELECT (SELECT COUNT(*) FROM v_cours_global) AS cours_vue,
       (SELECT COUNT(*) FROM v_reservation_global) AS reservations_vue FROM dual;

-- C3 et C5 (memes definitions que 03_controls_C1_C9.sql) par les vues globales
SELECT COUNT(*) AS c3_vue_globale
FROM v_reservation_global r JOIN v_cours_global c ON c.id_cours = r.id_cours
WHERE r.montant >= 0 AND r.date_reservation <= c.debut AND r.statut = 'CONFIRMEE';

SELECT s.ville, SUM(r.montant) AS c5_vue_globale
FROM v_reservation_global r
JOIN v_cours_global c ON c.id_cours = r.id_cours
JOIN salle s ON s.id_salle = c.id_salle
WHERE r.montant >= 0 AND r.date_reservation <= c.debut AND r.statut = 'CONFIRMEE'
GROUP BY s.ville ORDER BY s.ville;

-- egalite avec la base du siege, ligne a ligne (arret du script sinon)
DECLARE
    v_cours NUMBER;
    v_resa  NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_cours FROM (
        (SELECT * FROM cours MINUS SELECT * FROM v_cours_global)
        UNION ALL (SELECT * FROM v_cours_global MINUS SELECT * FROM cours));
    SELECT COUNT(*) INTO v_resa FROM (
        (SELECT * FROM reservation MINUS SELECT * FROM v_reservation_global)
        UNION ALL (SELECT * FROM v_reservation_global MINUS SELECT * FROM reservation));
    DBMS_OUTPUT.PUT_LINE('Differences siege / vues : cours ' || v_cours || ', reservations ' || v_resa);
    IF v_cours + v_resa > 0 THEN
        RAISE_APPLICATION_ERROR(-20060, 'les vues globales different de la base du siege');
    END IF;
END;
/

DECLARE
    v_cours_vil NUMBER;
    v_cours_lyo NUMBER;
    v_local     VARCHAR2(100);
    v_global    NUMBER;
    v_n         NUMBER;
BEGIN
    SELECT MIN(id_cours) INTO v_cours_vil FROM cours@lk_vil;
    SELECT MIN(id_cours) INTO v_cours_lyo FROM cours@lk_lyo;
    COMMIT;
    INSERT INTO reservation@lk_vil VALUES (999999001, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', v_cours_vil, 1);
    INSERT INTO reservation@lk_lyo VALUES (999999002, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', v_cours_lyo, 1);
    v_local := DBMS_TRANSACTION.LOCAL_TRANSACTION_ID;
    SELECT COUNT(*) INTO v_global FROM v$global_transaction;
    DBMS_OUTPUT.PUT_LINE('Avant COMMIT : transaction locale ' || v_local || ', transactions globales vues : ' || v_global);
    COMMIT;
    SELECT COUNT(*) INTO v_n FROM v_reservation_global WHERE id_groupe = 'GRP_L6';
    DBMS_OUTPUT.PUT_LINE('Apres COMMIT : ' || v_n || ' reservations du groupe visibles (attendu 2)');
    SELECT COUNT(*) INTO v_n FROM dba_2pc_pending;
    DBMS_OUTPUT.PUT_LINE('Transactions en doute (dba_2pc_pending) : ' || v_n);
    DELETE FROM reservation@lk_vil WHERE id_reservation = 999999001;
    DELETE FROM reservation@lk_lyo WHERE id_reservation = 999999002;
    COMMIT;
END;
/

SELECT COUNT(*) AS reservations_apres_nettoyage FROM v_reservation_global;

EXIT
