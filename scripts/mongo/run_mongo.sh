#!/bin/bash
# MongoDB sharde sur le cluster du kit, lancement manuel. Ne supprime que la base club_sport.
# Usage : scripts/mongo/run_mongo.sh [demarrer|charger|cles|explain|panne|tout]
set -o pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$ICI/../.." && pwd)"
KIT_MONGO="${KIT_MONGO:-$REPO/../../../2-mongodb-cluster}"
[ -f "$KIT_MONGO/docker-compose.yml" ] || { echo "ERREUR : kit MongoDB introuvable ($KIT_MONGO), definir KIT_MONGO"; exit 1; }
mkdir -p "$REPO/logs"

demarrer() {
  ( cd "$KIT_MONGO" && docker compose up -d && docker compose run --rm init ) || exit 1
}

copier_scripts() {
  docker exec mongos rm -rf /tmp/mongo_club
  docker cp "$ICI" mongos:/tmp/mongo_club || exit 1
}

jouer() {
  docker exec mongos mongosh --quiet --file "/tmp/mongo_club/$1" 2>&1 | tee "$REPO/logs/$2.log" \
    || { echo "ERREUR dans $1"; exit 1; }
}

# importer <csv> <collection> <colonnes typees> : le CSV passe par l'entree standard, sans l'en-tete
importer() {
  tail -n +2 "$REPO/data/$1" | docker exec -i mongos mongoimport --quiet --db club_sport \
    --collection "$2" --drop --type csv --columnsHaveTypes --ignoreBlanks --fields "$3" \
    || { echo "ERREUR import $1"; exit 1; }
}

charger() {
  copier_scripts
  importer cours.csv cours_brut 'id_cours.int32(),libelle.string(),categorie.string(),id_salle.int32(),debut.date(2006-01-02 15:04:05),duree_minutes.int32(),capacite.int32(),prix_unitaire.double()'
  importer reservations.csv resa_brute 'id_reservation.int32(),id_adherent.int32(),id_cours.int32(),date_reservation.date(2006-01-02 15:04:05),nb_places.int32(),montant.double(),statut.string(),id_groupe.string()'
  jouer 01_preparer.js mongo_01_preparer
}

cles() { copier_scripts; jouer 02_cles.js mongo_02_cles; }
explain() { copier_scripts; jouer 03_explain.js mongo_03_explain; }

# Panne reelle : arret du conteneur d'un shard qui n'est PAS le shard primaire de la base, puis reprise.
panne() {
  copier_scripts
  primaire=$(docker exec mongos mongosh --quiet --eval "db.getSiblingDB('config').databases.findOne({_id:'club_sport'}).primary")
  arrete=shard2-rs; [ "$primaire" = shard2-rs ] && arrete=shard3-rs
  conteneur="${arrete%-rs}a"
  temoins=$(docker exec mongos mongosh --quiet --file /tmp/mongo_club/04_temoins.js)
  vars="const TEMOINS = $temoins, ARRETE = '$arrete';"
  trap 'docker start "$conteneur" >/dev/null' EXIT
  docker stop "$conteneur" >/dev/null || exit 1
  docker exec mongos mongosh --quiet --eval "$vars" --file /tmp/mongo_club/05_panne.js 2>&1 | tee "$REPO/logs/mongo_05_panne.log"
  docker start "$conteneur" >/dev/null || exit 1
  trap - EXIT
  docker exec mongos mongosh --quiet --eval "$vars" --file /tmp/mongo_club/06_reprise.js 2>&1 | tee "$REPO/logs/mongo_06_reprise.log"
}

case "${1:-tout}" in
  demarrer) demarrer ;;
  charger)  charger ;;
  cles)     cles ;;
  explain)  explain ;;
  panne)    panne ;;
  tout)     demarrer; charger; cles; explain; panne ;;
  *) echo "Usage : $0 [demarrer|charger|cles|explain|panne|tout]"; exit 1 ;;
esac
