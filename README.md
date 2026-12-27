# Projet Club sportif (groupe 08)

Ce dossier automatise la préparation, le chargement Oracle, les contrôles C1–C9 et les requêtes métier de L2.

## Exécution sur le kit du cours (SQL)

Sur le kit du cours (compte `club`), suivre cette section. La procédure Python et le compte `CLUB_SPORT` décrits plus bas ne s'y appliquent pas.

Ordre d'exécution, scripts dans `scripts/sql/` :

1. `00_admin_system.sql` (en SYSTEM) : droits de `CLUB` et répertoire `DIR_PROJET`.
2. `01_create_tables.sql` (en CLUB) : supprime puis recrée les tables.
3. `02_create_rejets.sql` (en CLUB) : table des rejets.
4. `02_load_data.sql` (en CLUB) : charge les 4 CSV par tables externes et alimente `PERSONNE`, les rejets et les tables du modèle.
5. `03_controls_C1_C9.sql` (en CLUB) : contrôles C1 à C9.

```
docker exec oracle-bdd sqlplus -S system/oracle@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/00_admin_system.sql
docker exec oracle-bdd sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/01_create_tables.sql
docker exec oracle-bdd sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/02_create_rejets.sql
docker exec oracle-bdd sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/02_load_data.sql
docker exec oracle-bdd sqlplus -S club/club@localhost:1521/FREEPDB1 @/scripts/projet-club-g8/scripts/sql/03_controls_C1_C9.sql
```

`00_admin_system.sql` accepte en argument le dossier du dépôt dans le conteneur (défaut : `/scripts/projet-club-g8`). Si le dépôt est dans un autre dossier du kit, par exemple `/scripts/projet`, le passer en argument et adapter aussi les chemins des autres commandes :

```
docker exec oracle-bdd sqlplus -S system/oracle@localhost:1521/FREEPDB1 @/scripts/projet/scripts/sql/00_admin_system.sql /scripts/projet
```

Pour recharger, repartir de `01_create_tables.sql` : relancé seul, `02_load_data.sql` échoue si `EVALUER` contient des lignes, après avoir déjà vidé les réservations.

## Schéma

- `ADHERENT` référence `PERSONNE` (nom, prénom, téléphone, `email_norm` unique) par `id_personne`.
- `SALLE.id_salle_mere` référence `SALLE` : le siège n'a pas de salle mère, chaque site est rattaché au siège.

## Prérequis
- Les six tables du modèle doivent déjà exister dans le schéma `CLUB_SPORT`.
- Oracle Free doit être démarré et accessible sur `localhost:1521/FREEPDB1`.
- Python 3.10+ sur le poste.
- Installer le pilote : `python -m pip install -r python/requirements.txt`.


## Étapes

### 1. Vérifier la structure
Dans SQL Developer, connecté en `CLUB_SPORT`, exécuter `sql/01_verify_schema.sql`.

### 2. Charger les CSV
Depuis la racine du projet, installer la dépendance :

```powershell
python -m pip install -r .\scripts_L2\python\requirements.txt
```

Définir les paramètres de connexion :

```powershell
$env:ORACLE_USER = "club_sport"
$env:ORACLE_PASSWORD = "VOTRE_MOT_DE_PASSE"
$env:ORACLE_DSN = "localhost:1521/FREEPDB1"
```

Lancer le chargement :

```powershell
python .\scripts_L2\python\02_load_csv.py --data-dir .\data
```

Le programme contrôle les CSV, construit les catégories et groupes, écarte les opérations invalides et conserve les rejets dans `scripts_L2/data_rejets/`. Il charge les tables dans l'ordre des dépendances. Il refuse de charger si les tables cibles ne sont pas vides, afin d'éviter les doublons.

Pour vider puis recharger les six tables, utiliser explicitement `--reset`. **Cette option supprime les données présentes dans ces six tables avant le chargement.**

```powershell
python .\scripts_L2\python\02_load_csv.py --data-dir .\data --reset
```

### 3. Calculer les contrôles
Exécuter `sql/03_controls_C1_C9.sql` dans SQL Developer. Les définitions sont commentées dans le fichier.

### 4. Exécuter les requêtes métier
Exécuter `sql/04_business_queries.sql` dans SQL Developer.

## Règles de traitement utilisées
- Le site d'une réservation est celui du cours (`COURS.id_salle`), jamais le site de rattachement de l'adhérent.
- Une opération est invalide si son cours n'existe pas, si son montant est négatif ou si sa date d'opération est postérieure au début du cours.
- Une réservation annulée n'est pas une anomalie de qualité : elle est conservée, mais exclue des indicateurs explicitement définis sur les opérations confirmées.
- Les 378 références de cours absentes, 59 montants négatifs et 116 dates postérieures au début du cours sont exportés en rejet, soit 553 opérations invalides selon les contrôles réalisés sur ce jeu de données.
- Les catégories sont créées à partir des libellés distincts de `cours.csv`, avec des identifiants déterministes (ordre alphabétique).
- `GROUPE_RESERVATION` contient les identifiants de groupe distincts non vides présents dans les réservations valides. Les opérations sans groupe conservent `id_groupe = NULL`.
- Pour l'identité d'une personne : email en minuscules après suppression des espaces ; sans email, chaque adhérent est compté séparément.

6. `06_triggers_package.sql` (en CLUB) : journal d'audit, triggers, package `pkg_reservation`.
7. `07_tests_fiabilite.sql` (en CLUB) : tests T1 à T5, sans rien laisser dans la base.
8. `08_concurrence_*.sql` (en CLUB, à la main dans deux terminaux) : mode d'emploi dans `docs/fiabilite.md`.


9. `09a_comptes_system.sql` (en SYSTEM) puis `09_performance_securite.sql` (en CLUB) : L5.
10. `10a_sites_system.sql` (en SYSTEM), `10_distribution.sql` (en CLUB), `10b_panne_site.sql` (en SYSTEM) : L6 Oracle.

Tout enchaîner (00 à 10b, sauf les 08 manuels) : `./run_all.sh` (variable `CONTENEUR` si le conteneur ne s'appelle pas `oracle-bdd`).

Hors `run_all.sh`, à lancer à la main depuis la racine du dépôt :

- MongoDB (L6) : `scripts/mongo/run_mongo.sh tout` (kit `2-mongodb-cluster`).
- Elasticsearch et Neo4j (L7) : `scripts/nosql/run_nosql.sh tout` (kit `3-nosql`).


## Résultats de référence déjà obtenus sur ce jeu
C1 20 416 ; C2 553 ; C3 336 092 ; C4 11/01/2026 avec 15 885 opérations ; C5 total 2 016 406 € (Villeurbanne 452 631 €, Vénissieux 639 813 €, Lyon 923 962 €) ; C6 12 258 ; C7 38 ; C8 1 958 ; C9 boxe 67 734, cross-training 66 600, natation 67 253, pilates 66 532, yoga 67 973.

Ces chiffres sont des résultats précédemment calculés sur les CSV fournis ; ils servent de contrôle de cohérence après chargement.

