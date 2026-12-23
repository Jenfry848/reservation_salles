-- ============================================================
-- L2 - CONTROLES C1 a C9
-- ============================================================

-- C1 : nombre de personnes distinctes.
-- Email normalise : minuscules + suppression des espaces.
-- Sans email : chaque adherent est compte individuellement.
SELECT COUNT(DISTINCT
       CASE
         WHEN email IS NULL OR TRIM(email) IS NULL
           THEN 'SANS_EMAIL_' || TO_CHAR(id_adherent)
         ELSE LOWER(REGEXP_REPLACE(email, '[[:space:]]', ''))
       END) AS C1_personnes_distinctes
FROM ADHERENT;


-- C2 : opérations invalides, avec détail par motif

SELECT
    COUNT(*) AS c2_total_invalides,

    SUM(CASE
        WHEN INSTR(motif_rejet, 'COURS_INEXISTANT') > 0
        THEN 1 ELSE 0
    END) AS cours_inexistant,

    SUM(CASE
        WHEN INSTR(motif_rejet, 'MONTANT_NEGATIF') > 0
        THEN 1 ELSE 0
    END) AS montant_negatif,

    SUM(CASE
        WHEN INSTR(motif_rejet, 'DATE_APRES_DEBUT') > 0
        THEN 1 ELSE 0
    END) AS date_apres_debut

FROM REJET_RESERVATION;


-- C3 : nombre d'operations valides confirmees.
SELECT COUNT(*) AS C3_operations_valides_confirmees
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
WHERE r.montant >= 0
  AND r.date_reservation <= c.debut
  AND r.statut = 'CONFIRMEE';

-- C4 : jour avec le plus grand nombre d'operations valides (tous statuts).
SELECT jour, nb_operations
FROM (
  SELECT TRUNC(r.date_reservation) AS jour,
         COUNT(*) AS nb_operations,
         DENSE_RANK() OVER (ORDER BY COUNT(*) DESC) AS rang
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY TRUNC(r.date_reservation)
)
WHERE rang = 1
ORDER BY jour;

-- C5 : chiffre d'affaires par site, sur les operations valides confirmees.
SELECT s.id_salle, s.ville,
       SUM(r.montant) AS chiffre_affaires
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
JOIN SALLE s ON s.id_salle = c.id_salle
WHERE r.montant >= 0
  AND r.date_reservation <= c.debut
  AND r.statut = 'CONFIRMEE'
GROUP BY s.id_salle, s.ville
ORDER BY s.id_salle;

-- C6 : personnes ayant des operations valides sur au moins deux sites.
WITH personnes_sites AS (
  SELECT DISTINCT
         CASE
           WHEN a.email IS NULL OR TRIM(a.email) IS NULL
             THEN 'SANS_EMAIL_' || TO_CHAR(a.id_adherent)
           ELSE LOWER(REGEXP_REPLACE(a.email, '[[:space:]]', ''))
         END AS personne,
         c.id_salle
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  JOIN ADHERENT a ON a.id_adherent = r.id_adherent
  WHERE r.montant >= 0
    AND r.date_reservation <= c.debut
)
SELECT COUNT(*) AS C6_personnes_sur_au_moins_deux_sites
FROM (
  SELECT personne
  FROM personnes_sites
  GROUP BY personne
  HAVING COUNT(DISTINCT id_salle) >= 2
);

-- C7 : ressources dont les places confirmees valides depassent la capacite.
SELECT COUNT(*) AS C7_cours_en_surcharge
FROM (
  SELECT c.id_cours, c.capacite, SUM(r.nb_places) AS places_reservees
  FROM COURS c
  JOIN RESERVATION r ON r.id_cours = c.id_cours
  WHERE r.statut = 'CONFIRMEE'
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY c.id_cours, c.capacite
  HAVING SUM(r.nb_places) > c.capacite
);

-- C8 : groupes dont les operations valides concernent au moins deux sites.
SELECT COUNT(*) AS C8_groupes_sur_au_moins_deux_sites
FROM (
  SELECT r.id_groupe
  FROM RESERVATION r
  JOIN COURS c ON c.id_cours = r.id_cours
  WHERE r.id_groupe IS NOT NULL
    AND r.montant >= 0
    AND r.date_reservation <= c.debut
  GROUP BY r.id_groupe
  HAVING COUNT(DISTINCT c.id_salle) >= 2
);

-- C9 : nombre de places confirmees valides par categorie.
SELECT cat.libelle AS categorie,
       SUM(r.nb_places) AS places_confirmees
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
WHERE r.statut = 'CONFIRMEE'
  AND r.montant >= 0
  AND r.date_reservation <= c.debut
GROUP BY cat.libelle
ORDER BY cat.libelle;
