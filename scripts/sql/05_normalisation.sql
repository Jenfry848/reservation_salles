
-- ============================================================
-- PROJET DATA STORAGE SYSTEMS - GROUPE 08
-- LIVRABLE L3 : NORMALISATION
-- ============================================================

SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET FEEDBACK ON;
SET ECHO ON;

-- ============================================================
-- 1. SUPPRESSION DES OBJETS L3 PRECEDENTS
-- ============================================================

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

-- ============================================================
-- 2. CREATION DU FICHIER DES OPERATIONS A PLAT
-- ============================================================

CREATE TABLE OPERATIONS_A_PLAT AS
SELECT
    r.id_reservation,
    r.date_reservation,
    r.nb_places,
    r.montant,
    r.statut,
    r.id_groupe,

    a.id_adherent,
    a.nom AS nom_adherent,
    a.prenom AS prenom_adherent,
    a.email,
    a.telephone,
    a.ville AS ville_adherent,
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
JOIN COURS c ON c.id_cours = r.id_cours
JOIN CATEGORIE_COURS cat ON cat.id_categorie = c.id_categorie
JOIN SALLE s ON s.id_salle = c.id_salle;

ALTER TABLE OPERATIONS_A_PLAT
ADD CONSTRAINT PK_OPERATIONS_A_PLAT
PRIMARY KEY (id_reservation);

PROMPT === TABLE A PLAT CREEE ===

SELECT COUNT(*) AS nombre_operations
FROM OPERATIONS_A_PLAT;

-- ============================================================
-- 3. CONTROLE DES DEPENDANCES FONCTIONNELLES
-- ============================================================

PROMPT === CONTROLE DF ADHERENT ===

SELECT id_adherent
FROM OPERATIONS_A_PLAT
GROUP BY id_adherent
HAVING COUNT(DISTINCT nom_adherent) > 1
    OR COUNT(DISTINCT prenom_adherent) > 1
    OR COUNT(DISTINCT telephone) > 1
    OR COUNT(DISTINCT ville_adherent) > 1
    OR COUNT(DISTINCT date_inscription) > 1
    OR COUNT(DISTINCT id_salle_adherent) > 1;

PROMPT === CONTROLE DF COURS ===

SELECT id_cours
FROM OPERATIONS_A_PLAT
GROUP BY id_cours
HAVING COUNT(DISTINCT libelle_cours) > 1
    OR COUNT(DISTINCT debut_cours) > 1
    OR COUNT(DISTINCT duree_minutes) > 1
    OR COUNT(DISTINCT capacite) > 1
    OR COUNT(DISTINCT prix_unitaire) > 1
    OR COUNT(DISTINCT id_categorie) > 1
    OR COUNT(DISTINCT id_salle_cours) > 1;

PROMPT === CONTROLE DF CATEGORIE ===

SELECT id_categorie
FROM OPERATIONS_A_PLAT
GROUP BY id_categorie
HAVING COUNT(DISTINCT categorie) > 1;

PROMPT === CONTROLE DF SALLE ===

SELECT id_salle_cours
FROM OPERATIONS_A_PLAT
GROUP BY id_salle_cours
HAVING COUNT(DISTINCT nom_salle) > 1
    OR COUNT(DISTINCT ville_salle) > 1
    OR COUNT(DISTINCT role_salle) > 1;

-- ============================================================
-- 4. DECOMPOSITION EN 3NF
-- ============================================================

PROMPT === TABLES DU MODELE NORMALISE ===

SELECT table_name
FROM user_tables
WHERE table_name IN (
    'RESERVATION',
    'ADHERENT',
    'COURS',
    'CATEGORIE_COURS',
    'SALLE'
)
ORDER BY table_name;

-- ============================================================
-- 5. DENORMALISATION POUR LES ANALYSES
-- ============================================================

CREATE OR REPLACE VIEW V_RESERVATIONS_DENORMALISEES AS
SELECT
    r.id_reservation,
    r.date_reservation,
    r.nb_places,
    r.montant,
    r.statut,

    a.id_adherent,
    a.nom AS nom_adherent,
    a.prenom AS prenom_adherent,

    c.id_cours,
    c.libelle AS libelle_cours,
    c.debut AS debut_cours,

    cat.libelle AS categorie,

    s.id_salle,
    s.nom AS nom_salle,
    s.ville AS ville_salle

FROM RESERVATION r
JOIN ADHERENT a ON a.id_adherent = r.id_adherent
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
