#!/bin/bash
# Lance tous les scripts Oracle dans l'ordre (les 08 sont manuels).
# Usage : ./run_all.sh [--sans-admin], variables DIR_CONTENEUR, CONTENEUR, PORT_DANS_CONTENEUR
set -o pipefail
cd "$(dirname "$0")" || exit 1
DIR_CONTENEUR="${DIR_CONTENEUR:-/scripts/projet-club-g8}"
SQL="$DIR_CONTENEUR/scripts/sql"
CONTENEUR="${CONTENEUR:-oracle-bdd}"
BASE="localhost:${PORT_DANS_CONTENEUR:-1521}/FREEPDB1"
mkdir -p logs

lancer() {
  echo "== $2.sql ($3)"
  docker exec "$CONTENEUR" sqlplus -S "$1@$BASE" @"$SQL/$2.sql" < /dev/null \
    | tee "logs/$2.log" || { echo "ERREUR dans $2"; exit 1; }
  grep -qE "^(ORA|SP2)-|^ERROR" "logs/$2.log" && { echo "ERREUR dans $2"; exit 1; }
}

[ "$1" != "--sans-admin" ] && lancer system/oracle 00_admin_system system

for f in 01_create_tables 02_create_rejets 02_load_data 03_controls_C1_C9 04_business_queries 05_normalisation 06_triggers_package 07_tests_fiabilite; do
  lancer club/club "$f" club
done
lancer system/oracle 09a_comptes_system system
lancer club/club 09_performance_securite club
# chaque requete mesuree par 09 doit avoir son plan d'execution reel
mesures=$(grep -c "^### MESURE" logs/09_performance_securite.log)
plans=$(grep -c "A-Rows" logs/09_performance_securite.log)
[ "$mesures" -gt 0 ] && [ "$plans" -eq "$mesures" ] \
  || { echo "ERREUR dans 09_performance_securite : $plans plan(s) pour $mesures mesure(s)"; exit 1; }

# L6, partie Oracle (la partie MongoDB se lance a la main : scripts/mongo/run_mongo.sh)
lancer system/oracle 10a_sites_system system
lancer club/club 10_distribution club
# 10b : la seule erreur brute acceptee est celle du COMMIT apres la session tuee
echo "== 10b_panne_site.sql (system)"
docker exec "$CONTENEUR" sqlplus -S "system/oracle@$BASE" @"$SQL/10b_panne_site.sql" < /dev/null \
  | tee logs/10b_panne_site.log || { echo "ERREUR dans 10b_panne_site"; exit 1; }
grep -qE "^ORA-0205[01]:" logs/10b_panne_site.log \
  && ! grep -E "^(ORA|SP2)-" logs/10b_panne_site.log | grep -qvE "^ORA-(02050|02051|02063|03150):" \
  && grep -q "ERREUR ATTENDUE sur le 2e site : ORA-28000" logs/10b_panne_site.log \
  && grep -q "ERREUR ATTENDUE, vue globale des reservations : ORA-28000" logs/10b_panne_site.log \
  || { echo "ERREUR dans 10b_panne_site : erreurs differentes de celles attendues"; exit 1; }
exit 0
