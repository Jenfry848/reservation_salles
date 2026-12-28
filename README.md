# Club sportif multi-salles · groupe 08

Projet Data Storage Systems (SQL & NoSQL) : plateforme de données d'un club sportif (siège à Paris, sites de Villeurbanne, Vénissieux et Lyon). Les CSV du groupe sont dans `data/`.

## Installation sur le kit du cours

Cloner le dépôt dans le dossier `scripts` du kit, sous le nom `projet-club-g8`, pour qu'il soit visible dans le conteneur sous `/scripts/projet-club-g8` :

```
cd <kit>/1-oracle-mysql/scripts
git clone https://github.com/Jenfry848/reservation_salles.git projet-club-g8
```

Le compte `club` du kit doit être vide : `01_create_tables.sql` supprime puis recrée les tables du projet.

`docker-compose.yml`, `oracle-init/` et `.env.example` décrivent une installation locale de l'équipe ; ils ne servent pas sur le kit du cours.

## Tout lancer

Depuis la racine du dépôt, conteneur `oracle-bdd` démarré :

```
./run_all.sh
```

Le script lance 00 à 10b dans l'ordre, garde chaque sortie dans `logs/` et s'arrête à la première erreur. Variable `CONTENEUR` si le conteneur ne s'appelle pas `oracle-bdd`. Durée mesurée sur un kit neuf : environ 3 minutes. Les seules erreurs affichées sont attendues : `ORA-02051` et `ORA-28000` dans la démonstration de panne de `10b`.

## Ordre d'exécution (`scripts/sql/`)

| Script | Compte | Livrable | Rôle |
|---|---|---|---|
| `00_admin_system.sql` | system | — | droits de `club`, répertoire `DIR_PROJET` (argument facultatif : dossier du dépôt, `/scripts/projet-club-g8` par défaut) |
| `01_create_tables.sql` | club | L1 | tables, contraintes nommées, index sur les clés étrangères |
| `02_create_rejets.sql` | club | L2 | table des rejets |
| `02_load_data.sql` | club | L2 | chargement des 4 CSV par tables externes, rejets tracés |
| `03_controls_C1_C9.sql` | club | L2 | valeurs de contrôle C1 à C9 |
| `04_business_queries.sql` | club | L2 | 10 requêtes métier |
| `05_normalisation.sql` | club | L3 | table à plat, dépendances fonctionnelles, décomposition |
| `06_triggers_package.sql` | club | L4 | journal d'audit, triggers, package `pkg_reservation` |
| `07_tests_fiabilite.sql` | club | L4 | tests T1 à T5, annulés par ROLLBACK |
| `08_concurrence_*.sql` | club | L4 | anomalie à deux sessions et correction, **à la main** (mode d'emploi en tête des fichiers et dans `docs/fiabilite.md`) |
| `09a_comptes_system.sql` | system | L5 | comptes et rôles de test |
| `09_performance_securite.sql` | club | L5 | plans avant/après, vue matérialisée, vues de restriction, VPD |
| `10a_sites_system.sql` | system | L6 | comptes des trois sites |
| `10_distribution.sql` | club | L6 | fragments par site, liens, vues globales, COMMIT réparti |
| `10b_panne_site.sql` | system | L6 | trois pannes jouées et reprise |

Pour recharger, repartir de `01_create_tables.sql`.

## Hors `run_all.sh`, à lancer à la main

Depuis la racine du dépôt, après `run_all.sh` :

- MongoDB shardé (L6), kit `2-mongodb-cluster` : `scripts/mongo/run_mongo.sh tout`
- Elasticsearch et Neo4j (L7), kit `3-nosql` : `scripts/nosql/run_nosql.sh tout`

## Schéma

- `PERSONNE` regroupe les fiches d'une même personne (adresse électronique en minuscules et sans espaces, unique) ; `ADHERENT` la référence par `id_personne`.
- `SALLE.id_salle_mere` référence `SALLE` : le siège n'a pas de salle mère, chaque site est rattaché au siège.
- `EVALUER` (association porteuse) et `ADHERENT.id_parrain` (association réflexive).
- MCD : `MCD-MLD/MCD_CLUB.looping.loo`.

## Règles de traitement

- Le site d'une réservation est celui du cours, jamais celui de rattachement de l'adhérent.
- Une opération est invalide si son cours n'existe pas, si son montant est négatif ou si sa date est postérieure au début du cours : 378 + 59 + 116 = 553 opérations, tracées dans `REJET_RESERVATION`.
- Une réservation annulée est conservée, mais exclue des indicateurs définis sur les opérations confirmées.
- Détail des défauts et de leur traitement : `docs/defauts_donnees.md`.

## Valeurs de contrôle obtenues

C1 20 416 ; C2 553 ; C3 336 092 ; C4 11/01/2026 avec 15 885 opérations ; C5 Villeurbanne 452 631, Vénissieux 639 813, Lyon 923 962 ; C6 12 258 ; C7 38 ; C8 1 958 ; C9 boxe 67 734, cross-training 66 600, natation 67 253, pilates 66 532, yoga 67 973.

## Documentation

| Fichier | Contenu |
|---|---|
| `JOURNAL.md` | journal de bord daté : décisions, erreurs exactes, résolutions |
| `docs/defauts_donnees.md` | défauts des CSV et décisions |
| `docs/normalisation.md` | L3 |
| `docs/fiabilite.md` | L4 |
| `docs/performance_securite.md` | L5 |
| `docs/distribution.md` | L6 |
| `docs/nosql.md` | L7 |
| `docs/chiffres_rapport.md` | toutes les mesures citées dans le rapport, avec leur source |
