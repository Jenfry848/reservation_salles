-- ============================================================
-- L2 - 10 REQUETES METIER
-- Les intitulés ci-dessous sont des exemples de requêtes métier
-- construites sur le modèle relationnel et les règles de validité.
-- ============================================================

-- Q1. Nombre d'adherents rattaches a chaque salle.
SELECT s.nom, COUNT(a.id_adherent) AS nb_adherents
FROM SALLE s
LEFT JOIN ADHERENT a ON a.id_salle = s.id_salle
GROUP BY s.id_salle, s.nom
ORDER BY nb_adherents DESC;

-- Q2. Nombre de cours et capacite totale par categorie.
SELECT cat.libelle, COUNT(c.id_cours) AS nb_cours,
       SUM(c.capacite) AS capacite_totale
FROM CATEGORIE_COURS cat
LEFT JOIN COURS c ON c.id_categorie = cat.id_categorie
GROUP BY cat.id_categorie, cat.libelle
ORDER BY nb_cours DESC;

-- Q3. Chiffre d'affaires confirme valide par site (HAVING).
SELECT s.ville, SUM(r.montant) AS chiffre_affaires
FROM SALLE s
JOIN COURS c ON c.id_salle = s.id_salle
JOIN RESERVATION r ON r.id_cours = c.id_cours
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY s.id_salle, s.ville
HAVING SUM(r.montant) > 0
ORDER BY chiffre_affaires DESC;

-- Q4. Cours dont le nombre de places confirmees valides depasse la capacite.
SELECT c.id_cours, c.libelle, c.capacite,
       SUM(r.nb_places) AS places_reservees
FROM COURS c
JOIN RESERVATION r ON r.id_cours = c.id_cours
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY c.id_cours, c.libelle, c.capacite
HAVING SUM(r.nb_places) > c.capacite
ORDER BY places_reservees DESC;

-- Q5. Adherents ayant au moins une reservation valide (sous-requete correlee).
SELECT a.id_adherent, a.nom, a.prenom
FROM ADHERENT a
WHERE EXISTS (
  SELECT 1
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.id_adherent = a.id_adherent
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
);

-- Q6. Adherents n'ayant aucune reservation confirmee valide.
SELECT a.id_adherent, a.nom, a.prenom
FROM ADHERENT a
WHERE NOT EXISTS (
  SELECT 1
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.id_adherent = a.id_adherent
    AND r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
);

-- Q7. Classement des cours par chiffre d'affaires dans chaque site (fonction fenetre).
SELECT ville, id_cours, libelle, chiffre_affaires,
       RANK() OVER (PARTITION BY ville ORDER BY chiffre_affaires DESC) AS rang_site
FROM (
  SELECT s.ville, c.id_cours, c.libelle, SUM(r.montant) AS chiffre_affaires
  FROM COURS c
  JOIN SALLE s ON s.id_salle = c.id_salle
  JOIN RESERVATION r ON r.id_cours = c.id_cours
  WHERE r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY s.ville, c.id_cours, c.libelle
);

-- Q8. Groupes de reservation qui couvrent tous les sites actifs du club
-- (division relationnelle via NOT EXISTS). Le siege est exclu : seuls les
-- sites ayant au moins un cours sont consideres.
SELECT g.id_groupe
FROM GROUPE_RESERVATION g
WHERE NOT EXISTS (
  SELECT 1
  FROM (SELECT DISTINCT id_salle FROM COURS) sites
  WHERE NOT EXISTS (
    SELECT 1
    FROM RESERVATION r
    JOIN COURS c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = g.id_groupe
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
      AND c.id_salle = sites.id_salle
  )
);


-- Q9. Adherents et leurs reservations eventuelles
SELECT
    a.id_adherent,
    a.nom,
    a.prenom,
    r.id_reservation,
    r.statut,
    c.libelle AS cours,
    s.ville
FROM ADHERENT a
LEFT JOIN RESERVATION r
    ON r.id_adherent = a.id_adherent
LEFT JOIN COURS c
    ON c.id_cours = r.id_cours
LEFT JOIN SALLE s
    ON s.id_salle = c.id_salle
ORDER BY a.id_adherent
FETCH FIRST 100 ROWS ONLY;


-- Q10. Evolution mensuelle des reservations valides confirmees.
SELECT TRUNC(r.date_reservation, 'MM') AS mois,
       COUNT(*) AS nb_reservations,
       SUM(r.nb_places) AS nb_places,
       SUM(r.montant) AS montant_total
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY TRUNC(r.date_reservation, 'MM')
ORDER BY mois;
