-- Tests T1 a T5 (compte club, apres 06). Pas de COMMIT, ROLLBACK a la fin.
SET SERVEROUTPUT ON
SET SQLBLANKLINES ON
SET FEEDBACK ON
SET LINESIZE 160
SET PAGESIZE 100
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

DECLARE
    v_audit_debut NUMBER;
    v_nb_resa     NUMBER;
    v_nb_audit    NUMBER;
    v_nb          NUMBER;
    v_cours       cours%ROWTYPE;
    v_liste       t_liste_cours := t_liste_cours();
    v_date        DATE;
    v_complet     NUMBER;
    v_nb_complets NUMBER;
    v_nb_ins      NUMBER;
    v_nb_upd      NUMBER;
    v_nb_del      NUMBER;

    PROCEDURE verifier(p_condition BOOLEAN, p_test VARCHAR2) IS
    BEGIN
        IF p_condition IS NULL OR NOT p_condition THEN
            RAISE_APPLICATION_ERROR(-20099, p_test || ' : ECHEC');
        END IF;
    END;

    -- premiere ligne du message (sans la pile des appels)
    FUNCTION message RETURN VARCHAR2 IS
    BEGIN
        RETURN REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+');
    END;

    FUNCTION nb_audit_test RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v FROM journal_audit_reservation WHERE id_audit > v_audit_debut;
        RETURN v;
    END;
BEGIN
    SELECT NVL(MAX(id_audit), 0) INTO v_audit_debut FROM journal_audit_reservation;
    SELECT COUNT(*) INTO v_nb_resa FROM reservation;
    DBMS_OUTPUT.PUT_LINE('Depart : ' || v_nb_resa || ' reservations');

    SELECT * INTO v_cours FROM cours
    WHERE id_cours = (SELECT MIN(id_cours) FROM cours);

    -- T1 : date de reservation apres le debut du cours
    BEGIN
        INSERT INTO reservation (id_reservation, date_reservation, nb_places, montant,
                                 statut, id_cours, id_adherent)
        VALUES (seq_reservation.NEXTVAL, v_cours.debut + INTERVAL '1' DAY, 1,
                v_cours.prix_unitaire, 'CONFIRMEE', v_cours.id_cours, 1);
        verifier(FALSE, 'T1 (insertion acceptee)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20001 THEN RAISE; END IF;
            DBMS_OUTPUT.PUT_LINE('T1 OK - refus : ' || message);
    END;

    -- T2 : montant different de prix_unitaire x nb_places
    BEGIN
        INSERT INTO reservation (id_reservation, date_reservation, nb_places, montant,
                                 statut, id_cours, id_adherent)
        VALUES (seq_reservation.NEXTVAL, v_cours.debut - INTERVAL '1' DAY, 2,
                v_cours.prix_unitaire * 2 + 1, 'CONFIRMEE', v_cours.id_cours, 1);
        verifier(FALSE, 'T2 (insertion acceptee)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20002 THEN RAISE; END IF;
            DBMS_OUTPUT.PUT_LINE('T2 OK - refus : ' || message);
    END;

    verifier(nb_audit_test = 0, 'T1/T2 (lignes dans le journal)');

    -- T3 : groupe GTEST01, un cours avec de la place sur chacun des 3 sites
    FOR c IN (SELECT c.id_salle, MIN(c.id_cours) AS id_cours
              FROM cours c
              JOIN salle s ON s.id_salle = c.id_salle AND s.role = 'SITE'
              WHERE pkg_reservation.places_restantes(c.id_cours) >= 1
                AND c.id_cours <= 300
              GROUP BY c.id_salle
              ORDER BY c.id_salle)
    LOOP
        v_liste.EXTEND;
        v_liste(v_liste.COUNT) := c.id_cours;
        DBMS_OUTPUT.PUT_LINE('T3 cours ' || c.id_cours || ' (salle ' || c.id_salle || '), places restantes avant : '
                             || pkg_reservation.places_restantes(c.id_cours));
    END LOOP;
    verifier(v_liste.COUNT = 3, 'T3 (3 sites)');

    -- date de reservation : la veille du premier des 3 cours
    SELECT CAST(MIN(debut) AS DATE) - 1 INTO v_date
    FROM cours
    WHERE id_cours IN (SELECT column_value FROM TABLE(v_liste));

    pkg_reservation.reserver_groupe('GTEST01', 1, v_liste, 1, v_date);

    SELECT COUNT(*), COUNT(DISTINCT c.id_salle) INTO v_nb, v_complet
    FROM reservation r JOIN cours c ON c.id_cours = r.id_cours
    WHERE r.id_groupe = 'GTEST01';
    verifier(v_nb = 3 AND v_complet = 3, 'T3');
    DBMS_OUTPUT.PUT_LINE('T3 OK - GTEST01 : ' || v_nb || ' reservations sur ' || v_complet || ' sites');

    -- T4 : GTEST02 = 2 cours libres (numeros plus petits, donc traites et inseres
    -- d'abord) + un cours complet parmi les sur-reserves : rien ne doit rester
    SELECT COUNT(*), MAX(id_cours) INTO v_nb_complets, v_complet
    FROM (SELECT c.id_cours
          FROM cours c
          JOIN reservation r ON r.id_cours = c.id_cours AND r.statut = 'CONFIRMEE'
          WHERE r.id_groupe IS NULL OR r.id_groupe <> 'GTEST01'
          GROUP BY c.id_cours, c.capacite
          HAVING SUM(r.nb_places) > c.capacite);
    verifier(v_nb_complets = 38, 'T4 (38 cours sur-reserves attendus)');

    SELECT CAST(debut AS DATE) - 1 INTO v_date FROM cours WHERE id_cours = v_complet;

    v_liste := t_liste_cours();
    FOR c IN (SELECT id_cours
              FROM cours
              WHERE id_cours < v_complet
                AND CAST(debut AS DATE) >= v_date + 1
                AND pkg_reservation.places_restantes(id_cours) >= 1
              ORDER BY id_cours
              FETCH FIRST 2 ROWS ONLY)
    LOOP
        v_liste.EXTEND;
        v_liste(v_liste.COUNT) := c.id_cours;
    END LOOP;
    verifier(v_liste.COUNT = 2, 'T4 (2 cours libres)');
    DBMS_OUTPUT.PUT_LINE('T4 cours libres ' || v_liste(1) || ' et ' || v_liste(2)
                         || ', cours complet ' || v_complet || ' (places restantes : '
                         || pkg_reservation.places_restantes(v_complet) || ')');
    v_liste.EXTEND;
    v_liste(v_liste.COUNT) := v_complet;

    SELECT COUNT(*) INTO v_nb_resa FROM reservation;
    v_nb_audit := nb_audit_test;

    BEGIN
        pkg_reservation.reserver_groupe('GTEST02', 2, v_liste, 1, v_date);
        verifier(FALSE, 'T4 (groupe accepte)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -20011 THEN RAISE; END IF;
            DBMS_OUTPUT.PUT_LINE('T4 OK - refus : ' || message);
    END;

    SELECT COUNT(*) - v_nb_resa INTO v_nb FROM reservation;
    verifier(v_nb = 0, 'T4 (reservations creees)');
    verifier(nb_audit_test = v_nb_audit, 'T4 (lignes d''audit restees)');
    SELECT COUNT(*) INTO v_nb FROM groupe_reservation WHERE id_groupe = 'GTEST02';
    verifier(v_nb = 0, 'T4 (ligne de groupe restee)');
    DBMS_OUTPUT.PUT_LINE('T4 OK - 0 reservation, 0 groupe, 0 ligne d''audit creee');

    -- T5 : 1 annulation et 2 suppressions sur GTEST01, puis lecture du journal
    UPDATE reservation SET statut = 'ANNULEE'
    WHERE id_reservation = (SELECT MIN(id_reservation) FROM reservation WHERE id_groupe = 'GTEST01');

    DELETE FROM reservation
    WHERE id_groupe = 'GTEST01' AND statut = 'CONFIRMEE';

    DBMS_OUTPUT.PUT_LINE('T5 journal des operations du test :');
    FOR j IN (SELECT * FROM journal_audit_reservation
              WHERE id_audit > v_audit_debut ORDER BY id_audit)
    LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(j.operation, 7) || j.utilisateur
            || ' resa=' || j.id_reservation || ' adherent=' || j.id_adherent
            || ' cours=' || j.id_cours
            || ' statut ' || NVL(j.ancien_statut, '-') || ' -> ' || NVL(j.nouveau_statut, '-')
            || ', montant ' || NVL(TO_CHAR(j.ancien_montant), '-') || ' -> ' || NVL(TO_CHAR(j.nouveau_montant), '-')
            || ', places ' || NVL(TO_CHAR(j.anciennes_places), '-') || ' -> ' || NVL(TO_CHAR(j.nouvelles_places), '-'));
    END LOOP;

    SELECT COUNT(CASE WHEN operation = 'INSERT' THEN 1 END),
           COUNT(CASE WHEN operation = 'UPDATE' THEN 1 END),
           COUNT(CASE WHEN operation = 'DELETE' THEN 1 END)
    INTO v_nb_ins, v_nb_upd, v_nb_del
    FROM journal_audit_reservation
    WHERE id_audit > v_audit_debut;
    verifier(v_nb_ins = 3 AND v_nb_upd = 1 AND v_nb_del = 2, 'T5');
    DBMS_OUTPUT.PUT_LINE('T5 OK - ' || v_nb_ins || ' INSERT, ' || v_nb_upd || ' UPDATE, '
                         || v_nb_del || ' DELETE');
END;
/

ROLLBACK;

SELECT COUNT(*) AS reservations_apres_nettoyage FROM reservation;
SELECT COUNT(*) AS groupes_gtest FROM groupe_reservation WHERE id_groupe LIKE 'GTEST%';

DECLARE
    v_nb NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_nb FROM reservation;
    IF v_nb <> 364516 THEN
        RAISE_APPLICATION_ERROR(-20099, 'Nettoyage : ' || v_nb || ' reservations au lieu de 364516');
    END IF;
END;
/
