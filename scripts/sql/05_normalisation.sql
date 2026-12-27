
-- L3 : normalisation. A lancer apres 02_load_data.sql.

SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET FEEDBACK ON;
SET ECHO ON;

BEGIN
    EXECUTE IMMEDIATE 'DROP VIEW V_RESERVATIONS_DENORMALISEES';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE OPERATIONS_A_PLAT PURGE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE OPERATIONS_A_PLAT AS
SELECT
    r.id_reservation,
    r.date_reservation,
    r.nb_places,
    r.montant,
    r.statut,
    r.id_groupe,

    a.id_adherent,
    p.nom AS nom_adherent,
    p.prenom AS prenom_adherent,
    a.email,
    p.telephone,
    a.date_inscription,
    a.id_salle AS id_salle_adherent,

    c.id_cours,
    c.libelle AS libelle_cours,
    c.debut AS debut_cours,
    c.duree_minutes,
    c.capacite,
    c.prix_unitaire,

    cat.id_categorie,
    cat.libelle AS categorie,

    s.id_salle AS id_salle_cours,
    s.nom AS nom_salle,
    s.ville AS ville_salle,
    s.role AS role_salle

FROM RESERVATION r
JOIN ADHERENT a ON a.id_adherent = r.id_adherent
JOIN PERSONNE p ON p.id_personne = a.id_personne
JOIN COURS c ON c.id_cours = r.id_cours
JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
JOIN SALLE s ON s.id_salle = c.id_salle;

ALTER TABLE OPERATIONS_A_PLAT
ADD CONSTRAINT PK_OPERATIONS_A_PLAT
PRIMARY KEY (id_reservation);

PROMPT === TABLE A PLAT CREEE ===

SELECT COUNT(*) AS nombre_operations
FROM OPERATIONS_A_PLAT;

-- Chaque test affiche un nombre de violations : 0 = la dependance fonctionnelle est vraie.

PROMPT === CONTROLE DF ADHERENT (F1 : id_adherent -> fiche) ===

SELECT 'F1 id_adherent -> fiche' AS df, COUNT(*) AS violations
FROM (
SELECT id_adherent
FROM OPERATIONS_A_PLAT
GROUP BY id_adherent
HAVING COUNT(DISTINCT nom_adherent) > 1
    OR COUNT(DISTINCT prenom_adherent) > 1
    OR COUNT(DISTINCT email) > 1
    OR COUNT(DISTINCT telephone) > 1
    OR COUNT(DISTINCT date_inscription) > 1
    OR COUNT(DISTINCT id_salle_adherent) > 1
);

PROMPT === CONTROLE DF COURS (F2 : id_cours -> attributs du cours) ===

SELECT 'F2 id_cours -> attributs du cours' AS df, COUNT(*) AS violations
FROM (
SELECT id_cours
FROM OPERATIONS_A_PLAT
GROUP BY id_cours
HAVING COUNT(DISTINCT libelle_cours) > 1
    OR COUNT(DISTINCT debut_cours) > 1
    OR COUNT(DISTINCT duree_minutes) > 1
    OR COUNT(DISTINCT capacite) > 1
    OR COUNT(DISTINCT prix_unitaire) > 1
    OR COUNT(DISTINCT id_categorie) > 1
    OR COUNT(DISTINCT id_salle_cours) > 1
);

PROMPT === CONTROLE DF CATEGORIE (id_categorie -> libelle) ===

SELECT 'id_categorie -> libelle' AS df, COUNT(*) AS violations
FROM (
SELECT id_categorie
FROM OPERATIONS_A_PLAT
GROUP BY id_categorie
HAVING COUNT(DISTINCT categorie) > 1
);

PROMPT === CONTROLE DF SALLE (F4 : id_salle du cours -> nom, ville, role) ===

SELECT 'F4 id_salle du cours -> ville' AS df, COUNT(*) AS violations
FROM (
SELECT id_salle_cours
FROM OPERATIONS_A_PLAT
GROUP BY id_salle_cours
HAVING COUNT(DISTINCT nom_salle) > 1
    OR COUNT(DISTINCT ville_salle) > 1
    OR COUNT(DISTINCT role_salle) > 1
);

-- F3 et F5 : colonnes absentes du modele, on lit les tables externes de 02_load_data
PROMPT === CONTROLE DF F3 : id_salle de l'adherent -> ville (donnees sources) ===

SELECT 'F3 id_salle -> ville (adherent)' AS df, COUNT(*) AS violations
FROM (
SELECT id_salle
FROM ext_adherents
GROUP BY id_salle
HAVING COUNT(DISTINCT ville) > 1
);

SELECT 'F3 bis : ville adherent <> ville de sa salle' AS df, COUNT(*) AS violations
FROM ext_adherents e
JOIN SALLE s ON s.id_salle = TO_NUMBER(TRIM(e.id_salle))
WHERE e.ville <> s.ville;

PROMPT === CONTROLE DF F5 : e-mail normalise -> nom, prenom, telephone (donnees sources) ===

SELECT 'F5 email normalise -> nom, prenom, telephone' AS df, COUNT(*) AS violations
FROM (
SELECT LOWER(REGEXP_REPLACE(email, '[[:space:]]', '')) AS email_norm
FROM ext_adherents
WHERE email IS NOT NULL
GROUP BY LOWER(REGEXP_REPLACE(email, '[[:space:]]', ''))
HAVING COUNT(DISTINCT nom) > 1
    OR COUNT(DISTINCT prenom) > 1
    OR COUNT(DISTINCT telephone) > 1
);

PROMPT === CONTROLE F6 : montant = prix_unitaire x nb_places ===

SELECT 'F6 montant = prix_unitaire x nb_places' AS df, COUNT(*) AS violations
FROM OPERATIONS_A_PLAT
WHERE montant <> prix_unitaire * nb_places;

-- Contre-exemples : dependances qui NE sont PAS vraies (violations > 0 attendues).
PROMPT === CONTRE-EXEMPLE N1 : id_groupe -> id_adherent ===

SELECT 'N1 id_groupe -> id_adherent' AS df, COUNT(*) AS violations
FROM (
SELECT id_groupe
FROM OPERATIONS_A_PLAT
WHERE id_groupe IS NOT NULL
GROUP BY id_groupe
HAVING COUNT(DISTINCT id_adherent) > 1
);

PROMPT === CONTRE-EXEMPLE N2 : (id_adherent, id_cours) -> id_reservation ===

SELECT 'N2 (id_adherent, id_cours) -> id_reservation' AS df, COUNT(*) AS violations
FROM (
SELECT id_adherent, id_cours
FROM OPERATIONS_A_PLAT
GROUP BY id_adherent, id_cours
HAVING COUNT(DISTINCT id_reservation) > 1
);

-- Decomposition en 3NF

PROMPT === TABLES DU MODELE NORMALISE ===

SELECT table_name
FROM user_tables
WHERE table_name IN (
    'RESERVATION',
    'ADHERENT',
    'PERSONNE',
    'COURS',
    'CATEGORIE_COURS',
    'GROUPE_RESERVATION',
    'SALLE'
)
ORDER BY table_name;

PROMPT === DECOMPOSITION SANS PERTE : jointure des tables du modele ===

SELECT COUNT(*) AS lignes_jointure_modele
FROM RESERVATION r
JOIN ADHERENT a ON a.id_adherent = r.id_adherent
JOIN PERSONNE p ON p.id_personne = a.id_personne
JOIN COURS c ON c.id_cours = r.id_cours
JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
JOIN SALLE s ON s.id_salle = c.id_salle
LEFT JOIN GROUPE_RESERVATION g ON g.id_groupe = r.id_groupe;

SELECT COUNT(*) AS lignes_table_a_plat
FROM OPERATIONS_A_PLAT;

-- Ecart ligne a ligne entre la jointure du modele et la table a plat (0 et 0 = sans perte)
SELECT COUNT(*) AS lignes_en_trop_ou_manquantes
FROM (
    (SELECT r.id_reservation, r.date_reservation, r.nb_places, r.montant, r.statut, r.id_groupe,
            a.id_adherent, p.nom, p.prenom, a.email, p.telephone, a.date_inscription, a.id_salle,
            c.id_cours, c.libelle, c.debut, c.duree_minutes, c.capacite, c.prix_unitaire,
            cat.id_categorie, cat.libelle AS categorie, s.id_salle AS id_salle_cours, s.nom AS nom_salle,
            s.ville, s.role
     FROM RESERVATION r
     JOIN ADHERENT a ON a.id_adherent = r.id_adherent
     JOIN PERSONNE p ON p.id_personne = a.id_personne
     JOIN COURS c ON c.id_cours = r.id_cours
     JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
     JOIN SALLE s ON s.id_salle = c.id_salle
     MINUS
     SELECT id_reservation, date_reservation, nb_places, montant, statut, id_groupe,
            id_adherent, nom_adherent, prenom_adherent, email, telephone, date_inscription, id_salle_adherent,
            id_cours, libelle_cours, debut_cours, duree_minutes, capacite, prix_unitaire,
            id_categorie, categorie, id_salle_cours, nom_salle, ville_salle, role_salle
     FROM OPERATIONS_A_PLAT)
    UNION ALL
    (SELECT id_reservation, date_reservation, nb_places, montant, statut, id_groupe,
            id_adherent, nom_adherent, prenom_adherent, email, telephone, date_inscription, id_salle_adherent,
            id_cours, libelle_cours, debut_cours, duree_minutes, capacite, prix_unitaire,
            id_categorie, categorie, id_salle_cours, nom_salle, ville_salle, role_salle
     FROM OPERATIONS_A_PLAT
     MINUS
     SELECT r.id_reservation, r.date_reservation, r.nb_places, r.montant, r.statut, r.id_groupe,
            a.id_adherent, p.nom, p.prenom, a.email, p.telephone, a.date_inscription, a.id_salle,
            c.id_cours, c.libelle, c.debut, c.duree_minutes, c.capacite, c.prix_unitaire,
            cat.id_categorie, cat.libelle, s.id_salle, s.nom,
            s.ville, s.role
     FROM RESERVATION r
     JOIN ADHERENT a ON a.id_adherent = r.id_adherent
     JOIN PERSONNE p ON p.id_personne = a.id_personne
     JOIN COURS c ON c.id_cours = r.id_cours
     JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
     JOIN SALLE s ON s.id_salle = c.id_salle)
);

-- Ecart sur montant = prix_unitaire x nb_places dans le modele normalise
SELECT COUNT(*) AS ecarts_montant
FROM RESERVATION r
JOIN COURS c ON c.id_cours = r.id_cours
WHERE r.montant <> c.prix_unitaire * r.nb_places;

-- Denormalisation pour les analyses

CREATE OR REPLACE VIEW V_RESERVATIONS_DENORMALISEES AS
SELECT
    r.id_reservation,
    r.date_reservation,
    r.nb_places,
    r.montant,
    r.statut,

    a.id_adherent,
    p.nom AS nom_adherent,
    p.prenom AS prenom_adherent,

    c.id_cours,
    c.libelle AS libelle_cours,
    c.debut AS debut_cours,

    cat.libelle AS categorie,

    s.id_salle,
    s.nom AS nom_salle,
    s.ville AS ville_salle

FROM RESERVATION r
JOIN ADHERENT a ON a.id_adherent = r.id_adherent
JOIN PERSONNE p ON p.id_personne = a.id_personne
JOIN COURS c ON c.id_cours = r.id_cours
JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
JOIN SALLE s ON s.id_salle = c.id_salle;

PROMPT === VERIFICATION DE LA VUE ===

SELECT COUNT(*) AS nombre_lignes
FROM V_RESERVATIONS_DENORMALISEES;

SELECT *
FROM V_RESERVATIONS_DENORMALISEES
FETCH FIRST 10 ROWS ONLY;

PROMPT ============================================================
PROMPT FIN DU SCRIPT L3
PROMPT ============================================================
