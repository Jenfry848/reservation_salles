-- Comptes et roles de test pour L5. A lancer en SYSTEM avant 09.
SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

DROP USER IF EXISTS u_accueil CASCADE;
DROP USER IF EXISTS u_analyste CASCADE;
DROP USER IF EXISTS u_site_lyon CASCADE;
DROP ROLE IF EXISTS role_accueil;
DROP ROLE IF EXISTS role_analyste;
DROP ROLE IF EXISTS role_site_lyon;

CREATE ROLE role_accueil;
CREATE ROLE role_analyste;
CREATE ROLE role_site_lyon;
GRANT CREATE SESSION TO role_accueil;
GRANT CREATE SESSION TO role_analyste;
GRANT CREATE SESSION TO role_site_lyon;

CREATE USER u_accueil IDENTIFIED BY "Test_accueil_2026";
CREATE USER u_analyste IDENTIFIED BY "Test_analyste_2026";
CREATE USER u_site_lyon IDENTIFIED BY "Test_lyon_2026";
GRANT role_accueil TO u_accueil;
GRANT role_analyste TO u_analyste;
GRANT role_site_lyon TO u_site_lyon;
