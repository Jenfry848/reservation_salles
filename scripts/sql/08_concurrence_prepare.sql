-- Cree le cours de test 900001 (1 place), apres 01 a 06. A lancer avant chaque scenario :
--   docker exec oracle-g8 sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/08_concurrence_prepare.sql
SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DELETE FROM reservation WHERE id_cours = 900001;
DELETE FROM groupe_reservation g
WHERE g.id_groupe LIKE 'GCONC%'
  AND NOT EXISTS (SELECT 1 FROM reservation r WHERE r.id_groupe = g.id_groupe);
DELETE FROM cours WHERE id_cours = 900001;

-- cours dans 30 jours, sinon une reservation d'aujourd'hui est refusee
INSERT INTO cours (id_cours, libelle, debut, duree_minutes, capacite, prix_unitaire, id_categorie, id_salle)
SELECT 900001, 'TEST CONCURRENCE', SYSTIMESTAMP + INTERVAL '30' DAY, 60, 1, 10,
       MIN(id_categorie), 2
FROM categorie_cours;

COMMIT;

SELECT id_cours, capacite, pkg_reservation.places_restantes(id_cours) AS places_restantes
FROM cours WHERE id_cours = 900001;
