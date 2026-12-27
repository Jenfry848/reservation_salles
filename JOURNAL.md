# Journal

## 26/12/2026

### Scripts lancés sur `oracle-bdd` (FREEPDB1, compte `club`)

`01_create_tables`, `02_create_rejets`, `02_load_data`, `03_controls_C1_C9` : aucune erreur, C1 à C9 conformes. `00_admin_system` n'y a pas été lancé.

### Erreur : `01_create_tables.sql` à la relance

```
CREATE TABLE SALLE (
             *
ERROR at line 1:
ORA-00955: name is already used by an existing object
```

- Cause : le script créait les tables sans supprimer les précédentes.
- Correction : `DROP TABLE IF EXISTS ... PURGE` en tête de script, dans l'ordre inverse des clés étrangères, `EVALUER` compris.

### Limite : `02_load_data.sql` et `EVALUER`

Le script ne vide pas `EVALUER`. Relancé seul alors qu'une évaluation existe (essai avec une ligne, sur le conteneur temporaire) :

```
DELETE FROM COURS
*
ERROR at line 1:
ORA-02292: integrity constraint (CLUB.FK_EVAL_COURS) violated - child record
found
```

- Effet : les suppressions précédentes sont validées à la sortie du script (`WHENEVER SQLERROR EXIT`). Après l'échec : `RESERVATION`, `REJET_RESERVATION` et `GROUPE_RESERVATION` à 0 ligne, `COURS` à 28571.
- Non corrigé. Contournement : relancer `01`, `02_create_rejets` puis `02_load_data` (les évaluations sont perdues).

### `00_admin_system.sql` : chemin de `DIR_PROJET`

Le chemin était fixé à `/scripts/projet/data`. Il est maintenant paramétrable : l'argument facultatif est le dossier du dépôt dans le conteneur, `/scripts/projet-club-g8` par défaut.

```
sqlplus system/oracle@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/00_admin_system.sql [dossier]
```

Si le dépôt est copié dans `scripts/projet`, passer `/scripts/projet`.

### Test sur kit neuf

Conteneur temporaire `oracle-test-neuf` (image `gvenzl/oracle-free:23-slim`, volume neuf, `oracle-init` du kit, `scripts` en lecture seule), supprimé ensuite avec son volume.

- Lancés dans l'ordre : `00_admin_system` (SYSTEM), `01_create_tables`, `02_create_rejets`, `02_load_data`, `03_controls_C1_C9` (club). Aucune erreur.
- `DIR_PROJET` : `/scripts/projet-club-g8/data` ; avec l'argument `/scripts/projet`, `/scripts/projet/data`.
- Lignes : SALLE 4, CATEGORIE_COURS 5, PERSONNE 20416, ADHERENT 20467, COURS 28571, GROUPE_RESERVATION 2834, RESERVATION 364516, REJET_RESERVATION 553.

| Contrôle | Valeur |
|---|---|
| C1 | 20416 |
| C2 | 553 = 378 + 59 + 116 |
| C3 | 336092 |
| C4 | 2026-01-11 : 15885 |
| C5 | Villeurbanne 452631, Vénissieux 639813, Lyon 923962 |
| C6 | 12258 |
| C7 | 38 |
| C8 | 1958 |
| C9 | boxe 67734, cross-training 66600, natation 67253, pilates 66532, yoga 67973 |



## 27/12/2026 · L4 (fiabilité)

Reprise du brouillon L4  (06, 07, 08), adapté et testé sur le schéma de dev.

### Impasse : compte `club` du kit déjà occupé

Le compte `club` de `oracle-bdd` contenait les tables des ateliers (ADHERENT, RESERVATION, VOYAGE, COMMANDE…). `01_create_tables` aurait supprimé ADHERENT et RESERVATION, ou échoué sur les clés étrangères de COMMANDE. Création d'un conteneur neuf `oracle-g8` (même image `gvenzl/oracle-free:23-slim`, même `oracle-init` du kit, `scripts` en lecture seule), donc dans les conditions d'un kit neuf.

Remarque : sans `docker compose`, le conteneur n'affiche jamais `(healthy)` (pas de test de santé) ; on attend `DATABASE IS READY TO USE!` dans `docker logs`.

### Scripts lancés sur `oracle-g8` (compte `club`)

- 00 à 03 : aucune erreur, C1 à C9 conformes (C1 20416, C2 553, C7 38…).
- 06 : 7 objets VALID (package et son corps, procédure, séquence, 2 triggers, type).
- 07 : T1 à T5 OK ; 364516 réservations après ROLLBACK.

### Concurrence sans verrou (`08_concurrence_anomalie`, cours 900001, capacité 1)

- A : début 12:57:08.9, « Controle OK : 0 place(s) prise(s) sur 1 », COMMIT, fin 12:57:24.0.
- B : début 12:57:21.2, avant le COMMIT de A, « Controle OK : 0 place(s) prise(s) sur 1 », COMMIT, fin 12:57:36.2.
- Résultat : capacité 1, **2 places confirmées**.

### Concurrence avec `pkg_reservation` (`08_concurrence_correction`)

- A : verrou et réservation à 13:00:07.2, COMMIT à 13:00:22.2.
- B : début 13:00:12.8, bloqué sur le verrou du cours jusqu'à 13:00:22.2, puis `ORA-20011: Cours complet : 900001`.
- Résultat : capacité 1, **1 place confirmée**.

### Erreurs rencontrées



## 27/12/2026 · Chaîne complète sur un kit neuf (L5, L6, L7)

### Erreur : `04_business_queries.sql` sur le schéma de dev

```
SELECT a.id_adherent, a.nom, a.prenom
                             *
ERROR at line 1:
ORA-00904: "A"."PRENOM": invalid identifier
```

- Cause : 04 et 05 de dev lisaient encore nom et prénom dans ADHERENT, alors qu'ils sont dans PERSONNE depuis le schéma fusionné.
- Correction : reprise des versions 04 et 05 de Guillaume, déjà adaptées à PERSONNE.

### Lenteur : Q8 (division) sans index sur les clés étrangères

- `run_all.sh` sur kit neuf : 04 tourne encore après plus de 9 minutes, sur la double NOT EXISTS de Q8 (aucun message d'erreur, arrêt à la main).
- Cause : Oracle ne crée pas d'index sur les clés étrangères ; Q8 relit RESERVATION pour chaque groupe.
- Correction : dix `CREATE INDEX` à la fin de `01_create_tables.sql` (id_groupe, id_cours, id_adherent, id_salle, id_categorie, id_personne, id_parrain, id_salle_mere, EVALUER.id_cours).

### `.gitignore`

`logs/` et `/data_rejets/*.csv` étaient collés sur une seule ligne (`logs//data_rejets/*.csv`) : `logs/` n'était pas ignoré. Remis sur deux lignes.

### Test sur kit neuf

Conteneur temporaire (image `gvenzl/oracle-free:23-slim`, `oracle-init` du kit), puis `./run_all.sh` : 00 à 10b sans erreur en 3 min 03 s. Seules erreurs, attendues dans 10b : `ORA-02051` au COMMIT après la session tuée, `ORA-28000` sur le site verrouillé.

- L5 : C6 2702 → 1929 blocs, 0,59 → 0,15 s ; Q7 2518 → 1745 ; Q8 (10 groupes) 43497 → 451 → 214 ; Q8 tous groupes 58373 → 351 ; CA de janvier 1745 → 14 blocs avec la vue matérialisée.
- L5 sécurité : u_accueil, u_analyste, u_site_lyon voient et sont refusés comme prévu (ORA-00904, ORA-00942, ORA-41900) ; u_site_lyon voit 13211 cours et 167179 réservations.
- L6 : 28571 cours, 364516 réservations par les vues, 0 différence ; COMMIT réparti validé, 0 transaction en doute.
- L6 MongoDB (`run_mongo.sh tout`) : clé `{id_cours: "hashed"}` 33,6 / 32,5 / 33,9 % ; pic du 11/01 34,1 / 30,7 / 35,2 % ; panne de shard2 jouée, 364516 documents après reprise.
- L7 (`run_nosql.sh tout`, `CONTENEUR=oracle-g8`) : Elasticsearch 28571 documents, « natasion » trouvé ; Neo4j chargé en 8 s, top 10 identique à SQL.



