# L6 - Distribution

Deux mises en œuvre sur les mêmes données : Oracle réparti en schémas de site, et MongoDB shardé sur le cluster du kit. Toutes les valeurs et erreurs ci-dessous viennent d'exécutions réelles (journaux dans `logs/`).

| Script | Compte | Rôle | Lancement |
|---|---|---|---|
| `scripts/sql/10a_sites_system.sql` | system | (re)crée `site_vil`, `site_ven`, `site_lyo` | `run_all.sh` |
| `scripts/sql/10_distribution.sql` (+ `10_fragment_site.sql`) | club, puis sites | liens, fragments, vues globales, contrôles, COMMIT réparti | `run_all.sh` |
| `scripts/sql/10b_panne_site.sql` | system, club, sites | trois pannes jouées et reprise | `run_all.sh` |
| `scripts/mongo/run_mongo.sh` | - | MongoDB : chargement, clés, explain, panne | à la main |

## 1. Oracle : schémas, liens, vues

```
                 SIEGE (club)  salle, categorie_cours, adherent, personne (+ base de reference cours/reservation)
                   |  v_cours_global, v_reservation_global  (UNION ALL)
        lk_vil     |      lk_ven             lk_lyo
     +-------------+----------------+-------------------+
  site_vil (salle 2)          site_ven (salle 3)       site_lyo (salle 4)
  cours, reservation          cours, reservation       cours, reservation
```

- Fragmentation horizontale primaire de `cours` par `id_salle` (contrainte `ck_cours_fragment` : un site refuse le cours d'une autre salle), dérivée pour `reservation` (elle suit son cours, clé étrangère locale).
- Données de référence (salle, catégorie, adhérent, personne) au siège seulement.
- Les trois sites sont des **schémas d'une même instance** (`FREEPDB1`), reliés par des liens en boucle locale, comme au lab du cours. Ce montage ne permet pas de jouer une vraie coupure réseau.

| Site | Cours | Réservations |
|---|---|---|
| Villeurbanne | 6318 | 81657 |
| Vénissieux | 9042 | 115680 |
| Lyon | 13211 | 167179 |
| **Vues globales** | **28571** | **364516** |

Par les vues : C3 = 336092 ; C5 = Lyon 923962, Villeurbanne 452631, Vénissieux 639813. La comparaison ligne à ligne (`MINUS` dans les deux sens) donne 0 différence avec la base du siège.

Limites de ce montage :
- les sites reçoivent une **copie** des tables du siège ; les scripts 01 à 09 continuent d'utiliser celles du siège, et une écriture sur un site n'y est pas reportée ;
- pas de clé étrangère à travers un lien : `id_adherent`, `id_categorie`, `id_groupe` ne sont pas contrôlés sur les sites ;
- les triggers et le package de L4 ne sont pas installés sur les sites : la sur-réservation n'y est pas refusée ;
- les mots de passe des liens sont des mots de passe de test écrits dans les scripts.

### Coût d'une lecture globale

Chiffre d'affaires confirmé de Lyon (923962), quatre exécutions de chaque :

| Requête | Temps |
|---|---|
| tables du siège | 0,02 à 0,06 s |
| `v_reservation_global` ⋈ `v_cours_global` | 52,7 à 53,0 s |
| jointure envoyée à `site_lyo` (`reservation@lk_lyo` ⋈ `cours@lk_lyo`), trois exécutions | moins de 0,05 s |

Le plan de la requête par les vues montre une boucle imbriquée : les réservations des trois sites sont rapatriées, puis `cours` est interrogée sur les liens avec `ID_COURS=:1`, ligne par ligne. La transparence de la vue coûte donc très cher sur une jointure entre deux vues ; une requête qui concerne un site doit viser ce site.

### Réservation de groupe sur deux sites (COMMIT réparti)

Une réservation à Villeurbanne et une à Lyon, même `id_groupe`, un seul `COMMIT` :

```
Avant COMMIT : transaction locale 1.20.496, transactions globales vues : 3
Apres COMMIT : 2 reservations du groupe visibles (attendu 2)
Transactions en doute (dba_2pc_pending) : 0
```

Les lignes de test sont ensuite supprimées (retour à 364516).

## 2. Oracle : pannes jouées (`10b_panne_site.sql`)

### Panne 1 : la session du site est tuée en pleine transaction

Écritures faites à Villeurbanne et Vénissieux, non validées, puis `ALTER SYSTEM KILL SESSION` sur `SITE_VEN`. Le `COMMIT` est refusé, avec l'un de ces deux messages selon les exécutions :

```
ORA-02050: transaction 4.15.503 rolled back, some remote DBs may be in-doubt
ORA-03150: end-of-file on communication channel for database link
ORA-02063: preceding line from LK_VEN
```
```
ORA-02051: another session or branch in same transaction failed or finalized
```

Après : aucune ligne du groupe sur aucun site (Villeurbanne comprise), `dba_2pc_pending` vide. Tout ou rien respecté. L'état « en doute » annoncé par ORA-02050 n'a pas été observé.

### Panne 2 : le site est indisponible quand la transaction l'atteint

`ALTER USER site_ven ACCOUNT LOCK`, écriture à Villeurbanne (acceptée), puis à Vénissieux :

```
ORA-28000: The account is locked; login denied. | ORA-02063: preceding line from LK_VEN
```

Seul l'ordre en échec est annulé : la ligne de Villeurbanne reste en attente dans la transaction (1 ligne). Après `ROLLBACK` : 0. Sans ce `ROLLBACK`, un `COMMIT` aurait validé un groupe incomplet : c'est au code appelant d'annuler.

### Panne 3 : lectures pendant que Vénissieux est verrouillé

| Lecture | Résultat |
|---|---|
| `v_reservation_global` | ORA-28000 (+ ORA-02063 LK_VEN) |
| `v_cours_global` | ORA-28000 |
| `v_cours_global WHERE id_salle = 4` (Lyon seul) | ORA-28000 : la vue ouvre tous les liens |
| `reservation@lk_vil` | 81657 |
| `reservation@lk_lyo` | 167179 |
| connecté sur `site_vil`, puis `site_lyo` : `SELECT COUNT(*) FROM reservation` | 81657, puis 167179 |
| base de référence du siège | 364516 |

Reprise : `ACCOUNT UNLOCK`, les trois comptes `OPEN`, vues revenues à 28571 cours et 364516 réservations.

`ACCOUNT LOCK` n'empêche que les nouvelles connexions : la panne est jouée depuis une session neuve du siège, sans lien déjà ouvert.

## 3. MongoDB : la clé de sharding

Configuration trouvée : un `mongos`, un replica set de configuration et trois shards, **chacun à un seul nœud** (le profil `replication` du kit, qui ajoute deux secondaires au shard 1, n'est pas activé ; son initialisation n'est pas faite par `init-cluster.sh`). MongoDB 8.0.34.

Chargement avec `mongoimport` du conteneur, mêmes règles de validité que sous Oracle : 365069 lignes lues, **364516 réservations** retenues, 28571 cours ; chaque document porte l'`id_salle` de son cours (167 octets en moyenne, 58 Mio au total).

| Clé possible | Valeurs distinctes | Documents par valeur, au plus |
|---|---|---|
| `id_salle` | 3 | 167179 |
| `id_cours` | 28571 | 34 |
| `id_adherent` | 20467 | 37 |

### Répartition mesurée (documents par shard1 / shard2 / shard3)

| Clé | Chunks | Total | Janvier 2026 (25728) | 11/01/2026 (15885) |
|---|---|---|---|---|
| A. `{id_salle:1}`, réglages par défaut | 1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| A. idem, plage abaissée à 1 Mo | 3, tous `jumbo`, sur shard1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| A. idem, chunks déplacés à la main | 3 `jumbo` | 22,4 / 31,7 / 45,9 % | 23,6 / 31,8 / 44,6 % | 23,6 / 31,3 / 45,1 % |
| B. `{id_cours:"hashed"}` | 3 | 33,6 / 32,5 / 33,9 % | 34,2 / 30,6 / 35,2 % | 34,1 / 30,7 / 35,2 % |
| C. `{id_adherent:"hashed"}` | 3 | 33,6 / 32,3 / 34,1 % | 33,3 / 32,6 / 34,2 % | 33,2 / 32,4 / 34,4 % |
| D. `{id_salle:1,id_cours:1}`, par défaut | 1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| D. idem, 3 coupures et placement à la main | 4 | 45,3 / 31,7 / 22,9 % | 46,7 / 31,8 / 21,5 % | 46,9 / 31,3 / 21,8 % |

### Shards interrogés par requête

| Requête | A salle | B cours haché | C adhérent haché | D salle + cours |
|---|---|---|---|---|
| par site (salle 4) | 1 | 3 | 3 | 2 |
| par cours | 3 | **1** | 3 | 3 |
| par cours + site | 1 | 1 | 3 | 1 |
| par adhérent | 3 | 3 | 1 | 3 |

### Pièges mesurés

- **Clé à 3 valeurs** : au mieux un chunk par salle. Découpe refusée : `Unable to find median in chunk because chunk is indivisible.` Lyon (45,9 %) reste entière sur un shard et un quatrième shard resterait vide.
- **Chunks `jumbo`** : avec une plage de 1 Mo, le balanceur marque les trois chunks `jumbo` et ne déplace rien ; il se déclare pourtant conforme (`balancerCompliant: true`).
- **Petit volume** : avec les réglages par défaut, les clés par plages (A et D) restent sur un seul shard. La collection pèse 58 Mio, moins qu'une plage par défaut (128 Mo) : « conforme » ne veut pas dire « réparti ». Les clés hachées, elles, partent avec un chunk par shard sur une collection vide.
- **Unicité** : `createIndex({id_reservation:1},{unique:true})` est refusé sur la collection shardée par `id_cours` (`cannot create index with 'unique' or 'prepareUnique' option over { id_reservation: 1 } with shard key pattern { id_cours: "hashed" }`).

### Clé retenue : `{id_cours:"hashed"}`

- Pic de janvier : les écritures du jour le plus chargé se répartissent en 34,1 / 30,7 / 35,2 %, contre 45 % sur un seul shard avec la salle (même placée à la main). Il s'agit de la répartition des documents du pic, pas d'un test de débit.
- Le chemin de réservation lit et écrit **un cours** (places restantes, puis insertion) : un seul shard.
- 28571 valeurs, 34 documents au plus par valeur : découpable, sans intervention manuelle.
- `id_adherent` répartit aussi bien, mais le contrôle de capacité d'un cours interrogerait les trois shards.

Ce que cela coûte :
- les requêtes **par site** interrogent les 3 shards ;
- la panne d'un shard fait échouer les requêtes de **tous les sites** (voir ci-dessous), alors qu'avec `id_salle` deux sites sur trois répondaient encore ;
- pas d'index unique sur `id_reservation` seul ;
- un groupe sur plusieurs cours peut toucher plusieurs shards et demande une transaction.

Seuil de révision : si les lectures par salle deviennent majoritaires, ou si un site doit rester servi quand un shard tombe, passer à `{id_salle:1,id_cours:1}` avec placement par zones (mesuré ici à la main : 2 shards pour la salle 4, 47 % du pic sur un shard).

### Requête ciblée et requête diffusée

| | `find({id_cours: 1})` | `find({id_adherent: 12567})` |
|---|---|---|
| Étape du routeur | `SINGLE_SHARD` | `SHARD_MERGE` |
| Shards interrogés | 1 | 3 |
| Plan sur les shards | `FETCH <- IXSCAN id_cours_hashed` | `SHARDING_FILTER <- COLLSCAN` |
| Documents rendus / examinés | 6 / 6 | 17 / 364516 |

La requête diffusée cumule deux coûts : les 3 shards, et aucun index sur `id_adherent` (un index ramènerait les documents examinés, pas le nombre de shards).

## 4. MongoDB : panne d'un shard jouée

`docker stop shard2a` (le shard primaire de la base est shard1).

| Opération | Résultat |
|---|---|
| lecture ciblée, shard sain | 10 documents, 2 ms |
| lecture ciblée, shard arrêté | `FailedToSatisfyReadPreference (133)` : `Could not find host matching read preference { mode: "primary" } for set shard2-rs`, après 15 s |
| lecture diffusée, avec ou sans `allowPartialResults` | même erreur (aucun résultat partiel obtenu) |
| requête par site, clé `id_cours` | même erreur |
| requête par site, clé `id_salle` | salles 2 et 4 : réponse ; salle 3 : erreur |
| écriture, shard sain | acceptée, 8 ms |
| écriture, shard arrêté | `Write results unavailable from failing to target a host in the shard shard2-rs` |
| transaction sur 2 shards dont l'arrêté | même erreur après 60 s ; 0 document sur le shard sain |

Après `docker start` : 364516 documents, puis une transaction sur deux shards validée (364518) et ses deux documents retirés.

## 5. CAP et PACELC

| | Oracle (liens + 2PC) | MongoDB shardé du kit |
|---|---|---|
| CAP, pendant la panne | **CP** pour le global | **CP** |
| PACELC, hors panne | **PC/EC** | **PC/EC** de réglage, sans compromis observable |

**Oracle.** Quand Vénissieux est injoignable, la vue globale refuse de répondre (même pour Lyon seul) et un groupe qui l'inclut ne peut pas être validé ; le `COMMIT` après la session tuée n'a rien laissé. La cohérence est gardée, la disponibilité des opérations globales est perdue. Les sites restants lisent localement : l'autonomie vaut pour les opérations d'un seul site. Hors panne, il n'y a qu'une copie de chaque fragment et la validation est synchrone sur les sites concernés : pas de réplique rapide mais en retard à préférer. Le prix mesuré est celui de la distance entre fragments (53 s contre moins de 0,1 s pour la jointure globale), pas celui d'une synchronisation.

**MongoDB.** Réglages par défaut relevés : `writeConcern {w: "majority"}` (implicite), `readConcern local`, read preference `primary`. Pendant la panne, le cluster refuse (erreur) plutôt que de servir une réponse partielle ou périmée, et annule la transaction entière. Mais chaque replica set n'a qu'un nœud : `majority` = 1 nœud, aucune élection possible, aucune donnée redondante. La disponibilité perdue vient de cette absence de réplique autant que d'un choix CP. Hors panne, le choix latence / cohérence (attendre des secondaires ou les lire) **n'est pas exercé** : il n'y a pas de secondaire. Le classement PC/EC décrit les réglages, pas un comportement mesuré. Avec le profil à trois nœuds, il faudrait rejouer : élection, `w:1` contre `majority`, lecture sur secondaire.

Une partition réseau au sens strict (deux moitiés vivantes qui ne se voient pas) n'a été jouée pour aucun des deux systèmes : les pannes sont des arrêts ou des refus d'accès.

## 6. Rejouer

```bash
./run_all.sh                       # Oracle : 00 à 10b
scripts/mongo/run_mongo.sh         # MongoDB : démarrage, chargement, clés, explain, panne
(cd ../../../2-mongodb-cluster && docker compose stop)   # arrêter le cluster
```

`run_mongo.sh` ne supprime que des collections de la base `club_sport`.
