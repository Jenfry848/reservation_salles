CREATE TABLE REJET_RESERVATION (
    id_reservation NUMBER(10) NOT NULL,
    id_adherent NUMBER(10),
    id_cours NUMBER(10),
    date_reservation TIMESTAMP,
    nb_places NUMBER(5),
    montant NUMBER(10,2),
    statut VARCHAR2(15),
    id_groupe VARCHAR2(20),
    motif_rejet VARCHAR2(100) NOT NULL,
    date_rejet TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_rejet_reservation PRIMARY KEY (id_reservation)
);
