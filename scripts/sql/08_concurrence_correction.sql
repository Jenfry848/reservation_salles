-- Meme scenario avec pkg_reservation : B attend le COMMIT de A puis recoit ORA-20011.
-- Apres 08_concurrence_prepare, lancer en moins de 15 s dans deux terminaux, puis 08_concurrence_nettoyage :
--   docker exec oracle-g8 sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/08_concurrence_correction.sql 1 15
--   docker exec oracle-g8 sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/08_concurrence_correction.sql 2 15
SET SERVEROUTPUT ON
SET SQLBLANKLINES ON
SET FEEDBACK ON
SET VERIFY OFF
SET LINESIZE 120

SELECT 'adherent &1 : debut ' || TO_CHAR(SYSTIMESTAMP, 'HH24:MI:SS.FF1') AS session_info FROM dual;

-- si reserver_groupe echoue, le bloc s'arrete : ni pause ni COMMIT
BEGIN
    pkg_reservation.reserver_groupe('GCONC&1', &1, t_liste_cours(900001));
    DBMS_OUTPUT.PUT_LINE('adherent &1 : place reservee a '
        || TO_CHAR(SYSTIMESTAMP, 'HH24:MI:SS.FF1') || ', COMMIT dans &2 s');
    DBMS_SESSION.SLEEP(&2);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('adherent &1 : COMMIT a ' || TO_CHAR(SYSTIMESTAMP, 'HH24:MI:SS.FF1'));
END;
/

SELECT 'adherent &1 : fin ' || TO_CHAR(SYSTIMESTAMP, 'HH24:MI:SS.FF1') AS session_info FROM dual;

SELECT c.capacite,
       NVL(SUM(r.nb_places), 0) AS places_confirmees
FROM cours c
LEFT JOIN reservation r ON r.id_cours = c.id_cours AND r.statut = 'CONFIRMEE'
WHERE c.id_cours = 900001
GROUP BY c.capacite;
