-- Pannes du site de Venissieux (kill de session, compte verrouille). En SYSTEM, apres 10_distribution.
SET SQLBLANKLINES ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE

ALTER USER site_ven ACCOUNT UNLOCK;

PROMPT ===== PANNE 1 : la session du site est tuee en pleine transaction =====
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
INSERT INTO reservation@lk_vil SELECT 999999011, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', MIN(id_cours), 1 FROM cours@lk_vil;
INSERT INTO reservation@lk_ven SELECT 999999012, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', MIN(id_cours), 1 FROM cours@lk_ven;
PROMPT deux ecritures faites, non validees ; les sessions de SITE_VEN sont tuees
HOST printf "set serveroutput on\nbegin for s in (select sid, serial# from v\$session where username='SITE_VEN') loop execute immediate 'alter system kill session ''' || s.sid || ',' || s.serial# || ''' immediate'; dbms_output.put_line('session SITE_VEN tuee'); end loop; end;\n/\n" | sqlplus -S system/oracle@localhost:1521/FREEPDB1
PROMPT ERREUR ATTENDUE au COMMIT : ORA-02050 ou ORA-02051 (erreur brute ci-dessous)
WHENEVER SQLERROR CONTINUE
COMMIT;
WHENEVER SQLERROR EXIT SQL.SQLCODE
ROLLBACK;
SELECT COUNT(*) AS restes_sur_vil FROM reservation@lk_vil WHERE id_groupe = 'GRP_L6';
COMMIT;
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
SELECT COUNT(*) AS restes_tous_sites FROM v_reservation_global WHERE id_groupe = 'GRP_L6';
SELECT local_tran_id, state FROM dba_2pc_pending;

PROMPT ===== PANNE 2 : le site est indisponible quand la transaction l atteint =====
CONNECT system/oracle@localhost:1521/FREEPDB1
ALTER USER site_ven ACCOUNT LOCK;
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
INSERT INTO reservation@lk_vil SELECT 999999021, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', MIN(id_cours), 1 FROM cours@lk_vil;
BEGIN
    EXECUTE IMMEDIATE q'[INSERT INTO reservation@lk_ven VALUES (999999022, SYSTIMESTAMP, 1, 0, 'CONFIRMEE', 'GRP_L6', 1, 1)]';
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('ERREUR ATTENDUE sur le 2e site : ' || REPLACE(RTRIM(SQLERRM, CHR(10)), CHR(10), ' | '));
END;
/
PROMPT avant ROLLBACK, l ecriture du premier site est toujours en attente dans la transaction :
SELECT COUNT(*) AS en_attente_sur_vil FROM reservation@lk_vil WHERE id_groupe = 'GRP_L6';
ROLLBACK;
SELECT COUNT(*) AS apres_rollback_sur_vil FROM reservation@lk_vil WHERE id_groupe = 'GRP_L6';
COMMIT;

PROMPT ===== PANNE 3 : lecture globale pendant la panne, puis lectures locales =====
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
DECLARE
    v_n NUMBER;
    PROCEDURE lire(p_titre VARCHAR2, p_sql VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql INTO v_n;
        DBMS_OUTPUT.PUT_LINE(p_titre || ' : ' || v_n);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('ERREUR ATTENDUE, ' || p_titre || ' : ' || REPLACE(RTRIM(SQLERRM, CHR(10)), CHR(10), ' | '));
    END;
BEGIN
    lire('vue globale des reservations', 'SELECT COUNT(*) FROM v_reservation_global');
    lire('vue globale des cours', 'SELECT COUNT(*) FROM v_cours_global');
    lire('vue globale filtree sur Lyon', 'SELECT COUNT(*) FROM v_cours_global WHERE id_salle = 4');
    lire('site_vil par son lien', 'SELECT COUNT(*) FROM reservation@lk_vil');
    lire('site_lyo par son lien', 'SELECT COUNT(*) FROM reservation@lk_lyo');
    lire('base de reference du siege', 'SELECT COUNT(*) FROM reservation');
    COMMIT;
END;
/
PROMPT requetes locales, sur chaque site reste ouvert :
CONNECT site_vil/Site_vil_2026@localhost:1521/FREEPDB1
SELECT COUNT(*) AS reservations_vil_local FROM reservation;
CONNECT site_lyo/Site_lyo_2026@localhost:1521/FREEPDB1
SELECT COUNT(*) AS reservations_lyo_local FROM reservation;

PROMPT ===== REPRISE =====
CONNECT system/oracle@localhost:1521/FREEPDB1
ALTER USER site_ven ACCOUNT UNLOCK;
SELECT username, account_status FROM dba_users WHERE username LIKE 'SITE\_%' ESCAPE '\' ORDER BY username;
CONNECT club/club@localhost:1521/FREEPDB1
SET SERVEROUTPUT ON
SELECT (SELECT COUNT(*) FROM v_cours_global) AS cours_vue,
       (SELECT COUNT(*) FROM v_reservation_global) AS reservations_vue FROM dual;

EXIT
