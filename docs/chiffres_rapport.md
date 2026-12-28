# Chiffres du projet

Toutes les mesures, avec leur source. `logs/` n'est pas versionné : les journaux sont ceux des exécutions du 26/12/2026 sur le kit, et se régénèrent avec `./run_all.sh`, `scripts/mongo/run_mongo.sh` et `scripts/nosql/run_nosql.sh`. Les temps varient d'une exécution à l'autre.

## 1. Valeurs de contrôle

| Contrôle | Valeur | Source |
|---|---|---|
| C1 personnes distinctes | 20416 | `logs/03_controls_C1_C9.log` |
| C2 invalides | 553 = 378 + 59 + 116 | idem |
| C3 valides confirmées | 336092 | idem |
| C4 jour le plus chargé | 2026-01-11 : 15885 | idem |
| C5 chiffre d'affaires | Lyon 923962, Villeurbanne 452631, Vénissieux 639813 (total 2016406) | idem |
| C6 personnes sur au moins 2 sites | 12258 | idem |
| C7 cours en surcharge | 38 | idem |
| C8 groupes sur au moins 2 sites | 1958 (recalcul pandas identique) | idem ; `JOURNAL.md` |
| C9 places confirmées | boxe 67734, cross-training 66600, natation 67253, pilates 66532, yoga 67973 | idem |
| Q8 groupes sur tous les sites | 1278 (recalcul pandas identique) | `logs/04_business_queries.log` ; `JOURNAL.md` |
| 3NF : violations des DF F1 à F6 | 0 | `logs/05_normalisation.log` |
| Contre-exemples N1 / N2 | 6 groupes / 362 couples | idem |
| Groupes avec plus d'une personne (`id_groupe` → `id_personne` tient) | 0 | requête de `docs/normalisation.md` (N1 bis) |
| Jointure du modèle / table à plat | 364516 / 364516 lignes, 0 écart | idem |
| Tests T1 à T5 | tous OK | `logs/07_tests_fiabilite.log` |

## 2. Volumétrie

| Objet | Lignes | Source |
|---|---|---|
| CSV salles / adhérents / cours / réservations | 4 / 20467 / 28571 / 365069 | `JOURNAL.md` |
| SALLE, CATEGORIE_COURS, PERSONNE, ADHERENT | 4, 5, 20416, 20467 | `logs/02_load_data.log` |
| COURS, GROUPE_RESERVATION | 28571, 2834 | idem |
| RESERVATION, REJET_RESERVATION | 364516, 553 | idem |
| Statuts des réservations chargées | 336092 confirmées, 28424 annulées | `SELECT statut, COUNT(*) FROM reservation GROUP BY statut` |
| RESERVATION / IDX_RES_COUVRANT / MV_CA_SITE_JOUR | 2304 / 1536 / 16 blocs | `user_segments` ; `logs/09_performance_securite.log` |
| MV_CA_SITE_JOUR | 2367 lignes | `logs/09_performance_securite.log` |
| Réservations du CSV postérieures au 21/12/2026 | 348 (347 valides, 1 rejetée) | `SELECT COUNT(*) FROM ext_reservations WHERE SUBSTR(date_reservation, 1, 10) > '2026-12-21'` |
| Document MongoDB | 167 octets en moyenne | `logs/mongo_01_preparer.log` |

## 3. Répartition par site

| Mesure | Villeurbanne (2) | Vénissieux (3) | Lyon (4) | Source |
|---|---|---|---|---|
| Adhérents rattachés | 4475 | 6488 | 9504 | Q1, rejouée (`scripts/sql/04_business_queries.sql`) |
| Cours | 6318 | 9042 | 13211 | `logs/10_distribution.log` |
| Réservations chargées | 81657 | 115680 | 167179 | idem |
| Chiffre d'affaires confirmé | 452631 | 639813 | 923962 | `logs/03_controls_C1_C9.log` |
| Réservations de janvier 2026 | 6080 | 8170 | 11478 | `logs/mongo_01_preparer.log` |

Le siège (Paris) n'a ni adhérent ni cours.

## 4. Pic du 11 janvier 2026

| Mesure | Valeur | Source |
|---|---|---|
| Réservations valides le 11/01 (tous statuts) | 15885 (4,4 % des 364516) | C4 |
| Deuxième jour le plus chargé | 09/01/2025 : 581 | requête ci-dessous |
| Moyenne par jour (789 jours avec réservation) | 462 | idem |
| Réservations de janvier 2026 | 25728 | `logs/mongo_01_preparer.log` |
| Le 11/01 par site : Villeurbanne / Vénissieux / Lyon | 3756 / 4970 / 7159 | requête ci-dessous |
| dont confirmées | 3452 / 4567 / 6604 | idem |

```sql
SELECT TRUNC(date_reservation), COUNT(*) FROM reservation GROUP BY TRUNC(date_reservation) ORDER BY 2 DESC FETCH FIRST 3 ROWS ONLY;
SELECT ROUND(COUNT(*) / COUNT(DISTINCT TRUNC(date_reservation))), COUNT(DISTINCT TRUNC(date_reservation)) FROM reservation;
SELECT c.id_salle, COUNT(*), COUNT(CASE WHEN r.statut = 'CONFIRMEE' THEN 1 END)
FROM reservation r JOIN cours c ON c.id_cours = r.id_cours
WHERE TRUNC(r.date_reservation) = DATE '2026-01-11' GROUP BY c.id_salle ORDER BY 1;
```

## 5. Blocs lus et temps (L5)

Une seule série, celle de la dernière chaîne complète du 26/12 : `Buffers` de `logs/09_performance_securite.log` ; `Reads` et temps du 3e de trois passages à cache vidé sur le même chargement (`logs/mesure_cache_vide_rejeu.log`, requêtes de `09` rejouées par un script temporaire sans création d'objets ni de droits ; la commande du dépôt, `scripts/mesure_cache_vide.sh`, rejoue `09` en entier).

| Mesure | Buffers | Reads | Temps |
|---|---|---|---|
| C6 avant | 2702 | 2693 | 0,58 s |
| C6 avec l'index | 1929 | 1916 | 0,58 s |
| C6 avec l'index et réécriture | 1929 | 1916 | 0,15 s |
| Q7 avant | 2518 | 2512 | 0,24 s |
| Q7 avec l'index | 1745 | 1735 | 0,23 s |
| Q8 d'origine, 10 groupes, sans index | 47407 | 2529 | 0,11 s |
| Q8 d'origine, 10 groupes, avec index | 561 | 129 | 0,01 s |
| Q8 corrigée en L2, 10 groupes | 228 | 56 | 0,01 s |
| Q8 corrigée en L2, tous les groupes | 61354 | 355 | 0,03 s |
| Q8 réécrite, tous les groupes | 347 | 331 | 0,01 s |
| Chiffre d'affaires de janvier sans la vue matérialisée | 1745 | 1735 | 0,09 s |
| idem avec la vue | 14 | 14 | 0,01 s ou moins |

D'un rechargement à l'autre, les blocs de C6, Q7 et de la vue ne bougent pas ; ceux de Q8 varient jusqu'à environ 8 %.

| Autre mesure | Valeur | Source |
|---|---|---|
| Création / rafraîchissement complet de la vue | 0,24 s / 0,18 s | `logs/09_performance_securite.log` |
| Vue périmée après une réservation | tables 2016408, vue 2016406 (`STALE`) | idem |
| Q8 d'origine, 100 groupes, sans index | 4 min 52 s, 183 millions de Buffers (mesuré une fois) | `JOURNAL.md`, `docs/performance_securite.md` |
| Q8 d'origine, tous les groupes | interrompue après plus de 7 minutes | `JOURNAL.md` |
| Q8 après les index de L2 | 4,72 s | `JOURNAL.md` |

## 6. Concurrence (L4)

Source : `JOURNAL.md`, sorties du 25/12 (`scripts/sql/08_concurrence_*.sql`). Cours de test à 1 place, deux sessions à 4 s d'écart, pause de 15 s.

| Scénario | Résultat | Observation `v$session` |
|---|---|---|
| Sans verrou | les 2 sessions valident : **2 places pour une capacité de 1** | aucune session bloquée |
| `pkg_reservation` | A valide à 21:41:31.1 ; B attend puis reçoit `ORA-20011` : **1 place** | B (sid 175) bloquée par A (sid 222), `enq: TX - row lock contention` |

Après chaque scénario : 364516 réservations. Cours dont les places restantes sont négatives dans les données d'origine : 38.

## 7. Distribution (L6)

### Oracle

| Mesure (chiffre d'affaires de Lyon, 923962), 3 exécutions | Temps | Source |
|---|---|---|
| Tables du siège | 0,01 s au plus | `logs/mesure_vues_globales_rejeu.log` |
| `v_reservation_global` joint à `v_cours_global` | 53,02 à 53,26 s | idem |
| Jointure exécutée sur `site_lyo` (`@lk_lyo`, hint `DRIVING_SITE`) | 0,01 à 0,02 s | idem |

Contrôles par les vues : 28571 cours, 364516 réservations, C3 et C5 identiques, 0 différence avec le siège (`logs/10_distribution.log`). Pannes : `ORA-02050` ou `ORA-02051` au `COMMIT`, `ORA-28000` sur site verrouillé (`logs/10b_panne_site.log`).

### MongoDB : documents par shard1 / shard2 / shard3

Source : `logs/mongo_02_cles.log`.

| Clé | Chunks | Total (364516) | Janvier 2026 (25728) | 11/01 (15885) |
|---|---|---|---|---|
| `{id_salle:1}` par défaut | 1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| `{id_salle:1}`, 1 Mo | 3 jumbo sur shard1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| `{id_salle:1}`, placés à la main | 3 jumbo | 22,4 / 31,7 / 45,9 % | 23,6 / 31,8 / 44,6 % | 23,6 / 31,3 / 45,1 % |
| **`{id_cours:"hashed"}` (retenue)** | 3 | **33,6 / 32,5 / 33,9 %** | **34,2 / 30,6 / 35,2 %** | **34,1 / 30,7 / 35,2 %** |
| `{id_adherent:"hashed"}` | 3 | 33,6 / 32,3 / 34,1 % | 33,3 / 32,6 / 34,2 % | 33,2 / 32,4 / 34,4 % |
| `{id_salle:1,id_cours:1}` par défaut | 1 | 100 / 0 / 0 % | 100 / 0 / 0 % | 100 / 0 / 0 % |
| idem, 4 chunks placés à la main | 4 | 45,3 / 31,7 / 22,9 % | 46,7 / 31,8 / 21,5 % | 46,9 / 31,3 / 21,8 % |

| Requête : shards interrogés | salle | cours haché | adhérent haché | salle + cours |
|---|---|---|---|---|
| par site | 1 | 3 | 3 | 2 |
| par cours | 3 | 1 | 3 | 3 |
| par cours + site | 1 | 1 | 3 | 1 |
| par adhérent | 3 | 3 | 1 | 3 |

| Mesure | Valeur | Source |
|---|---|---|
| Valeurs distinctes : `id_salle` / `id_cours` / `id_adherent` | 3 / 28571 / 20467 (au plus 167179 / 34 / 37 documents) | `logs/mongo_01_preparer.log` |
| `find({id_cours:1})` | 1 shard, 6 documents examinés pour 6 rendus | `logs/mongo_03_explain.log` |
| `find({id_adherent:12567})` | 3 shards, 364516 examinés pour 17 rendus | idem |
| Shard arrêté : lecture, écriture / transaction | erreur après 15 s / 60 s | `logs/mongo_05_panne.log` |
| Après reprise | 364516 documents | idem et `logs/mongo_06_reprise.log` |

## 8. Recherche et recommandation (L7)

### Recherche (Elasticsearch)

Sources : `logs/nosql_es_charger.log`, `nosql_es_requetes.log`, `nosql_sql_recherche.log`, `nosql_es_panne.log`.

28571 documents, 2,3 Mo, chargement `_bulk` 1408 ms.

| Recherche | Résultats | 1re exécution | 5 suivantes | Blocs Oracle |
|---|---|---|---|---|
| `natasion` (faute) | 5711 (SQL `LIKE` : 0) | 52 ms | 5 à 9 ms | 247 (`LIKE` avec la faute), 722 (sans) |
| Vénissieux + yoga | 1833 | 16 ms | 2 à 7 ms | 255 |
| janvier 2026 | 1200 | 12 ms | 2 ms | 249 |

Score maximal 1,4454767, partagé par les premiers résultats. Redémarrage après arrêt : 12 s.

### Recommandation (Neo4j)

Sources : `logs/nosql_neo4j_final.log`, `nosql_sql_reco_*.log`, `nosql_tout.log`, `nosql_neo4j_effacement.log`, `nosql_neo4j_panne.log`.

Graphe : 20416 adhérents, 28571 cours, 335784 relations (somme des `nb` : 336092). Chargement 11 s.

| | personne 15279 | personne 3062 |
|---|---|---|
| Cours réservés / voisins | 16 / 198 | 36 / 442 |
| Cypher, 1er appel | 688 ms (à froid) | 59 ms |
| Cypher, 4 appels suivants | 20 à 31 ms | 24 à 42 ms |
| SQL sans instrumentation, 5 exécutions | 10 à 40 ms | 10 à 30 ms |
| SQL, blocs lus | 1931 | 1991 |
| Cypher, db hits (deux chargements journalisés) | 62094 et 82535 | 150252 et 170566 |

Top 10 identique dans les deux moteurs. Effacement de la personne 15279 : 1 nœud et 16 relations supprimés, puis 20415 adhérents et 335768 relations. Redémarrage : 6 s.
