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
