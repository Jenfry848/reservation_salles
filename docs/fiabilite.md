# L4 - Fiabilité des réservations

Scripts : `scripts/sql/06_triggers_package.sql` (objets), `07_tests_fiabilite.sql` (tests T1 à T5), `08_concurrence_*.sql` (démonstration à deux sessions, manuelle). Les sorties réelles sont dans `JOURNAL.md`.

## 1. Objets

| Objet | Rôle |
|---|---|
| `seq_reservation` | Numéros des nouvelles réservations, à partir de 1000000 (les CSV s'arrêtent avant). |
| `journal_audit_reservation` | Une ligne par INSERT, UPDATE ou DELETE sur `RESERVATION` : date, utilisateur, opération, identifiants, anciens et nouveaux statut, montant, nombre de places. |
| `trg_resa_audit` | AFTER INSERT/UPDATE/DELETE, par ligne : écrit dans le journal. |
| `trg_resa_controle` | BEFORE INSERT/UPDATE, par ligne : refuse une date postérieure au début du cours (ORA-20001) et un montant différent de `prix_unitaire × nb_places` (ORA-20002). |
| `t_liste_cours` | Liste de numéros de cours. |
| `pkg_reservation` | `places_restantes` et `reserver_groupe`. |
| `p_reserver_sans_verrou` | Version volontairement fausse, pour montrer l'anomalie. |

L'audit fait partie de la transaction : une opération annulée par ROLLBACK ne laisse pas de trace. Le journal décrit ce qui a réellement modifié la base, pas les tentatives refusées.

## 2. Le package

`places_restantes(id_cours)` rend la capacité moins les places confirmées. Le résultat est négatif pour les 38 cours sur-réservés des données chargées.

`reserver_groupe(id_groupe, id_adherent, cours, nb_places, date)` réserve tous les cours de la liste, ou aucun :

1. `SAVEPOINT` en première instruction ;
2. contrôle de la liste et du nombre de places, puis création du groupe ;
3. pour chaque cours, par numéro croissant : `SELECT ... FOR UPDATE` sur la ligne du cours, contrôle de la date et de la capacité, insertion ;
4. au moindre échec : `ROLLBACK TO` le savepoint puis `RAISE`. La ligne de groupe, les réservations et l'audit de l'appel disparaissent ; le travail antérieur de l'appelant est conservé.

Le `COMMIT` est laissé à l'appelant. Les verrous sur les cours sont tenus jusqu'à ce `COMMIT` (ou `ROLLBACK`) : il ne faut pas le retarder.

| Code | Cas |
|---|---|
| -20010 | liste de cours vide |
| -20011 | cours complet |
| -20012 | cours inexistant |
| -20013 | cours commencé à la date de réservation |
| -20014 | groupe déjà utilisé |
| -20015 | nombre de places invalide (nul, négatif ou non entier) |

Choix : un cours cité deux fois dans la liste donne une seule réservation. Le traitement par numéro croissant fait que deux appels verrouillent les cours communs dans le même ordre, ce qui évite qu'ils s'interbloquent.

Exemple :

```sql
BEGIN
    pkg_reservation.reserver_groupe('G-EXEMPLE', 1, t_liste_cours(101, 102), 1, DATE '2025-01-01');
    COMMIT;
END;
/
```

## 3. L'anomalie : la dernière place vendue deux fois

`p_reserver_sans_verrou` lit le nombre de places prises, puis insère si la capacité le permet. Avec un cours de capacité 1 :

| Temps | Session A | Session B |
|---|---|---|
| t0 | lit : 0 place prise | |
| t0 + 4 s | (attend) | lit : 0 place prise |
| t0 + 15 s | insère, COMMIT | (attend) |
| t0 + 19 s | | insère, COMMIT |

Résultat mesuré : 2 places confirmées pour une capacité de 1.

Pourquoi Oracle ne l'empêche pas :

- **READ COMMITTED** (niveau par défaut) : chaque requête voit les données validées au moment où elle démarre. B ne voit pas l'insertion de A, qui n'existe pas encore ou n'est pas validée.
- **Lecture puis écriture** : la décision repose sur une lecture qui n'est plus vraie au moment de l'insertion. Rien ne protège l'intervalle entre les deux. La pause élargit cet intervalle pour le rendre visible ; sans elle il est plus court, mais il existe toujours.
- **La règle porte sur un ensemble de lignes** : « la somme des places d'un cours ne dépasse pas sa capacité ». Une contrainte CHECK ne voit qu'une ligne. Les deux sessions insèrent des lignes différentes, il n'y a donc aucun conflit d'écriture à détecter.

## 4. La correction : verrou sur la ligne du cours

`reserver_groupe` commence par `SELECT ... FOR UPDATE` sur la ligne de `COURS`. Cette ligne sert de point de passage unique à toutes les réservations du cours :

- A verrouille le cours, compte 0, insère ;
- B demande le même verrou et **attend** (`enq: TX - row lock contention` dans `v$session`) ;
- A fait `COMMIT` : le verrou est libéré ;
- B obtient le verrou, puis compte les places avec une nouvelle requête, qui voit la réservation validée de A : **ORA-20011**.

L'ordre compte : verrouiller d'abord, compter ensuite. Les réservations de cours différents ne se gênent pas.

## 5. Jouer la démonstration

Le mode d'emploi complet est en tête de chaque fichier 08. Ordre : `prepare`, `anomalie` dans deux terminaux (le second dans les 15 secondes), `nettoyage`, puis `prepare`, `correction` dans deux terminaux, `nettoyage`.

## 6. Limites

- La capacité n'est garantie que pour les écritures qui passent par `pkg_reservation`. Un INSERT direct, ou un UPDATE qui repasse une réservation à `CONFIRMEE` ou augmente `nb_places`, n'est pas contrôlé sur ce point.
- La correction suppose le niveau READ COMMITTED. En SERIALIZABLE, la seconde session ne verrait pas la réservation validée après le début de sa transaction.
- Les triggers contrôlent les écritures sur `RESERVATION`, pas une modification ultérieure de la date ou du prix d'un cours.
- Les 38 cours sur-réservés viennent des données d'origine : ils sont conservés, et le package refuse seulement d'y ajouter des places.
- Relancer `06` seul recrée le journal vide et la séquence à 1000000 : si des réservations du package ont été validées entre-temps, les numéros entreraient en conflit. `./run_all.sh` recrée aussi les tables et n'est pas concerné.
- `p_reserver_sans_verrou` reste dans le schéma pour la démonstration ; une application ne doit pas l'appeler.
