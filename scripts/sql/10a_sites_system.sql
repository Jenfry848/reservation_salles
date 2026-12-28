-- (Re)cree les comptes SITE_VIL, SITE_VEN et SITE_LYO. A lancer en SYSTEM.
SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

-- des sessions des liens peuvent revenir (ORA-01940) : on les tue et on recommence
SET SERVEROUTPUT ON
DECLARE
    PROCEDURE supprimer(p_compte VARCHAR2) IS
        e_connecte EXCEPTION;
        PRAGMA EXCEPTION_INIT(e_connecte, -1940);
    BEGIN
        FOR essai IN 1 .. 20 LOOP
            FOR s IN (SELECT sid, serial#, module FROM v$session WHERE username = p_compte) LOOP
                BEGIN
                    EXECUTE IMMEDIATE 'ALTER SYSTEM KILL SESSION ''' || s.sid || ',' || s.serial# || ''' IMMEDIATE';
                    DBMS_OUTPUT.PUT_LINE('session tuee : ' || p_compte || ' (module ' || s.module || ')');
                EXCEPTION
                    WHEN OTHERS THEN
                        IF SQLCODE NOT IN (-30, -31) THEN RAISE; END IF;  -- deja partie
                END;
            END LOOP;
            BEGIN
                EXECUTE IMMEDIATE 'DROP USER IF EXISTS ' || p_compte || ' CASCADE';
                DBMS_OUTPUT.PUT_LINE('compte supprime ou absent : ' || p_compte || ' (essai ' || essai || ')');
                RETURN;
            EXCEPTION
                WHEN e_connecte THEN DBMS_SESSION.SLEEP(2);
            END;
        END LOOP;
        RAISE_APPLICATION_ERROR(-20061, 'compte ' || p_compte || ' toujours connecte apres 20 essais');
    END;
BEGIN
    supprimer('SITE_VIL');
    supprimer('SITE_VEN');
    supprimer('SITE_LYO');
END;
/

CREATE USER site_vil IDENTIFIED BY "Site_vil_2026" QUOTA UNLIMITED ON users;
CREATE USER site_ven IDENTIFIED BY "Site_ven_2026" QUOTA UNLIMITED ON users;
CREATE USER site_lyo IDENTIFIED BY "Site_lyo_2026" QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE TO site_vil;
GRANT CREATE SESSION, CREATE TABLE TO site_ven;
GRANT CREATE SESSION, CREATE TABLE TO site_lyo;

EXIT
