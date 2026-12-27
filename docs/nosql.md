# L7 - NoSQL : recherche (Elasticsearch) et recommandation (Neo4j)

Toutes les valeurs viennent d'exécutions réelles du 26/12/2026 sur le kit (journaux dans `logs/nosql_*.log`, non versionnés). Elasticsearch 9.5.5, Neo4j 5.26 Community, un seul nœud chacun, sans authentification.

## 0. Lancement

Manuel, hors `run_all.sh`. Préalable : `oracle-bdd` démarré et schéma `club` chargé. Rien à installer : `curl` et `cypher-shell` des conteneurs, `bash` et `awk` du poste.

```bash
scripts/nosql/run_nosql.sh es                # chargement, 3 recherches, mêmes recherches en SQL
scripts/nosql/run_nosql.sh es-panne          # cohérence et disponibilité
scripts/nosql/run_nosql.sh es-effacement     # RGPD : contrôle de l'index
scripts/nosql/run_nosql.sh neo4j             # export Oracle, chargement, recommandation Cypher et SQL
scripts/nosql/run_nosql.sh neo4j-effacement  # RGPD : efface une personne du graphe (ou : neo4j-effacement <id>)
scripts/nosql/run_nosql.sh neo4j-panne       # contrainte d'unicité, arrêt et reprise
scripts/nosql/run_nosql.sh arreter           # arrête les deux moteurs (les volumes sont conservés)
scripts/nosql/run_nosql.sh tout              # tout sauf neo4j-effacement, puis arrêt de Neo4j
```

Le lanceur démarre un moteur avec `docker compose --profile <moteur> up -d` dans `3-nosql` et arrête l'autre (`stop`, jamais `down -v`). `KIT_NOSQL` permet d'indiquer un autre chemin vers `3-nosql`. Pour Neo4j, les CSV exportés d'Oracle sont déposés dans `donnees/aeroports/club_g8/` (dossier monté `/donnees`), puis supprimés après le chargement.

## 1. Elasticsearch : barre de recherche des cours

### Modèle et chargement
Index `cours`, un document par cours, `_id` = `id_cours`, mapping strict (`scripts/nosql/es_index.json`) :

| Champ | Type |
|---|---|
| libelle | `text`, analyseur `sans_accent` (minuscules, asciifolding) |
| categorie, site, jour | `keyword` avec normalisation (minuscules, sans accent) |
| debut | `date` |
| id_cours, duree_minutes, capacite, prix_unitaire | numériques |

Source : `data/cours.csv` et `data/salles.csv`, convertis par `es_bulk.awk` (le jour de la semaine est calculé ; les 7 comptes sont identiques à ceux d'Oracle).

**28571 documents indexés** (attendu 28571), aucune erreur `_bulk`, 2,3 Mo, chargement de 1,4 à 1,6 s. `number_of_replicas: 0` : avec un seul nœud, une réplique ne pourrait pas être placée.

### Trois recherches

| Recherche | Résultats | `took` 1re exécution | `took` 5 suivantes | La même en SQL | Blocs lus |
|---|---|---|---|---|---|
| `cours natasion` (faute), `fuzziness: AUTO` | 5711 | 52 ms | 5 à 9 ms | `LIKE '%natasion%'` : **0** ; `LIKE '%natation%'` : 5711 | 247 ; 722 |
| site `venissieux` + catégorie `yoga` | 1833 | 16 ms | 2 à 7 ms | jointure 3 tables : 1833 | 255 |
| début en janvier 2026 | 1200 | 12 ms | 2 ms | plage sur `debut` : 1200 | 249 |

Les requêtes sont dans `es_q1_faute.json`, `es_q2_site_categorie.json`, `es_q3_janvier.json` et `sql_recherche.sql`. Les temps SQL (`A-Time`) vont de 0,01 à 0,04 s.

### Ce que SQL avec LIKE ne fait pas, et les limites
- **Tolérance aux fautes** : `LIKE` renvoie 0 pour `natasion`. Il faut que l'application corrige la saisie.
- **Classement par pertinence** : Elasticsearch calcule un score, `LIKE` non. **Sur nos données ce score n'apporte rien** : les libellés sont tous de la forme « Cours <catégorie> <n> », les premiers résultats ont tous le même score (1,4454767).
- Sur les filtres exacts (site, catégorie, dates), SQL donne les mêmes résultats en quelques centaines de blocs : Elasticsearch n'est pas nécessaire pour cela.
- Oracle Text propose aussi une recherche approchée ; nous ne l'avons pas testée.

### Pourquoi pas les trois autres moteurs du kit
- **Redis** : Redis 8 embarque un moteur de recherche, mais index et documents doivent tenir en mémoire, et nous ne l'avons pas mesuré.
- **Cassandra** : le modèle est construit autour de requêtes par clé connues d'avance, pas d'une saisie libre approximative avec score.
- **Neo4j** : il a des index plein texte, mais il faudrait charger un graphe pour un besoin qui n'utilise aucune relation.

### Cohérence et disponibilité observées (`es-panne`)
- Intervalle de rafraîchissement porté à 30 s pour l'essai (1 s par défaut) : après écriture, `GET` par identifiant trouve le document, **la recherche renvoie 0** ; après `_refresh`, elle renvoie 1. La recherche est en quasi temps réel.
- Nœud arrêté : plus aucune réponse (`Error response from daemon: container … is not running`). Aucune réplique, donc aucune disponibilité pendant la panne.
- Redémarrage : index `green` en 12 à 18 s (deux essais), 28571 documents conservés.
- L'index est une **copie** : un cours modifié dans Oracle n'y est pas reporté sans rechargement.

### RGPD
- **Stocké** : uniquement des données de cours (liste des champs ci-dessus). Aucune donnée d'adhérent.
- **Effacement d'un adhérent : rien à effacer.** Commandes jouées (`es-effacement`) : `GET /cours/_mapping` ; `_count` sur `example.org OR Lefebvre` → 0 ; `_count` sur l'existence de `id_adherent`, `id_personne` ou `email` → 0.
- Si des données personnelles étaient un jour indexées, il faudrait `_delete_by_query` (les documents supprimés ne quittent le disque qu'à la fusion des segments ; non mesuré ici).
- Sécurité désactivée dans le kit et port 9200 publié : acceptable en TP, pas en production.

## 2. Neo4j : recommandation

### Modèle et chargement
`(:Adherent {id_personne})-[:A_RESERVE {nb}]->(:Cours {id_cours, libelle, categorie, site, debut})`, contraintes d'unicité sur les deux identifiants. Source : export d'Oracle (réservations valides et confirmées). **Un nœud par personne** ; ni nom, ni e-mail, ni téléphone. Chargement : 10 à 11 s.

| | Neo4j | Oracle | Écart |
|---|---|---|---|
| Nœuds Adherent | 20416 | 20416 personnes avec réservation confirmée (et 20416 personnes au total) | 20467 fiches `ADHERENT` : 51 doublons fusionnés par `PERSONNE` |
| Nœuds Cours | 28571 | 28571 cours avec réservation confirmée (28571 au total) | aucun |
| Relations A_RESERVE | 335784 | 335784 couples (personne, cours) distincts | 336092 réservations confirmées : 308 sont une nouvelle réservation du même cours par la même personne |
| Somme des `nb` | 336092 | 336092 réservations confirmées | aucun |

### Recommandation
« Les adhérents qui ont réservé les mêmes cours que moi : quels cours ont-ils réservés, que je n'ai pas ? » Score = nombre de ces voisins ayant réservé le cours ; 10 premiers, ex æquo départagés par `id_cours`. Cypher : `neo4j_reco.cypher` ; SQL : `sql_reco.sql`. Personnes témoins : celle au nombre médian de cours, et celle qui en a le plus.

**Le top 10 est identique dans les deux moteurs, pour les deux personnes.**

| | personne 15279 | personne 3062 |
|---|---|---|
| Cours réservés / voisins | 16 / 198 | 36 / 442 |
| Premier résultat | cours 14599 (score 4) | cours 19452 (score 6) |
| Cypher, 1er appel | 688 ms (moteur à froid) | 59 ms |
| Cypher, 4 appels suivants | 20 à 31 ms | 24 à 42 ms |
| SQL sans instrumentation, 5 exécutions | 10 à 40 ms | 10 à 30 ms |
| SQL avec statistiques de plan (`A-Time`) | 60 à 110 ms | 50 à 80 ms |
| SQL, blocs lus | 1931 | 1991 |
| Cypher, db hits (`PROFILE`, 3 chargements) | 62094 à 82535 | 150219 à 170566 |

**Conclusion : SQL est aussi rapide, voire plus rapide.** Sur ce volume et à deux sauts, Neo4j n'apporte pas de gain de temps. Il apporte une requête plus courte et plus lisible (6 lignes contre 20) et un modèle prêt pour des parcours plus longs, au prix d'une copie à recharger. Le SQL profite de l'index couvrant créé en L5 (`IDX_RES_COUVRANT`). Les blocs Oracle et les db hits ne sont pas la même unité : ils ne se comparent pas. Les temps non plus au milliseconde près (clients différents).

Limite : la recommandation demandée ne filtre pas les cours déjà passés ; une version de production ajouterait `WHERE c.debut > ...`.

### Pourquoi pas les trois autres moteurs du kit
- **Redis** : faisable avec des ensembles par cours, mais le parcours à deux sauts serait à programmer côté application, le tout en mémoire.
- **Cassandra** : pas de jointure ; il faudrait précalculer les recommandations dans une table par requête.
- **Elasticsearch** : pas de parcours de relations ; il faudrait plusieurs allers-retours ou une suggestion approchée.

### Cohérence et disponibilité observées (`neo4j-panne`)
- Instance unique, transactions ACID. Doublon refusé par la contrainte : ``Node(28486) already exists with label `Adherent` and property `id_personne` = 3004``.
- Instance arrêtée : aucune réponse ; la Community Edition du kit ne fait pas de cluster.
- Redémarrage en 6 s, données conservées.
- Le graphe est une **copie** d'Oracle : une réservation ou une annulation n'y apparaît qu'au rechargement.

### RGPD
- **Stocké** : un identifiant pseudonyme (`id_personne`) et l'historique des cours réservés. Cela reste une donnée personnelle (ré-identifiable avec Oracle), et les horaires et lieux décrivent les habitudes de la personne.
- **Minimisation** : aucune propriété nominative (les propriétés des nœuds sont listées par `neo4j_comptes.cypher`).
- **Effacement joué** (`neo4j-effacement`, personne 15279) :

```cypher
MATCH (a:Adherent {id_personne: $p}) DETACH DELETE a;
```
Résultat : `Deleted 1 nodes, Deleted 16 relationships` ; ensuite 20415 adhérents et 335768 relations, les 28571 cours restent.
- **Limites** : un rechargement depuis Oracle **recrée** la personne (constaté : retour à 20416) ; l'effacement doit d'abord être fait dans Oracle, ce que le projet ne scripte pas. Nous n'avons pas vérifié la disparition des données des journaux de transactions de Neo4j ni du volume.
- Sécurité désactivée dans le kit, ports 7474 et 7687 publiés : acceptable en TP seulement.
