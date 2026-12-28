# Défauts des données

Volumes mesurés sous Oracle le 26/12/2026, après chargement des 4 CSV (requêtes en fin de document). Fichiers sources : 20467 fiches adhérent, 28571 cours, 365069 réservations. Les CSV ne sont jamais modifiés.

Trois décisions possibles : **correction** (faite au chargement ou dans le modèle), **rejet tracé** (ligne écartée dans `REJET_RESERVATION` avec son motif), **tolérance** (ligne conservée telle quelle).

## Défauts traités

| Défaut | Volume | Décision | Justification |
|---|---|---|---|
| Fiches adhérent en double (même e-mail après minuscules et suppression des espaces) | 51 fiches en trop : 51 e-mails portés par 2 fiches chacun (20467 fiches, 20416 personnes) | **Correction** : une ligne `PERSONNE` par e-mail normalisé, les 2 fiches `ADHERENT` sont gardées et la désignent | Dans les 51 paires, nom, prénom et téléphone sont identiques et l'e-mail brut diffère. Supprimer une fiche casserait les réservations qui la référencent. |
| Adhérents sans e-mail | 33 fiches | **Tolérance** : chaque fiche compte comme une personne distincte | Sans e-mail, aucun critère fiable pour rapprocher deux fiches. Limite : un doublon parmi elles ne serait pas détecté. |
| Réservations sur un cours inexistant | 378 lignes, 364 identifiants de cours distincts, dont 350 au statut confirmé | **Rejet tracé** (`COURS_INEXISTANT`) | Sans cours, ni site, ni date, ni capacité ; la clé étrangère l'interdit. |
| Montants négatifs | 59 lignes, de -12 à -1, dont 49 confirmées | **Rejet tracé** (`MONTANT_NEGATIF`) | Invalide selon la règle du sujet. Rien n'indique la bonne valeur (erreur de saisie ou remboursement) : on ne corrige pas. |
| Date de réservation après le début du cours | 116 lignes, dont 104 confirmées | **Rejet tracé** (`DATE_APRES_DEBUT`) | Invalide selon la règle du sujet. Le trigger de L4 refuse ensuite ce cas à l'écriture (`ORA-20001`). |

Total rejeté : 378 + 59 + 116 = **553** (aucune ligne n'a deux motifs). 364516 réservations chargées + 553 rejetées = 365069 lignes du CSV.

## Anomalies tolérées

Aucune de ces lignes n'enfreint les trois règles de rejet : elles restent dans les indicateurs.

| Anomalie | Volume | Justification de la tolérance |
|---|---|---|
| Couple adhérent / cours répété | 362 couples, 724 réservations (tous statuts) | Aucune règle n'interdit de réserver deux fois le même cours (plusieurs places possibles). La clé reste `id_reservation` (contre-exemple N2 de L3). Au niveau personne, en confirmé : 308 réservations en plus des couples distincts. |
| Réservation antérieure à l'inscription (comparaison des jours) | 162 réservations de 130 adhérents, dont 148 confirmées | Impossible de savoir laquelle des deux dates est fausse ; les rejeter changerait le chiffre d'affaires sans règle qui le demande. |
| Dates futures | 348 réservations du CSV postérieures au 21/12/2026 (dernière : 06/01/2027) : 347 chargées, 1 rejetée pour date après le début | Les 347 précèdent le début de leur cours. « Futur » dépend de la date à laquelle on regarde : la référence retenue est le 21/12/2026. |
| Groupe portant plusieurs numéros d'adhérent | 6 groupes, 18 réservations | Dans les 6 cas, les 2 numéros d'adhérent sont les deux fiches **d'une même personne** (doublons ci-dessus). Aucun groupe ne mélange des personnes différentes. La dépendance `id_groupe` → `id_personne` tient (0 groupe avec plus d'une personne) ; `id_groupe` → `id_adherent` est fausse (contre-exemple N1 de L3) à cause de ces doublons. |
| Cours sur-réservés | 38 cours (contrôle C7) | Données d'origine conservées ; `pkg_reservation` refuse seulement d'y ajouter des places. |

## Requêtes de vérification

Compte `club`, après `./run_all.sh` (les tables `ext_*` lisent les CSV).

```sql
-- doublons et e-mails absents
SELECT nb, COUNT(*) FROM (SELECT id_personne, COUNT(*) nb FROM adherent GROUP BY id_personne) GROUP BY nb;
SELECT COUNT(*) FROM (SELECT a.id_personne FROM adherent a
  JOIN ext_adherents e ON TO_NUMBER(e.id_adherent) = a.id_adherent
  GROUP BY a.id_personne HAVING COUNT(DISTINCT e.nom || '|' || e.prenom || '|' || e.telephone) > 1);
SELECT COUNT(*) FROM ext_adherents WHERE TRIM(email) IS NULL;

-- rejets
SELECT motif_rejet, COUNT(*), COUNT(DISTINCT id_cours), MIN(montant), MAX(montant),
       COUNT(CASE WHEN statut = 'CONFIRMEE' THEN 1 END)
FROM rejet_reservation GROUP BY motif_rejet;

-- couples repetes
SELECT COUNT(*), SUM(nb) FROM (SELECT COUNT(*) nb FROM reservation
  GROUP BY id_adherent, id_cours HAVING COUNT(*) > 1);
SELECT SUM(nb - 1) FROM (SELECT COUNT(*) nb FROM reservation r
  JOIN adherent a ON a.id_adherent = r.id_adherent
  WHERE r.statut = 'CONFIRMEE' GROUP BY a.id_personne, r.id_cours);

-- avant l'inscription
SELECT COUNT(*), COUNT(DISTINCT r.id_adherent), COUNT(CASE WHEN r.statut = 'CONFIRMEE' THEN 1 END)
FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
WHERE TRUNC(r.date_reservation) < a.date_inscription;

-- dates posterieures au 21/12/2026 : 348 lignes (347 valides + 1 rejetee)
SELECT COUNT(*) FROM ext_reservations WHERE SUBSTR(date_reservation, 1, 10) > '2026-12-21';
SELECT NVL(j.motif_rejet, 'valide'), COUNT(*), MAX(e.date_reservation)
FROM ext_reservations e
LEFT JOIN rejet_reservation j ON j.id_reservation = TO_NUMBER(e.id_reservation)
WHERE SUBSTR(e.date_reservation, 1, 10) > '2026-12-21'
GROUP BY NVL(j.motif_rejet, 'valide');

-- id_groupe -> id_personne : 0 groupe avec plus d'une personne
SELECT COUNT(*) FROM (
  SELECT r.id_groupe FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
  WHERE r.id_groupe IS NOT NULL GROUP BY r.id_groupe HAVING COUNT(DISTINCT a.id_personne) > 1);

-- groupes a plusieurs adherents
SELECT r.id_groupe, COUNT(*), COUNT(DISTINCT r.id_adherent), COUNT(DISTINCT a.id_personne)
FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
WHERE r.id_groupe IS NOT NULL
GROUP BY r.id_groupe HAVING COUNT(DISTINCT r.id_adherent) > 1;
```
