-- Club sportif multi-salles : création des tables (Oracle 23c)
SET SQLBLANKLINES ON;
WHENEVER SQLERROR EXIT SQL.SQLCODE;

DROP TABLE IF EXISTS EVALUER PURGE;
DROP TABLE IF EXISTS RESERVATION PURGE;
DROP TABLE IF EXISTS COURS PURGE;
DROP TABLE IF EXISTS GROUPE_RESERVATION PURGE;
DROP TABLE IF EXISTS ADHERENT PURGE;
DROP TABLE IF EXISTS PERSONNE PURGE;
DROP TABLE IF EXISTS CATEGORIE_COURS PURGE;
DROP TABLE IF EXISTS SALLE PURGE;

CREATE TABLE SALLE (
  id_salle NUMBER(10),
  nom      VARCHAR2(100) CONSTRAINT nn_salle_nom NOT NULL,
  ville    VARCHAR2(60)  CONSTRAINT nn_salle_ville NOT NULL,
  role     VARCHAR2(20)  CONSTRAINT nn_salle_role NOT NULL,
  id_salle_mere NUMBER(10),
  CONSTRAINT pk_salle PRIMARY KEY (id_salle),
  CONSTRAINT fk_salle_mere FOREIGN KEY (id_salle_mere) REFERENCES SALLE (id_salle),
  CONSTRAINT ck_salle_mere CHECK (
    (role = 'SIEGE' AND id_salle_mere IS NULL) OR
    (role = 'SITE' AND id_salle_mere IS NOT NULL))
);

CREATE TABLE CATEGORIE_COURS (
  id_categorie NUMBER(10),
  libelle      VARCHAR2(40) CONSTRAINT nn_categorie_libelle NOT NULL,
  CONSTRAINT pk_categorie_cours PRIMARY KEY (id_categorie),
  CONSTRAINT uq_categorie_libelle UNIQUE (libelle)
);

CREATE TABLE PERSONNE (
  id_personne NUMBER(10),
  nom         VARCHAR2(80) CONSTRAINT nn_pers_nom NOT NULL,
  prenom      VARCHAR2(80) CONSTRAINT nn_pers_prenom NOT NULL,
  telephone   VARCHAR2(20) CONSTRAINT nn_pers_tel NOT NULL,
  email_norm  VARCHAR2(150),
  CONSTRAINT pk_personne PRIMARY KEY (id_personne),
  CONSTRAINT uq_personne_email UNIQUE (email_norm)
);

CREATE TABLE ADHERENT (
  id_adherent      NUMBER(10),
  id_personne      NUMBER(10) CONSTRAINT nn_adh_personne NOT NULL,
  email            VARCHAR2(150),
  date_inscription DATE CONSTRAINT nn_adh_date NOT NULL,
  id_salle         NUMBER(10) CONSTRAINT nn_adh_salle NOT NULL,
  id_parrain       NUMBER(10),
  CONSTRAINT pk_adherent PRIMARY KEY (id_adherent),
  CONSTRAINT fk_adherent_personne FOREIGN KEY (id_personne) REFERENCES PERSONNE (id_personne),
  CONSTRAINT fk_adherent_salle FOREIGN KEY (id_salle) REFERENCES SALLE (id_salle),
  CONSTRAINT fk_adherent_parrain FOREIGN KEY (id_parrain) REFERENCES ADHERENT (id_adherent),
  CONSTRAINT ck_adherent_parrain CHECK (id_parrain <> id_adherent)
);

CREATE TABLE GROUPE_RESERVATION (
  id_groupe VARCHAR2(20),
  CONSTRAINT pk_groupe_reservation PRIMARY KEY (id_groupe)
);

CREATE TABLE COURS (
  id_cours      NUMBER(10),
  libelle       VARCHAR2(120) CONSTRAINT nn_cours_libelle NOT NULL,
  debut         TIMESTAMP CONSTRAINT nn_cours_debut NOT NULL,
  duree_minutes NUMBER(5) CONSTRAINT nn_cours_duree NOT NULL,
  capacite      NUMBER(5) CONSTRAINT nn_cours_capacite NOT NULL,
  prix_unitaire NUMBER(8,2) CONSTRAINT nn_cours_prix NOT NULL,
  id_categorie  NUMBER(10) CONSTRAINT nn_cours_categorie NOT NULL,
  id_salle      NUMBER(10) CONSTRAINT nn_cours_salle NOT NULL,
  CONSTRAINT pk_cours PRIMARY KEY (id_cours),
  CONSTRAINT fk_cours_categorie FOREIGN KEY (id_categorie) REFERENCES CATEGORIE_COURS (id_categorie),
  CONSTRAINT fk_cours_salle FOREIGN KEY (id_salle) REFERENCES SALLE (id_salle),
  CONSTRAINT ck_cours_duree CHECK (duree_minutes > 0),
  CONSTRAINT ck_cours_capacite CHECK (capacite > 0),
  CONSTRAINT ck_cours_prix CHECK (prix_unitaire >= 0)
);

CREATE TABLE RESERVATION (
  id_reservation   NUMBER(10),
  date_reservation TIMESTAMP CONSTRAINT nn_res_date NOT NULL,
  nb_places        NUMBER(5) CONSTRAINT nn_res_places NOT NULL,
  montant          NUMBER(10,2) CONSTRAINT nn_res_montant NOT NULL,
  statut           VARCHAR2(15) CONSTRAINT nn_res_statut NOT NULL,
  id_groupe        VARCHAR2(20),
  id_cours         NUMBER(10) CONSTRAINT nn_res_cours NOT NULL,
  id_adherent      NUMBER(10) CONSTRAINT nn_res_adherent NOT NULL,
  CONSTRAINT pk_reservation PRIMARY KEY (id_reservation),
  CONSTRAINT fk_res_groupe FOREIGN KEY (id_groupe) REFERENCES GROUPE_RESERVATION (id_groupe),
  CONSTRAINT fk_res_cours FOREIGN KEY (id_cours) REFERENCES COURS (id_cours),
  CONSTRAINT fk_res_adherent FOREIGN KEY (id_adherent) REFERENCES ADHERENT (id_adherent),
  CONSTRAINT ck_res_statut CHECK (statut IN ('CONFIRMEE', 'ANNULEE')),
  CONSTRAINT ck_res_places CHECK (nb_places > 0),
  CONSTRAINT ck_res_montant CHECK (montant >= 0)
);

CREATE TABLE EVALUER (
  id_adherent     NUMBER(10),
  id_cours        NUMBER(10),
  note            NUMBER(1) CONSTRAINT nn_eval_note NOT NULL,
  commentaire     VARCHAR2(500),
  date_evaluation DATE DEFAULT SYSDATE CONSTRAINT nn_eval_date NOT NULL,
  CONSTRAINT pk_evaluer PRIMARY KEY (id_adherent, id_cours),
  CONSTRAINT fk_eval_adherent FOREIGN KEY (id_adherent) REFERENCES ADHERENT (id_adherent),
  CONSTRAINT fk_eval_cours FOREIGN KEY (id_cours) REFERENCES COURS (id_cours),
  CONSTRAINT ck_eval_note CHECK (note BETWEEN 1 AND 5)
);

-- Index sur les clés étrangères : Oracle n'en crée pas. Sans eux, Q8 (division) relit
-- RESERVATION pour chaque groupe et dépasse plusieurs minutes (voir JOURNAL.md, L5).
CREATE INDEX idx_salle_mere ON SALLE (id_salle_mere);
CREATE INDEX idx_adherent_personne ON ADHERENT (id_personne);
CREATE INDEX idx_adherent_salle ON ADHERENT (id_salle);
CREATE INDEX idx_adherent_parrain ON ADHERENT (id_parrain);
CREATE INDEX idx_cours_categorie ON COURS (id_categorie);
CREATE INDEX idx_cours_salle ON COURS (id_salle);
CREATE INDEX idx_res_groupe ON RESERVATION (id_groupe);
CREATE INDEX idx_res_cours ON RESERVATION (id_cours);
CREATE INDEX idx_res_adherent ON RESERVATION (id_adherent);
CREATE INDEX idx_eval_cours ON EVALUER (id_cours);

SELECT table_name FROM user_tables ORDER BY table_name;