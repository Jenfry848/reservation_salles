#!/bin/bash
# Elasticsearch et Neo4j, lancement manuel. Prerequis : oracle-bdd demarre et run_all.sh passe.
# Usage : scripts/nosql/run_nosql.sh [es|es-panne|es-effacement|neo4j|neo4j-effacement|neo4j-panne|arreter|tout]
set -o pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$ICI/../.." && pwd)"
KIT_NOSQL="${KIT_NOSQL:-$REPO/../../../3-nosql}"
[ -f "$KIT_NOSQL/docker-compose.yml" ] || { echo "ERREUR : kit NoSQL introuvable ($KIT_NOSQL), definir KIT_NOSQL"; exit 1; }
ORACLE="${CONTENEUR:-oracle-bdd}"
BASE="club/club@localhost:${PORT_DANS_CONTENEUR:-1521}/FREEPDB1"
IMPORT="$KIT_NOSQL/../donnees/aeroports/club_g8"
mkdir -p "$REPO/logs"

erreur() { echo "ERREUR : $*"; exit 1; }
compose() { ( cd "$KIT_NOSQL" && docker compose "$@" ); }

oracle() {
  local sortie
  sortie=$(docker exec -i -e NLS_LANG=.AL32UTF8 "$ORACLE" sqlplus -S -L "$BASE") || { echo "$sortie"; return 1; }
  echo "$sortie"
  ! grep -qE "^(ORA|SP2)-|^ERROR" <<< "$sortie"
}

es() { local m="$1" c="$2"; shift 2
  docker exec -i elasticsearch curl -sS --fail-with-body -X "$m" "localhost:9200$c" -H 'Content-Type: application/json' "$@"; }

cypher() { docker exec -i neo4j cypher-shell --format "${FORMAT:-plain}" "$@"; }

demarrer_es() {
  compose --profile neo4j stop
  compose --profile elasticsearch up -d || erreur "demarrage elasticsearch"
  for i in $(seq 60); do es GET "/_cluster/health?wait_for_status=yellow&timeout=1s" >/dev/null 2>&1 && return; sleep 2; done
  erreur "elasticsearch ne repond pas"
}

demarrer_neo4j() {
  compose --profile elasticsearch stop
  compose --profile neo4j up -d || erreur "demarrage neo4j"
  for i in $(seq 90); do cypher "RETURN 1;" >/dev/null 2>&1 && return; sleep 2; done
  erreur "neo4j ne repond pas"
}

charger_es() {
  es DELETE "/cours?ignore_unavailable=true" >/dev/null || erreur "suppression de l'index"
  es PUT "/cours" --data-binary @- < "$ICI/es_index.json"; echo
  awk -f "$ICI/es_bulk.awk" "$REPO/data/salles.csv" "$REPO/data/cours.csv" \
    | es POST "/cours/_bulk?refresh=true&filter_path=errors,took" --data-binary @- > "$REPO/logs/nosql_es_bulk.log" \
    || erreur "chargement _bulk"
  cat "$REPO/logs/nosql_es_bulk.log"; echo
  grep -q '"errors":false' "$REPO/logs/nosql_es_bulk.log" || erreur "documents refuses par _bulk"
  es GET "/cours/_count"; echo
  es GET "/_cat/indices/cours?v&h=health,index,pri,rep,docs.count,store.size"
}

requetes_es() {
  for q in es_q1_faute es_q2_site_categorie es_q3_janvier; do
    echo "### $q"
    es GET "/cours/_search?pretty&request_cache=false" --data-binary @- < "$ICI/$q.json" || erreur "$q"
    printf 'took des 5 executions suivantes (ms) :'
    for i in 1 2 3 4 5; do
      printf ' %s' "$(es GET '/cours/_search?request_cache=false&filter_path=took' --data-binary @- < "$ICI/$q.json" | tr -dc 0-9)"
    done
    echo
  done
}

recherche() {
  demarrer_es
  charger_es | tee "$REPO/logs/nosql_es_charger.log" || exit 1
  requetes_es | tee "$REPO/logs/nosql_es_requetes.log" || exit 1
  oracle < "$ICI/sql_recherche.sql" | tee "$REPO/logs/nosql_sql_recherche.log" || erreur "SQL de recherche"
}

panne_es() {
  demarrer_es
  local doc='{"id_cours":999999,"libelle":"Cours temoin","categorie":"yoga","site":"Lyon","debut":"2026-01-15 10:00:00","jour":"jeudi","duree_minutes":60,"capacite":1,"prix_unitaire":1}'
  local q='/cours/_search?q=id_cours:999999&filter_path=hits.total.value'
  es PUT "/cours/_settings" -d '{"index":{"refresh_interval":"30s"}}'; echo
  es PUT "/cours/_doc/999999" -d "$doc"; echo
  echo "GET par id juste apres l'ecriture :"; es GET "/cours/_doc/999999?filter_path=found"; echo
  echo "recherche juste apres l'ecriture :"; es GET "$q"; echo
  es POST "/cours/_refresh?filter_path=_shards.successful"; echo
  echo "recherche apres _refresh :"; es GET "$q"; echo
  es DELETE "/cours/_doc/999999?refresh=true&filter_path=result"; echo
  es PUT "/cours/_settings" -d '{"index":{"refresh_interval":null}}'; echo
  echo "--- arret du noeud"; compose --profile elasticsearch stop
  es GET "/cours/_count" 2>&1; echo
  local t0=$SECONDS; demarrer_es
  es GET "/_cluster/health/cours?wait_for_status=green&timeout=60s&filter_path=status"; echo
  echo "redemarrage et index disponible : $((SECONDS - t0)) s"; es GET "/cours/_count"; echo
}

# RGPD : on verifie qu'aucune donnee d'adherent n'est dans l'index
effacement_es() {
  demarrer_es
  echo "champs de l'index :"
  es GET "/cours/_mapping?filter_path=cours.mappings.properties.*.type&pretty"
  echo "documents contenant une adresse example.org, un nom ou un id d'adherent :"
  es GET "/cours/_count" -d '{"query":{"query_string":{"query":"example.org OR Lefebvre","lenient":true}}}'; echo
  es GET "/cours/_count" -d '{"query":{"bool":{"should":[{"exists":{"field":"id_adherent"}},{"exists":{"field":"id_personne"}},{"exists":{"field":"email"}}]}}}'; echo
}

charger_neo4j() {
  mkdir -p "$IMPORT" || erreur "creation de $IMPORT"
  trap 'rm -rf "$IMPORT"' EXIT
  oracle < "$ICI/export_cours.sql" | sed '/^$/d' > "$IMPORT/cours.csv" || erreur "export des cours"
  oracle < "$ICI/export_reservations.sql" | sed '/^$/d' > "$IMPORT/reservations.csv" || erreur "export des reservations"
  wc -l "$IMPORT"/*.csv | sed "s|$IMPORT/||"
  local t0=$SECONDS
  cypher < "$ICI/neo4j_charger.cypher" || erreur "chargement neo4j"
  echo "chargement neo4j : $((SECONDS - t0)) s"
  rm -rf "$IMPORT"; trap - EXIT
  cypher < "$ICI/neo4j_comptes.cypher" || erreur "comptes neo4j"
  oracle < "$ICI/comptes_oracle.sql" || erreur "comptes oracle"
}

# personne ayant le nombre median de cours confirmes, puis celle qui en a le plus
personnes_temoins() {
  oracle <<'SQL' | grep -E '^ *[0-9]+ *$' | tr -d ' '
SET HEADING OFF FEEDBACK OFF PAGESIZE 0
WITH d AS (SELECT a.id_personne, COUNT(DISTINCT r.id_cours) AS n FROM reservation r
           JOIN adherent a ON a.id_adherent = r.id_adherent WHERE r.statut = 'CONFIRMEE' GROUP BY a.id_personne),
     o AS (SELECT id_personne, ROW_NUMBER() OVER (ORDER BY n, id_personne) AS rg, COUNT(*) OVER () AS total FROM d)
SELECT id_personne FROM o WHERE rg = CEIL(total / 2)
UNION ALL
SELECT id_personne FROM (SELECT id_personne FROM d ORDER BY n DESC, id_personne FETCH FIRST 1 ROW ONLY);
SQL
}

reco() {
  local temoins; temoins=$(personnes_temoins) || erreur "choix des personnes temoins"
  [ -n "$temoins" ] || erreur "aucune personne temoin"
  for p in $temoins; do
    echo "### Cypher, personne $p"
    cypher -P "p => $p" "MATCH (moi:Adherent {id_personne: \$p})-[:A_RESERVE]->(c) OPTIONAL MATCH (c)<-[:A_RESERVE]-(v) WHERE v <> moi RETURN count(DISTINCT c) AS cours_reserves, count(DISTINCT v) AS voisins;" || erreur "profil de la personne"
    for i in 1 2 3 4 5; do
      FORMAT=verbose cypher -P "p => $p" < "$ICI/neo4j_reco.cypher" > "$REPO/logs/nosql_neo4j_reco_$p.log" || erreur "recommandation cypher"
      grep -E "ready to start|results consumed" "$REPO/logs/nosql_neo4j_reco_$p.log" | tr '\n' ' '; echo
    done
    cat "$REPO/logs/nosql_neo4j_reco_$p.log"
    { echo "PROFILE"; grep -v '^//' "$ICI/neo4j_reco.cypher"; } | FORMAT=verbose cypher -P "p => $p" | grep -E "DbHits|\"PROFILE\""
    for i in 1 2 3 4 5; do
      { echo "DEFINE p = $p"; cat "$ICI/sql_reco.sql"; } | oracle > "$REPO/logs/nosql_sql_reco_$p.log" || erreur "recommandation SQL"
      grep -E "^\| +0 \|" "$REPO/logs/nosql_sql_reco_$p.log"
    done
    echo "temps SQL sans collecte de statistiques (5 executions, meme session) :"
    { echo "DEFINE p = $p"; echo "SET FEEDBACK OFF VERIFY OFF HEADING OFF PAGESIZE 0 TERMOUT ON TIMING ON"
      for i in 1 2 3 4 5; do sed -n '/^WITH /,/^FETCH FIRST/p' "$ICI/sql_reco.sql"; done
    } | oracle | grep Elapsed || erreur "chronometrage SQL"
    cat "$REPO/logs/nosql_sql_reco_$p.log"
  done
}

recommandation() {
  demarrer_neo4j
  charger_neo4j | tee "$REPO/logs/nosql_neo4j_charger.log" || exit 1
  reco | tee "$REPO/logs/nosql_reco.log" || exit 1
}

effacement_neo4j() {
  demarrer_neo4j
  local p="${1:-$(personnes_temoins | head -1)}"
  echo "avant, personne $p :"
  cypher -P "p => $p" "OPTIONAL MATCH (a:Adherent {id_personne: \$p}) OPTIONAL MATCH (a)-[r:A_RESERVE]->() RETURN count(DISTINCT a) AS noeuds, count(r) AS relations;"
  cypher -P "p => $p" --format verbose "MATCH (a:Adherent {id_personne: \$p}) DETACH DELETE a;" || erreur "effacement"
  echo "apres :"
  cypher -P "p => $p" "OPTIONAL MATCH (a:Adherent {id_personne: \$p}) RETURN count(a) AS noeuds;"
  cypher < "$ICI/neo4j_comptes.cypher"
}

panne_neo4j() {
  demarrer_neo4j
  echo "--- doublon refuse"
  cypher "MATCH (a:Adherent) WITH a LIMIT 1 CREATE (:Adherent {id_personne: a.id_personne});" 2>&1
  echo "--- arret de l'instance"; compose --profile neo4j stop
  cypher "MATCH (a:Adherent) RETURN count(a);" 2>&1
  local t0=$SECONDS; demarrer_neo4j
  echo "redemarrage : $((SECONDS - t0)) s"
  cypher "MATCH (a:Adherent) RETURN count(a) AS adherents;"
}

case "${1:-tout}" in
  es) recherche ;;
  es-panne) panne_es | tee "$REPO/logs/nosql_es_panne.log" ;;
  es-effacement) effacement_es | tee "$REPO/logs/nosql_es_effacement.log" ;;
  neo4j) recommandation ;;
  neo4j-effacement) effacement_neo4j "$2" | tee "$REPO/logs/nosql_neo4j_effacement.log" ;;
  neo4j-panne) panne_neo4j | tee "$REPO/logs/nosql_neo4j_panne.log" ;;
  arreter) compose --profile elasticsearch --profile neo4j stop ;;
  tout) recherche; panne_es | tee "$REPO/logs/nosql_es_panne.log"; effacement_es | tee "$REPO/logs/nosql_es_effacement.log"
        recommandation; panne_neo4j | tee "$REPO/logs/nosql_neo4j_panne.log"; compose --profile neo4j stop ;;
  *) echo "Usage : $0 [es|es-panne|es-effacement|neo4j|neo4j-effacement|neo4j-panne|arreter|tout]"; exit 1 ;;
esac
