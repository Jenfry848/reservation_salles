-- Supprime le cours de test 900001 et ses reservations (apres les deux sessions).
--   docker exec oracle-g8 sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/08_concurrence_nettoyage.sql
SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DELETE FROM reservation WHERE id_cours = 900001;
DELETE FROM groupe_reservation g
WHERE g.id_groupe LIKE 'GCONC%'
  AND NOT EXISTS (SELECT 1 FROM reservation r WHERE r.id_groupe = g.id_groupe);
DELETE FROM cours WHERE id_cours = 900001;
COMMIT;

SELECT COUNT(*) AS reservations FROM reservation;
