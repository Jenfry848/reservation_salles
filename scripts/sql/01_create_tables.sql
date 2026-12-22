
-- =====================================================
-- PROJET : GESTION D'UN CLUB SPORTIF
-- SGBD : ORACLE 23c
-- CREATION DES TABLES
-- =====================================================
SET SQLBLANKLINES ON;
WHENEVER SQLERROR EXIT SQL.SQLCODE;
-- 1. TABLE SALLE
CREATE TABLE SALLE (
    id_salle NUMBER(10) NOT NULL,
    nom VARCHAR2(100) NOT NULL,
    ville VARCHAR2(60) NOT NULL,
    role VARCHAR2(20) NOT NULL,

    CONSTRAINT pk_salle PRIMARY KEY (id_salle)
);

-- 2. TABLE CATEGORIE_COURS
CREATE TABLE CATEGORIE_COURS (
    id_categorie NUMBER(10) NOT NULL,
    libelle VARCHAR2(40) NOT NULL,

    CONSTRAINT pk_categorie_cours PRIMARY KEY (id_categorie),
    CONSTRAINT uq_categorie_libelle UNIQUE (libelle)
);

-- 3. TABLE ADHERENT
CREATE TABLE ADHERENT (
    id_adherent NUMBER(10) NOT NULL,
    nom VARCHAR2(80) NOT NULL,
    prenom VARCHAR2(80) NOT NULL,
    email VARCHAR2(150),
    telephone VARCHAR2(20) NOT NULL,
    ville VARCHAR2(60) NOT NULL,
    date_inscription DATE NOT NULL,
    id_salle NUMBER(10) NOT NULL,

    CONSTRAINT pk_adherent PRIMARY KEY (id_adherent),
    CONSTRAINT fk_adherent_salle
        FOREIGN KEY (id_salle)
        REFERENCES SALLE(id_salle)
);

-- 4. TABLE GROUPE_RESERVATION
CREATE TABLE GROUPE_RESERVATION (
    id_groupe VARCHAR2(20) NOT NULL,

    CONSTRAINT pk_groupe_reservation PRIMARY KEY (id_groupe)
);

-- 5. TABLE COURS
CREATE TABLE COURS (
    id_cours NUMBER(10) NOT NULL,
    libelle VARCHAR2(120) NOT NULL,
    debut TIMESTAMP NOT NULL,
    duree_minutes NUMBER(5) NOT NULL,
    capacite NUMBER(5) NOT NULL,
    prix_unitaire NUMBER(8,2) NOT NULL,
    id_categorie NUMBER(10) NOT NULL,
    id_salle NUMBER(10) NOT NULL,

    CONSTRAINT pk_cours PRIMARY KEY (id_cours),

    CONSTRAINT fk_cours_categorie
        FOREIGN KEY (id_categorie)
        REFERENCES CATEGORIE_COURS(id_categorie),

    CONSTRAINT fk_cours_salle
        FOREIGN KEY (id_salle)
        REFERENCES SALLE(id_salle)
);

-- 6. TABLE RESERVATION
CREATE TABLE RESERVATION (
    id_reservation NUMBER(10) NOT NULL,
    date_reservation TIMESTAMP NOT NULL,
    nb_places NUMBER(5) NOT NULL,
    montant NUMBER(10,2) NOT NULL,
    statut VARCHAR2(15) NOT NULL,
    id_groupe VARCHAR2(20),
    id_cours NUMBER(10) NOT NULL,
    id_adherent NUMBER(10) NOT NULL,

    CONSTRAINT pk_reservation PRIMARY KEY (id_reservation),

    CONSTRAINT fk_res_groupe
        FOREIGN KEY (id_groupe)
        REFERENCES GROUPE_RESERVATION(id_groupe),

    CONSTRAINT fk_res_cours
        FOREIGN KEY (id_cours)
        REFERENCES COURS(id_cours),

    CONSTRAINT fk_res_adherent
        FOREIGN KEY (id_adherent)
        REFERENCES ADHERENT(id_adherent),

    CONSTRAINT ck_res_statut
        CHECK (statut IN ('CONFIRMEE', 'ANNULEE'))
);

-- =====================================================
-- VERIFICATION
-- =====================================================

SELECT table_name
FROM user_tables
ORDER BY table_name;
