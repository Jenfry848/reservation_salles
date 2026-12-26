SET SQLBLANKLINES ON
SET FEEDBACK ON
WHENEVER SQLERROR EXIT SQL.SQLCODE
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

DROP TABLE IF EXISTS ext_salles PURGE;
DROP TABLE IF EXISTS ext_adherents PURGE;
DROP TABLE IF EXISTS ext_cours PURGE;
DROP TABLE IF EXISTS ext_reservations PURGE;

CREATE TABLE ext_salles (
    id_salle VARCHAR2(20), nom VARCHAR2(100), ville VARCHAR2(60), role VARCHAR2(20)
) ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_projet
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
        SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' MISSING FIELD VALUES ARE NULL)
    LOCATION ('salles.csv')
) REJECT LIMIT UNLIMITED;

CREATE TABLE ext_adherents (
    id_adherent VARCHAR2(20), nom VARCHAR2(80), prenom VARCHAR2(80), email VARCHAR2(150),
    telephone VARCHAR2(20), ville VARCHAR2(60), id_salle VARCHAR2(20), date_inscription VARCHAR2(20)
) ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_projet
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
        SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' MISSING FIELD VALUES ARE NULL)
    LOCATION ('adherents.csv')
) REJECT LIMIT UNLIMITED;

CREATE TABLE ext_cours (
    id_cours VARCHAR2(20), libelle VARCHAR2(120), categorie VARCHAR2(40), id_salle VARCHAR2(20),
    debut VARCHAR2(30), duree_minutes VARCHAR2(20), capacite VARCHAR2(20), prix_unitaire VARCHAR2(30)
) ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_projet
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
        SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' MISSING FIELD VALUES ARE NULL)
    LOCATION ('cours.csv')
) REJECT LIMIT UNLIMITED;

CREATE TABLE ext_reservations (
    id_reservation VARCHAR2(20), id_adherent VARCHAR2(20), id_cours VARCHAR2(20),
    date_reservation VARCHAR2(30), nb_places VARCHAR2(20), montant VARCHAR2(30),
    statut VARCHAR2(30), id_groupe VARCHAR2(30)
) ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_projet
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8
        SKIP 1 NOBADFILE NOLOGFILE NODISCARDFILE
        FIELDS TERMINATED BY ',' MISSING FIELD VALUES ARE NULL)
    LOCATION ('reservations.csv')
) REJECT LIMIT UNLIMITED;

-- Vidage dans l'ordre inverse des clés étrangères. EVALUER n'est pas vidée.
DELETE FROM REJET_RESERVATION;
DELETE FROM RESERVATION;
DELETE FROM GROUPE_RESERVATION;
DELETE FROM COURS;
DELETE FROM CATEGORIE_COURS;
DELETE FROM ADHERENT;
DELETE FROM PERSONNE;
DELETE FROM SALLE;

-- Le siège (id 1) n'a pas de mère, les sites ont le siège pour mère.
INSERT INTO SALLE (id_salle, nom, ville, role, id_salle_mere)
SELECT TO_NUMBER(TRIM(id_salle)), nom, ville, UPPER(TRANSLATE(TRIM(role), 'è', 'e')),
       CASE WHEN UPPER(TRANSLATE(TRIM(role), 'è', 'e')) = 'SIEGE' THEN NULL ELSE 1 END
FROM ext_salles;

-- Numérotation alphabétique, pour obtenir les mêmes identifiants à chaque chargement.
INSERT INTO CATEGORIE_COURS (id_categorie, libelle)
SELECT ROW_NUMBER() OVER (ORDER BY categorie), categorie
FROM (SELECT DISTINCT TRIM(categorie) AS categorie
      FROM ext_cours
      WHERE TRIM(categorie) IS NOT NULL);

-- email_norm : email en minuscules sans espaces. Même valeur = même personne, sans email une par fiche.
INSERT INTO PERSONNE (id_personne, nom, prenom, telephone, email_norm)
SELECT id_adherent, nom, prenom, telephone, email_norm
FROM (
    SELECT id_adherent, nom, prenom, telephone, email_norm,
           MIN(id_adherent) OVER (PARTITION BY email_norm) AS id_min
    FROM (
        SELECT TO_NUMBER(TRIM(id_adherent)) AS id_adherent, nom, prenom, telephone,
               NULLIF(LOWER(REGEXP_REPLACE(email, '[[:space:]]', '')), '') AS email_norm
        FROM ext_adherents
    )
)
WHERE email_norm IS NULL OR id_adherent = id_min;

INSERT INTO ADHERENT (id_adherent, id_personne, email, date_inscription, id_salle)
SELECT TO_NUMBER(TRIM(e.id_adherent)),
       NVL(p.id_personne, TO_NUMBER(TRIM(e.id_adherent))),
       NULLIF(TRIM(e.email), ''),
       TO_DATE(TRIM(e.date_inscription), 'YYYY-MM-DD'),
       TO_NUMBER(TRIM(e.id_salle))
FROM ext_adherents e
LEFT JOIN PERSONNE p
       ON p.email_norm = NULLIF(LOWER(REGEXP_REPLACE(e.email, '[[:space:]]', '')), '');

INSERT INTO COURS (id_cours, libelle, debut, duree_minutes, capacite, prix_unitaire, id_categorie, id_salle)
SELECT TO_NUMBER(TRIM(e.id_cours)), e.libelle,
       TO_TIMESTAMP(TRIM(e.debut), 'YYYY-MM-DD HH24:MI:SS'),
       TO_NUMBER(TRIM(e.duree_minutes)), TO_NUMBER(TRIM(e.capacite)),
       TO_NUMBER(TRIM(e.prix_unitaire)), cat.id_categorie, TO_NUMBER(TRIM(e.id_salle))
FROM ext_cours e
JOIN CATEGORIE_COURS cat ON cat.libelle = TRIM(e.categorie);

-- Les motifs de rejet se cumulent. Montant et date ne sont contrôlés que si le cours existe.
DROP TABLE IF EXISTS tmp_reservation_classee PURGE;
CREATE TABLE tmp_reservation_classee AS
SELECT TO_NUMBER(TRIM(r.id_reservation)) AS id_reservation,
       TO_NUMBER(TRIM(r.id_adherent)) AS id_adherent,
       TO_NUMBER(TRIM(r.id_cours)) AS id_cours,
       TO_TIMESTAMP(TRIM(r.date_reservation), 'YYYY-MM-DD HH24:MI:SS') AS date_reservation,
       TO_NUMBER(TRIM(r.nb_places)) AS nb_places,
       TO_NUMBER(TRIM(r.montant)) AS montant,
       TRIM(r.statut) AS statut,
       NULLIF(TRIM(r.id_groupe), '') AS id_groupe,
       LTRIM(
           CASE WHEN c.id_cours IS NULL THEN ';COURS_INEXISTANT' END
        || CASE WHEN c.id_cours IS NOT NULL AND TO_NUMBER(TRIM(r.montant)) < 0
                THEN ';MONTANT_NEGATIF' END
        || CASE WHEN c.id_cours IS NOT NULL
                 AND TO_TIMESTAMP(TRIM(r.date_reservation), 'YYYY-MM-DD HH24:MI:SS') > c.debut
                THEN ';DATE_APRES_DEBUT' END
        || CASE WHEN a.id_adherent IS NULL THEN ';ADHERENT_INEXISTANT' END,
       ';') AS motif_rejet
FROM ext_reservations r
LEFT JOIN COURS c ON c.id_cours = TO_NUMBER(TRIM(r.id_cours))
LEFT JOIN ADHERENT a ON a.id_adherent = TO_NUMBER(TRIM(r.id_adherent));

INSERT INTO GROUPE_RESERVATION (id_groupe)
SELECT DISTINCT id_groupe
FROM tmp_reservation_classee
WHERE motif_rejet IS NULL AND id_groupe IS NOT NULL;

INSERT INTO RESERVATION (id_reservation, date_reservation, nb_places, montant, statut,
                         id_groupe, id_cours, id_adherent)
SELECT id_reservation, date_reservation, nb_places, montant, statut,
       id_groupe, id_cours, id_adherent
FROM tmp_reservation_classee
WHERE motif_rejet IS NULL;

INSERT INTO REJET_RESERVATION (id_reservation, id_adherent, id_cours, date_reservation,
                               nb_places, montant, statut, id_groupe, motif_rejet)
SELECT id_reservation, id_adherent, id_cours, date_reservation,
       nb_places, montant, statut, id_groupe, motif_rejet
FROM tmp_reservation_classee
WHERE motif_rejet IS NOT NULL;

COMMIT;
DROP TABLE tmp_reservation_classee PURGE;

EXEC DBMS_STATS.GATHER_SCHEMA_STATS(USER);

SELECT 'SALLE' AS table_name, COUNT(*) AS nb_lignes FROM SALLE
UNION ALL SELECT 'CATEGORIE_COURS', COUNT(*) FROM CATEGORIE_COURS
UNION ALL SELECT 'PERSONNE', COUNT(*) FROM PERSONNE
UNION ALL SELECT 'ADHERENT', COUNT(*) FROM ADHERENT
UNION ALL SELECT 'COURS', COUNT(*) FROM COURS
UNION ALL SELECT 'GROUPE_RESERVATION', COUNT(*) FROM GROUPE_RESERVATION
UNION ALL SELECT 'RESERVATION', COUNT(*) FROM RESERVATION
UNION ALL SELECT 'REJET_RESERVATION', COUNT(*) FROM REJET_RESERVATION;
