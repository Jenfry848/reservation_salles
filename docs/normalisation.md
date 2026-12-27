# Normalisation (L3)

Toutes les valeurs ci-dessous viennent de l'exécution de `scripts/sql/05_normalisation.sql` sous Oracle (compte `club`, kit neuf, chemin `/scripts/projet`) sur les 364516 réservations valides. Un recalcul indépendant en pandas sur les CSV donne les mêmes nombres (364516 réservations valides, 0 écart de montant, N1 = 6, N2 = 362).

Une DF mesurée à 0 violation est vraie **sur ce jeu de données** ; ce n'est pas une preuve qu'elle sera toujours vraie. Elle est retenue parce qu'elle correspond aussi à la règle métier.

## 1. Table à plat

`OPERATIONS_A_PLAT` joint les six tables du modèle (réservation, adhérent, personne, cours, catégorie, salle) : **364516 lignes**, une par réservation valide. La vue `V_RESERVATIONS_DENORMALISEES` en donne une version réduite pour les analyses (364516 lignes).

## 2. Dépendances fonctionnelles testées

| Réf. | Dépendance | Source du test | Violations mesurées | Verdict |
|---|---|---|---|---|
| F1 | id_adherent → nom, prénom, e-mail, téléphone, date d'inscription, id_salle | table à plat | 0 | DF vraie |
| F2 | id_cours → libellé, début, durée, capacité, prix, catégorie, salle | table à plat | 0 | DF vraie |
| — | id_categorie → libellé | table à plat | 0 | DF vraie |
| F3 | id_salle (de l'adhérent) → ville | tables externes (CSV adhérents) | 0 | DF vraie |
| F3 bis | ville de l'adhérent = ville de sa salle | CSV adhérents joints à SALLE | 0 écart | `ADHERENT.ville` est redondante, supprimée |
| F4 | id_salle (du cours) → nom, ville, rôle | table à plat | 0 | DF vraie |
| F5 | e-mail normalisé → nom, prénom, téléphone | tables externes (CSV adhérents) | 0 | DF vraie |
| F6 | montant = prix_unitaire × nb_places | table à plat | 0 | DF vraie |
| N1 | id_groupe → id_adherent | table à plat | **6** groupes | **DF fausse** (au niveau de la fiche, à cause des doublons) |
| N1 bis | id_groupe → id_personne | requête ci-dessous, hors `05` | **0** groupe | DF vraie |
| N2 | (id_adherent, id_cours) → id_reservation | table à plat | **362** couples | **DF fausse** |

Remarques :
- F3 et F5 sont testées sur les CSV (via les tables externes de `02_load_data.sql`), parce que `ADHERENT.ville` n'existe plus dans le modèle et que le nom/prénom d'une fiche vient de `PERSONNE`, ce qui rendrait le test sur la table à plat tautologique.
- N1 : les 6 groupes en infraction portent chacun 2 numéros d'adhérent qui sont les deux fiches d'une même personne (même e-mail à la casse près). Le groupe ne détermine donc pas la fiche (`id_adherent`), mais il détermine la personne : **0** groupe contient plus d'une personne (N1 bis). `GROUPE_RESERVATION` ne porte que son identifiant : le modèle n'impose pas cette règle. `pkg_reservation` la respecte pour les groupes qu'il crée (un adhérent par appel, un identifiant de groupe déjà utilisé est refusé).

  ```sql
  SELECT COUNT(*) FROM (
    SELECT r.id_groupe FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
    WHERE r.id_groupe IS NOT NULL GROUP BY r.id_groupe HAVING COUNT(DISTINCT a.id_personne) > 1);
  ```

- N2 : un même adhérent peut réserver plusieurs fois le même cours. Le couple (adhérent, cours) n'est donc pas une clé de `RESERVATION`, la clé est `id_reservation`.

## 3. Décomposition (3NF / BCNF)

| Table | Clé | Attributs | Justification |
|---|---|---|---|
| SALLE | id_salle | nom, ville, rôle, id_salle_mere (siège → sites) | F4. Le seul déterminant est la clé. 3NF et BCNF. |
| PERSONNE | id_personne (e-mail normalisé unique) | nom, prénom, téléphone, email_norm | F5. 20416 personnes pour 20467 fiches (51 doublons d'e-mail). |
| ADHERENT | id_adherent | id_personne, e-mail (brut), date d'inscription, id_salle | F1, F3 : la ville est retirée (déterminée par la salle). Nom, prénom et téléphone sont dans PERSONNE. |
| CATEGORIE_COURS | id_categorie (libellé unique) | libellé | id_categorie → libellé. |
| COURS | id_cours | libellé, début, durée, capacité, prix_unitaire, id_categorie, id_salle | F2. 3NF et BCNF. |
| GROUPE_RESERVATION | id_groupe | — | N1 : le groupe ne détermine pas la fiche adhérent ; il détermine la personne (N1 bis), qui n'est pas stockée ici. |
| RESERVATION | id_reservation | date, nb_places, montant, statut, id_groupe, id_cours, id_adherent | N2 : la clé est id_reservation. Voir §5 pour `montant`. |

L'e-mail brut reste dans `ADHERENT` (valeur de la fiche), l'e-mail normalisé dans `PERSONNE` : c'est un choix de conception, pas une DF testée.

## 4. Décomposition sans perte

Mesures de `05_normalisation.sql` :
- la jointure des tables du modèle (avec `LEFT JOIN` sur `GROUPE_RESERVATION`) donne **364516 lignes**, comme la table à plat ;
- l'écart ligne à ligne (`MINUS` dans les deux sens) entre la jointure du modèle et la table à plat est de **0** ;
- le nombre de réservations valides (364516) est confirmé indépendamment en pandas à partir des CSV.

Limite : la table à plat est elle-même construite par cette jointure, donc le test d'écart ligne à ligne ne prouve que la cohérence des jointures. La preuve de non-perte repose surtout sur les DF F1 à F5 (clés des tables) et sur le décompte indépendant.

## 5. Dénormalisation assumée : RESERVATION.MONTANT

`montant` = prix_unitaire × nb_places (F6 : **0 écart** sur les 364516 réservations, contrôle aussi fait sur les tables du modèle : 0). Cette dépendance (id_cours, nb_places) → montant a pour déterminant un ensemble qui n'est pas une clé : en toute rigueur ce n'est ni 3NF ni BCNF.

On la garde volontairement :
- le prix est **figé à la date de réservation** : si `COURS.prix_unitaire` change plus tard, le montant payé ne doit pas changer ;
- le chiffre d'affaires (C5, Q3, Q7, Q10) se calcule **sans jointure** avec `COURS`.

Le contrôle F6 montre qu'à ce jour le montant stocké est cohérent avec le prix du cours. Il sera protégé par un trigger à l'étape L4 (pas encore implémenté).
