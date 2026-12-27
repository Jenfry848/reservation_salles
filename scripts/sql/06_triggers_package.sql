-- Audit, triggers et package de reservation (compte club, apres 01 et 02).
SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE

DROP TRIGGER IF EXISTS trg_resa_audit;
DROP TRIGGER IF EXISTS trg_resa_controle;
DROP PROCEDURE IF EXISTS p_reserver_sans_verrou;
DROP PACKAGE IF EXISTS pkg_reservation;
DROP TYPE IF EXISTS t_liste_cours;
DROP SEQUENCE IF EXISTS seq_reservation;
DROP TABLE IF EXISTS journal_audit_reservation PURGE;

-- demarre a 1000000 pour ne pas croiser les id des CSV
CREATE SEQUENCE seq_reservation START WITH 1000000;

CREATE TABLE journal_audit_reservation (
    id_audit         NUMBER GENERATED ALWAYS AS IDENTITY,
    date_operation   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    utilisateur      VARCHAR2(128) DEFAULT USER NOT NULL,
    operation        VARCHAR2(6) NOT NULL,
    id_reservation   NUMBER(10) NOT NULL,
    id_adherent      NUMBER(10),
    id_cours         NUMBER(10),
    ancien_statut    VARCHAR2(15),
    nouveau_statut   VARCHAR2(15),
    ancien_montant   NUMBER(10,2),
    nouveau_montant  NUMBER(10,2),
    anciennes_places NUMBER(5),
    nouvelles_places NUMBER(5),
    CONSTRAINT pk_journal_audit_resa PRIMARY KEY (id_audit),
    CONSTRAINT ck_journal_operation CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- audit dans la meme transaction : un ROLLBACK l'annule aussi
CREATE OR REPLACE TRIGGER trg_resa_audit
AFTER INSERT OR UPDATE OR DELETE ON reservation
FOR EACH ROW
DECLARE
    v_operation journal_audit_reservation.operation%TYPE;
BEGIN
    v_operation := CASE WHEN INSERTING THEN 'INSERT'
                        WHEN UPDATING THEN 'UPDATE'
                        ELSE 'DELETE' END;

    INSERT INTO journal_audit_reservation (
        operation, id_reservation, id_adherent, id_cours,
        ancien_statut, nouveau_statut, ancien_montant, nouveau_montant,
        anciennes_places, nouvelles_places)
    VALUES (
        v_operation,
        NVL(:NEW.id_reservation, :OLD.id_reservation),
        NVL(:NEW.id_adherent, :OLD.id_adherent),
        NVL(:NEW.id_cours, :OLD.id_cours),
        :OLD.statut, :NEW.statut, :OLD.montant, :NEW.montant,
        :OLD.nb_places, :NEW.nb_places);
END;
/

CREATE OR REPLACE TRIGGER trg_resa_controle
BEFORE INSERT OR UPDATE ON reservation
FOR EACH ROW
DECLARE
    v_debut cours.debut%TYPE;
    v_prix  cours.prix_unitaire%TYPE;
BEGIN
    SELECT debut, prix_unitaire
    INTO v_debut, v_prix
    FROM cours
    WHERE id_cours = :NEW.id_cours;

    IF :NEW.date_reservation > v_debut THEN
        RAISE_APPLICATION_ERROR(-20001,
            'Date de reservation posterieure au debut du cours ' || :NEW.id_cours);
    END IF;

    IF :NEW.montant <> v_prix * :NEW.nb_places THEN
        RAISE_APPLICATION_ERROR(-20002,
            'Montant different de prix_unitaire x nb_places pour le cours ' || :NEW.id_cours);
    END IF;
EXCEPTION
    -- cours absent : on laisse la cle etrangere fk_res_cours refuser la ligne
    WHEN NO_DATA_FOUND THEN NULL;
END;
/

CREATE OR REPLACE TYPE t_liste_cours AS TABLE OF NUMBER;
/

CREATE OR REPLACE PACKAGE pkg_reservation AS
    -- capacite - places confirmees (negatif si le cours est sur-reserve)
    FUNCTION places_restantes(p_id_cours IN NUMBER) RETURN NUMBER;

    -- Reserve tous les cours de la liste, ou aucun. Le COMMIT reste a l'appelant.
    PROCEDURE reserver_groupe(
        p_id_groupe   IN VARCHAR2,
        p_id_adherent IN NUMBER,
        p_cours       IN t_liste_cours,
        p_nb_places   IN NUMBER DEFAULT 1,
        p_date        IN DATE DEFAULT SYSDATE);
END pkg_reservation;
/

CREATE OR REPLACE PACKAGE BODY pkg_reservation AS

    FUNCTION places_confirmees(p_id_cours IN NUMBER) RETURN NUMBER IS
        v_places NUMBER;
    BEGIN
        SELECT NVL(SUM(nb_places), 0)
        INTO v_places
        FROM reservation
        WHERE id_cours = p_id_cours
          AND statut = 'CONFIRMEE';
        RETURN v_places;
    END places_confirmees;

    FUNCTION places_restantes(p_id_cours IN NUMBER) RETURN NUMBER IS
        v_capacite cours.capacite%TYPE;
    BEGIN
        SELECT capacite INTO v_capacite FROM cours WHERE id_cours = p_id_cours;
        RETURN v_capacite - places_confirmees(p_id_cours);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20012, 'Cours inexistant : ' || p_id_cours);
    END places_restantes;

    PROCEDURE reserver_groupe(
        p_id_groupe   IN VARCHAR2,
        p_id_adherent IN NUMBER,
        p_cours       IN t_liste_cours,
        p_nb_places   IN NUMBER DEFAULT 1,
        p_date        IN DATE DEFAULT SYSDATE)
    IS
        v_capacite cours.capacite%TYPE;
        v_prix     cours.prix_unitaire%TYPE;
        v_debut    cours.debut%TYPE;
    BEGIN
        SAVEPOINT sp_reserver_groupe;

        IF p_cours IS NULL OR p_cours.COUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20010, 'Liste de cours vide');
        END IF;

        IF p_nb_places IS NULL OR p_nb_places <= 0 OR p_nb_places <> TRUNC(p_nb_places) THEN
            RAISE_APPLICATION_ERROR(-20015, 'Nombre de places invalide : ' || p_nb_places);
        END IF;

        BEGIN
            INSERT INTO groupe_reservation (id_groupe) VALUES (p_id_groupe);
        EXCEPTION
            WHEN DUP_VAL_ON_INDEX THEN
                RAISE_APPLICATION_ERROR(-20014, 'Groupe deja utilise : ' || p_id_groupe);
        END;

-- verrous toujours pris par id croissant : pas d'interblocage
        FOR c IN (SELECT DISTINCT column_value AS id_cours
                  FROM TABLE(p_cours)
                  ORDER BY column_value)
        LOOP
            BEGIN
                SELECT capacite, prix_unitaire, debut
                INTO v_capacite, v_prix, v_debut
                FROM cours
                WHERE id_cours = c.id_cours
                FOR UPDATE;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    RAISE_APPLICATION_ERROR(-20012, 'Cours inexistant : ' || c.id_cours);
            END;

            IF p_date > v_debut THEN
                RAISE_APPLICATION_ERROR(-20013, 'Cours deja commence : ' || c.id_cours);
            END IF;

            -- lu apres l'obtention du verrou : voit les reservations deja validees
            IF places_confirmees(c.id_cours) + p_nb_places > v_capacite THEN
                RAISE_APPLICATION_ERROR(-20011, 'Cours complet : ' || c.id_cours);
            END IF;

            INSERT INTO reservation (id_reservation, date_reservation, nb_places, montant,
                                     statut, id_groupe, id_cours, id_adherent)
            VALUES (seq_reservation.NEXTVAL, p_date, p_nb_places, v_prix * p_nb_places,
                    'CONFIRMEE', p_id_groupe, c.id_cours, p_id_adherent);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_reserver_groupe;
            RAISE;
    END reserver_groupe;

END pkg_reservation;
/

-- version SANS verrou, seulement pour montrer l'anomalie (scripts 08)
CREATE OR REPLACE PROCEDURE p_reserver_sans_verrou(
    p_adherent  IN NUMBER,
    p_cours     IN NUMBER,
    p_pause_sec IN NUMBER)
IS
    v_capacite cours.capacite%TYPE;
    v_prix     cours.prix_unitaire%TYPE;
    v_places   NUMBER;
BEGIN
    SELECT capacite, prix_unitaire INTO v_capacite, v_prix
    FROM cours WHERE id_cours = p_cours;

    SELECT NVL(SUM(nb_places), 0) INTO v_places
    FROM reservation WHERE id_cours = p_cours AND statut = 'CONFIRMEE';

    IF v_places + 1 > v_capacite THEN
        RAISE_APPLICATION_ERROR(-20011, 'Cours complet : ' || p_cours);
    END IF;

    DBMS_OUTPUT.PUT_LINE('Controle OK : ' || v_places || ' place(s) prise(s) sur ' || v_capacite);
    DBMS_SESSION.SLEEP(p_pause_sec);

    INSERT INTO reservation (id_reservation, date_reservation, nb_places, montant,
                             statut, id_groupe, id_cours, id_adherent)
    VALUES (seq_reservation.NEXTVAL, SYSDATE, 1, v_prix, 'CONFIRMEE', NULL, p_cours, p_adherent);
END;
/

-- une erreur de compilation n'arrete pas le script, donc on verifie
SELECT object_type, object_name, status
FROM user_objects
WHERE object_name IN ('TRG_RESA_AUDIT', 'TRG_RESA_CONTROLE', 'T_LISTE_COURS',
                      'PKG_RESERVATION', 'P_RESERVER_SANS_VERROU', 'SEQ_RESERVATION')
ORDER BY object_type, object_name;

DECLARE
    v_nb NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_nb
    FROM user_objects
    WHERE object_name IN ('TRG_RESA_AUDIT', 'TRG_RESA_CONTROLE', 'T_LISTE_COURS',
                          'PKG_RESERVATION', 'P_RESERVER_SANS_VERROU')
      AND status <> 'VALID';
    IF v_nb > 0 THEN
        RAISE_APPLICATION_ERROR(-20099, v_nb || ' objet(s) L4 invalide(s)');
    END IF;
END;
/
