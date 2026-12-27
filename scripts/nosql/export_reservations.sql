-- Aretes du graphe : une ligne par (personne, cours) sur les reservations confirmees
-- (RESERVATION ne contient que des operations valides). Aucune donnee nominative.
SET MARKUP CSV ON QUOTE ON
SET FEEDBACK OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE
SELECT a.id_personne AS "id_personne", r.id_cours AS "id_cours", COUNT(*) AS "nb"
FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
WHERE r.statut = 'CONFIRMEE'
GROUP BY a.id_personne, r.id_cours;
