# L5 - Performance et sécurité

Scripts : `scripts/sql/09a_comptes_system.sql` (comptes et rôles de test, en `system`), `scripts/sql/09_performance_securite.sql` (en `club`), `scripts/mesure_cache_vide.sh` (mesures à cache vidé, manuel). `./run_all.sh` enchaîne 09a puis 09.

## 0. Méthode

- Oracle AI Database 26ai Free 23.26.3, conteneur `oracle-bdd` du kit.
- Plans : `STATISTICS_LEVEL = ALL`. Chaque requête porte un commentaire unique (`/* mesure_C6_avant */`) ; son `sql_id` est retrouvé dans `v$sql`, puis `DBMS_XPLAN.DISPLAY_CURSOR(sql_id, child_number, 'ALLSTATS LAST')`. Temps : `TIMING` de sqlplus (lecture des lignes comprise, instrumentation comprise). `ARRAYSIZE 500`.
- **La mesure principale est le nombre de blocs lus (`Buffers`)**. Les lectures physiques (`Reads`) sont obtenues après `ALTER SYSTEM FLUSH BUFFER_CACHE`, donc à cache vidé ; en usage normal ces données sont en mémoire et `Reads` vaut 0.
- `SET STATEMENTCACHE 50` garde les curseurs ouverts jusqu'à la lecture du plan. Sans cela, l'instance Free (mémoire limitée) évinçait par moments le curseur juste après l'exécution et le plan était perdu (voir `JOURNAL.md`). `run_all.sh` s'arrête si un plan manque.
- Une seule série est rapportée ci-dessous, celle de la dernière chaîne complète du 26/12 : `Buffers` de `logs/09_performance_securite.log` ; `Reads` et temps du 3e de trois passages à cache vidé sur le même chargement (`logs/mesure_cache_vide_rejeu.log`). Les temps varient de quelques centièmes de seconde : un écart de cet ordre ne permet pas de conclure. D'un rechargement des données à l'autre, les `Buffers` de C6, Q7 et de la vue ne bougent pas, ceux de Q8 varient jusqu'à environ 8 %.

### Choix des trois requêtes

Les 19 requêtes (C1 à C9, Q1 à Q10) ont été mesurées avant tout changement, deux fois chacune, sur le schéma de l'étape 4. Ce tableau est la mesure de sélection, sur un chargement antérieur : il sert à choisir, pas à citer (les valeurs à citer sont en section 1).

| Requête | Buffers | Temps | Retenue |
|---|---|---|---|
| Q8 | 59 795 | 0,03 s | oui : de loin le plus de blocs |
| C6 | 2 702 | 0,55 s | oui : la plus longue |
| Q7 | 2 518 | 0,20 s | oui : deuxième plus longue |
| C3, C4, C5, C7, C9, Q3, Q4, Q10 | 2 512 à 2 518 | 0,02 à 0,10 s | non |
| Q5, Q6 | 1 857 et 1 805 | 0,09 et 0,06 s | non |
| C1, C2, C8, Q1, Q2, Q9 | moins de 450 | 0,01 s au plus | non |

## 1. Trois requêtes

### Index ajouté

`idx_res_couvrant ON reservation (id_cours, statut, date_reservation, montant, id_adherent) COMPRESS 2`

Il contient toutes les colonnes de `RESERVATION` lues par C6 et Q7. `COMPRESS 2` stocke une seule fois les couples `(id_cours, statut)` répétés. Taille mesurée : 1 536 blocs, contre 2 304 pour la table. La mesure « avant » se fait avec l'index `INVISIBLE`, sans rien supprimer.

### C6 : personnes présentes sur au moins deux sites

| Variante | Buffers | Reads | Temps |
|---|---|---|---|
| avant | 2 702 | 2 693 | 0,58 s |
| avec l'index | 1 929 | 1 916 | 0,58 s |
| avec l'index et réécriture | 1 929 | 1 916 | 0,15 s |

```
avant    |  6 | HASH JOIN                           364K   00:00:00.14
         | 10 |   TABLE ACCESS FULL  RESERVATION    364K   00:00:00.03
         |  5 | HASH GROUP BY                       36658  00:00:00.58
après    | 10 |   INDEX FAST FULL SCAN IDX_RES_COUVRANT 364K
         |  5 | HASH GROUP BY                       36658  00:00:00.15
```

- **Index :** les blocs baissent parce qu'Oracle lit l'index, plus petit, à la place de la table. Le temps ne change pas.
- **Réécriture :** regrouper sur `a.id_personne` au lieu de recalculer l'e-mail normalisé (`CASE`, `LOWER`, `REGEXP_REPLACE`) sur 364 000 lignes. C'est elle qui réduit le temps. Le résultat est identique (12 258), ce que `09` contrôle à chaque exécution. La réécriture est dans `09` ; le fichier 03 n'est pas modifié.

### Q7 : classement des cours par chiffre d'affaires dans chaque site

| Variante | Buffers | Reads | Temps |
|---|---|---|---|
| avant | 2 518 | 2 512 | 0,24 s |
| avec l'index | 1 745 | 1 735 | 0,23 s |

```
avant    |  7 | TABLE ACCESS FULL    RESERVATION        336K
après    |  7 | INDEX FAST FULL SCAN IDX_RES_COUVRANT   336K
```

**31 % de blocs en moins, aucun gain de temps.** Le temps est passé dans les jointures, le regroupement et le tri de 28 571 lignes, que l'index ne change pas.

### Q8 : groupes de réservation présents sur tous les sites

« Avant » = la formulation d'origine (commit 4332b6a, sites lus par `SELECT DISTINCT id_salle FROM cours`), sans les index ajoutés à l'étape L2. Sur les 2 834 groupes elle avait été interrompue après plus de 7 minutes (`JOURNAL.md`) ; elle est donc mesurée sur un **échantillon**.

Échantillon des 10 premiers groupes (celui que joue `09`) :

| Variante | Buffers | Reads | Temps |
|---|---|---|---|
| origine, sans index | 47 407 | 2 529 | 0,11 s |
| origine, avec index | 561 | 129 | 0,01 s |
| corrigée en L2 (sites lus dans `SALLE`) | 228 | 56 | 0,01 s |

Échantillon des 100 premiers groupes, mesuré une seule fois (cache non vidé) : origine sans index **4 min 52 s et 183 millions de Buffers** ; avec index 0,05 s ; corrigée moins de 0,01 s (plans non retrouvés pour ces deux dernières, donc pas de Buffers).

Le coût d'origine n'est pas proportionnel à l'échantillon : avec 100 groupes, la sous-requête relit `RESERVATION` 80 918 fois (colonne `Starts`), contre 21 fois avec 10 groupes. Je n'ai pas vérifié la cause de cet écart. On ne peut donc pas extrapoler un temps pour 2 834 groupes.

Sur tous les groupes :

| Variante | Buffers | Reads | Temps |
|---|---|---|---|
| corrigée en L2 (`NOT EXISTS` imbriqués) | 61 354 | 355 | 0,03 s |
| réécrite (`GROUP BY ... HAVING`) | 347 | 331 | 0,01 s |

```
avant    |  3 | FILTER                                  Starts 2834
         |  7 |   INDEX RANGE SCAN IDX_RES_GROUPE       Starts 6354
après    |  9 |   INDEX FULL SCAN  IDX_RES_GROUPE       Starts 1
         | 10 |   TABLE ACCESS FULL COURS               Starts 1
```

**Pourquoi les blocs baissent :** les `NOT EXISTS` imbriqués relancent une recherche par groupe et par site, et relisent les mêmes blocs des milliers de fois. La réécriture compte les sites distincts de chaque groupe et lit chaque bloc une seule fois. Les deux formes rendent les mêmes 1 278 groupes (différence vide, contrôlée par `09`). Le gain de temps (0,03 à 0,01 s) est trop petit pour être significatif ; les lectures physiques sont presque identiques.

### Coût et limites

- L'index occupe 1 536 blocs et doit être tenu à jour à chaque écriture ; ce surcoût n'a pas été mesuré.
- Le schéma est petit (la table tient en mémoire) : les temps restent sous la seconde.

## 2. Vue matérialisée : chiffre d'affaires par site et par jour

`mv_ca_site_jour` : `BUILD IMMEDIATE`, `REFRESH COMPLETE ON DEMAND`, `ENABLE QUERY REWRITE`, 2 367 lignes, 16 blocs. La création avec réécriture n'a demandé aucun droit `QUERY REWRITE` (objets du même schéma).

Requête de janvier 2026 (le mois du pic), la même dans les deux cas, avec et sans `NO_REWRITE` :

| Variante | Buffers | Reads | Temps |
|---|---|---|---|
| sans la vue | 1 745 | 1 735 | 0,09 s |
| avec la vue | 14 | 14 | 0,01 s ou moins |

```
sans  |  6 | INDEX FAST FULL SCAN IDX_RES_COUVRANT            23694
avec  |  2 | MAT_VIEW REWRITE ACCESS FULL MV_CA_SITE_JOUR        93
```

La requête interroge les tables ; Oracle la redirige vers la vue, qui contient déjà les sommes. La mesure « sans la vue » profite de `idx_res_couvrant`.

Temps de rafraîchissement complet : 0,18 à 0,32 s sur les exécutions observées.

**Limite : la vue est périmée entre deux rafraîchissements.** Démonstration de `09` après une réservation validée :

| Source | Chiffre d'affaires total |
|---|---|
| tables | 2 016 408 |
| vue matérialisée | 2 016 406 |

La vue passe à `STALE` et, avec `query_rewrite_integrity = enforced`, Oracle ne réécrit plus la requête : elle relit les tables. Une lecture **directe** de la vue (cas de l'analyste) rend en revanche l'ancien chiffre sans avertissement. Après rafraîchissement, elle repasse à `FRESH`.

## 3. Sécurité

### Comptes, rôles et droits

| Compte (rôle) | Droits sur les objets |
|---|---|
| `u_accueil` (`role_accueil`) | `SELECT` sur `v_adherent_accueil` |
| `u_analyste` (`role_analyste`) | `SELECT` sur `mv_ca_site_jour`, `v_stat_activite_categorie`, `v_stat_adherents_site` |
| `u_site_lyon` (`role_site_lyon`) | `SELECT` sur `cours` et `reservation`, filtrés par VPD |

Les mots de passe, écrits dans `09a`, sont des mots de passe de test. Les comptes sont créés par `system` : `club` n'a aucun droit de gestion des comptes. Le seul droit ajouté à `00` est `EXECUTE ON SYS.DBMS_RLS`, accordé par `SYS`.

`v_adherent_accueil` expose identifiant, prénom, site et date d'inscription : ni nom, ni e-mail, ni téléphone, inutiles à l'accueil.

### VPD

La fonction `f_vpd_site` rend un prédicat seulement quand le compte connecté est `U_SITE_LYON` : `id_salle = 4` sur `COURS`, et les cours de la salle 4 sur `RESERVATION`. Elle lit `SYS_CONTEXT('USERENV','SESSION_USER')` : aucun contexte applicatif n'est à créer. La VPD est disponible sur cette édition ; le masquage et l'audit unifié n'ont pas été utilisés.

Référence vue par `club` : salle 2 = 6 318 cours et 81 657 réservations ; salle 3 = 9 042 et 115 680 ; salle 4 = 13 211 et 167 179.

### Preuves (connexions réelles, sortie de `09`)

| Compte | Ce qu'il voit | Ce qui est refusé (message exact) |
|---|---|---|
| `u_accueil` | 20 467 lignes ; colonnes `ID_ADHERENT`, `PRENOM`, `SITE`, `DATE_INSCRIPTION` | colonne e-mail : `ORA-00904: "EMAIL": invalid identifier` ; `ADHERENT` : `ORA-00942: table or view "CLUB"."ADHERENT" does not exist` ; `PERSONNE` et `MV_CA_SITE_JOUR` : même ORA-00942 ; mise à jour : `ORA-41900: missing UPDATE privilege on "CLUB"."V_ADHERENT_ACCUEIL"` |
| `u_analyste` | vue matérialisée : 2 367 lignes, total 2 016 406 ; 130 lignes catégorie × mois ; adhérents par site et année | `V_ADHERENT_ACCUEIL`, `PERSONNE`, `ADHERENT`, `RESERVATION` : `ORA-00942` ; suppression : `ORA-41900: missing DELETE privilege on "CLUB"."MV_CA_SITE_JOUR"` |
| `u_site_lyon` | 13 211 cours, tous de la salle 4 ; 167 179 réservations ; 0 cours d'un autre site | `ADHERENT`, `PERSONNE` : `ORA-00942` ; `ORA-41900: missing UPDATE privilege on "CLUB"."RESERVATION"` ; `ORA-41900: missing DELETE privilege on "CLUB"."COURS"` |

Une fois la VPD en place, la réécriture vers la vue matérialisée fonctionne toujours pour `club`, et le rafraîchissement aussi.

### Limites

- La VPD ne restreint que `U_SITE_LYON`. Un autre compte à qui l'on donnerait `SELECT` sur ces tables verrait tout : chaque nouveau compte de site doit être ajouté à la fonction. `SYS` n'est jamais soumis à la VPD.
- `u_site_lyon` voit `id_adherent` dans ses réservations : pas d'identité directe, mais un identifiant stable.
- `u_accueil` voit les adhérents de tous les sites.
- Les agrégats de l'analyste ne sont pas protégés contre les petits effectifs.
- `09` rend des index invisibles et valide puis retire une réservation de démonstration : à ne pas jouer pendant que la base est utilisée. Chaque exécution laisse deux lignes dans le journal d'audit.

## 4. Vérification sur un kit neuf

La chaîne a été jouée 10 fois de suite dans un conteneur temporaire recréé pour l'occasion (même image, même `oracle-init`, volume neuf), ensuite supprimé :

- avant : `club` n'a que les droits du script du kit ;
- après : les mêmes, plus `EXECUTE ON DBMS_RLS` et `READ ON DIR_PROJET` ;
- 10 fois sur 10 : code retour 0, aucune erreur, 12 plans sur 12, C1 à C9 identiques, tests T1 à T5 réussis, 14 refus d'accès, 364 516 réservations à la fin ;
- comptes : 4 / 5 / 20416 / 20467 / 28571 / 2834 / 364516 / 553.
