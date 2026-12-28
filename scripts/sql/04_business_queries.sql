-- ============================================================
-- L2 - 10 REQUETES METIER
-- Operation valide : cours existant, montant >= 0,
-- date de reservation anterieure ou egale au debut du cours.
-- ============================================================

-- Q1. Combien d'adherents sont rattaches a chaque salle ? (jointure externe)
SELECT s.id_salle, s.nom, COUNT(a.id_adherent) AS nb_adherents
FROM SALLE s
LEFT JOIN ADHERENT a ON a.id_salle = s.id_salle
GROUP BY s.id_salle, s.nom
ORDER BY nb_adherents DESC, s.id_salle;

-- Q2. Combien de cours et quelle capacite totale par categorie ? (jointure externe)
SELECT cat.libelle, COUNT(c.id_cours) AS nb_cours,
       SUM(c.capacite) AS capacite_totale
FROM CATEGORIE_COURS cat
LEFT JOIN COURS c ON c.id_categorie = cat.id_categorie
GROUP BY cat.id_categorie, cat.libelle
ORDER BY nb_cours DESC, cat.libelle;

-- Q3. Quels sites depassent 500 000 de chiffre d'affaires confirme ? (HAVING)
SELECT s.id_salle, s.ville, SUM(r.montant) AS chiffre_affaires
FROM SALLE s
JOIN COURS c ON c.id_salle = s.id_salle
JOIN RESERVATION r ON r.id_cours = c.id_cours
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY s.id_salle, s.ville
HAVING SUM(r.montant) > 500000
ORDER BY chiffre_affaires DESC;

-- Q4. Quels cours ont plus de places confirmees que leur capacite ? (HAVING)
SELECT c.id_cours, c.libelle, c.capacite,
       SUM(r.nb_places) AS places_reservees
FROM COURS c
JOIN RESERVATION r ON r.id_cours = c.id_cours
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY c.id_cours, c.libelle, c.capacite
HAVING SUM(r.nb_places) > c.capacite
ORDER BY places_reservees DESC, c.id_cours;

-- Q5. Quels adherents ont au moins une reservation valide ?
-- (sous-requete correlee ; total et 20 premieres lignes)
SELECT a.id_adherent, p.nom, p.prenom, COUNT(*) OVER () AS total
FROM ADHERENT a
JOIN PERSONNE p ON p.id_personne = a.id_personne
WHERE EXISTS (
  SELECT 1
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.id_adherent = a.id_adherent
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
)
ORDER BY a.id_adherent
FETCH FIRST 20 ROWS ONLY;

-- Q6. Quels adherents n'ont aucune reservation confirmee valide ?
-- (sous-requete correlee ; total et 20 premieres lignes)
SELECT a.id_adherent, p.nom, p.prenom, COUNT(*) OVER () AS total
FROM ADHERENT a
JOIN PERSONNE p ON p.id_personne = a.id_personne
WHERE NOT EXISTS (
  SELECT 1
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.id_adherent = a.id_adherent
    AND r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
)
ORDER BY a.id_adherent
FETCH FIRST 20 ROWS ONLY;

-- Q7. Quels sont les trois cours au plus fort chiffre d'affaires dans chaque site ?
-- (fonction de fenetrage ; les ex aequo sont conserves)
SELECT id_salle, ville, id_cours, libelle, chiffre_affaires, rang_site
FROM (
  SELECT id_salle, ville, id_cours, libelle, chiffre_affaires,
         RANK() OVER (PARTITION BY id_salle
                      ORDER BY chiffre_affaires DESC) AS rang_site
  FROM (
    SELECT s.id_salle, s.ville, c.id_cours, c.libelle,
           SUM(r.montant) AS chiffre_affaires
    FROM COURS c
    JOIN SALLE s ON s.id_salle = c.id_salle
    JOIN RESERVATION r ON r.id_cours = c.id_cours
    WHERE r.statut = 'CONFIRMEE'
      AND r.montant >= 0
      AND r.date_reservation <= c.debut
    GROUP BY s.id_salle, s.ville, c.id_cours, c.libelle
  )
)
WHERE rang_site <= 3
ORDER BY id_salle, rang_site, id_cours;

-- Q8. Quels groupes couvrent tous les sites qui organisent des cours ?
-- (division par comptage ; total et 20 premieres lignes)
SELECT r.id_groupe, COUNT(*) OVER () AS total
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
WHERE r.id_groupe IS NOT NULL
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY r.id_groupe
HAVING COUNT(DISTINCT c.id_salle) =
       (SELECT COUNT(DISTINCT id_salle) FROM COURS)
ORDER BY r.id_groupe
FETCH FIRST 20 ROWS ONLY;

-- Q9. Combien de reservations confirmees et d'adherents differents par salle ?
-- (jointures externes : le siege apparait avec 0)
SELECT s.id_salle, s.nom,
       COUNT(r.id_reservation) AS nb_reservations,
       COUNT(DISTINCT r.id_adherent) AS nb_adherents
FROM SALLE s
LEFT JOIN COURS c ON c.id_salle = s.id_salle
LEFT JOIN RESERVATION r
  ON r.id_cours = c.id_cours
 AND r.statut = 'CONFIRMEE'
 AND r.montant >= 0
 AND r.date_reservation <= c.debut
GROUP BY s.id_salle, s.nom
ORDER BY s.id_salle;

-- Q10. Comment evoluent les reservations confirmees valides mois par mois ?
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