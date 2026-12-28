-- Noeuds Cours : seulement les cours ayant au moins une reservation confirmee.
SET MARKUP CSV ON QUOTE ON
SET FEEDBACK OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE
SELECT c.id_cours AS "id_cours", c.libelle AS "libelle", g.libelle AS "categorie", s.ville AS "site",
       TO_CHAR(c.debut, 'YYYY-MM-DD"T"HH24:MI:SS') AS "debut"
FROM cours c
JOIN categorie_cours g ON g.id_categorie = c.id_categorie
JOIN salle s ON s.id_salle = c.id_salle
WHERE EXISTS (SELECT 1 FROM reservation r WHERE r.id_cours = c.id_cours AND r.statut = 'CONFIRMEE');
