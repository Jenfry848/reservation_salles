-- Tables d'un site, appele par 10_distribution.sql. &1 = id_salle.
-- Pas de cle etrangere vers le siege : impossible a travers un lien.
CREATE TABLE cours (
    id_cours      NUMBER(10)    NOT NULL,
    libelle       VARCHAR2(120) NOT NULL,
    debut         TIMESTAMP     NOT NULL,
    duree_minutes NUMBER(5)     NOT NULL,
    capacite      NUMBER(5)     NOT NULL,
    prix_unitaire NUMBER(8,2)   NOT NULL,
    id_categorie  NUMBER(10)    NOT NULL,
    id_salle      NUMBER(10)    NOT NULL,
    CONSTRAINT pk_cours PRIMARY KEY (id_cours),
    -- predicat de fragmentation : un cours d'une autre salle est refuse
    CONSTRAINT ck_cours_fragment CHECK (id_salle = &1),
    CONSTRAINT ck_cours_duree CHECK (duree_minutes BETWEEN 15 AND 240),
    CONSTRAINT ck_cours_capacite CHECK (capacite > 0),
    CONSTRAINT ck_cours_prix CHECK (prix_unitaire >= 0)
);

CREATE TABLE reservation (
    id_reservation   NUMBER(10)   NOT NULL,
    date_reservation TIMESTAMP    NOT NULL,
    nb_places        NUMBER(5)    NOT NULL,
    montant          NUMBER(10,2) NOT NULL,
    statut           VARCHAR2(15) NOT NULL,
    id_groupe        VARCHAR2(20),
    id_cours         NUMBER(10)   NOT NULL,
    id_adherent      NUMBER(10)   NOT NULL,
    CONSTRAINT pk_reservation PRIMARY KEY (id_reservation),
    -- fragmentation derivee : la reservation suit le site de son cours
    CONSTRAINT fk_res_cours FOREIGN KEY (id_cours) REFERENCES cours(id_cours),
    CONSTRAINT ck_res_statut CHECK (statut IN ('CONFIRMEE', 'ANNULEE')),
    CONSTRAINT ck_res_places CHECK (nb_places > 0)
);

CREATE INDEX idx_res_cours ON reservation(id_cours);
