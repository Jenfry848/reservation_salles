# salles.csv puis cours.csv -> corps NDJSON de l'API _bulk (_id = id_cours, rejouable).
# Le champ jour (lundi...dimanche) est calcule a partir de la date de debut (methode de Sakamoto).
BEGIN { FS = ","; split("0 3 2 5 0 3 5 1 4 6 2 4", t, " ")
        split("dimanche lundi mardi mercredi jeudi vendredi samedi", nom, " ") }
{ sub(/\r$/, "") }
FNR == 1 { next }
NR == FNR { ville[$1] = $3; next }
{
  a = substr($5, 1, 4) + 0; m = substr($5, 6, 2) + 0; j = substr($5, 9, 2) + 0
  if (m < 3) a--
  s = (a + int(a/4) - int(a/100) + int(a/400) + t[m] + j) % 7
  printf "{\"index\":{\"_id\":\"%d\"}}\n", $1
  printf "{\"id_cours\":%d,\"libelle\":\"%s\",\"categorie\":\"%s\",\"site\":\"%s\",\"debut\":\"%s\",\"jour\":\"%s\",\"duree_minutes\":%d,\"capacite\":%d,\"prix_unitaire\":%s}\n", \
    $1, $2, $3, ville[$4], $5, nom[s+1], $6, $7, $8
}
