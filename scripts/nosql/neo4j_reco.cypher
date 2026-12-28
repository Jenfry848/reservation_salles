// Parametre $p = id_personne. Meme definition que sql_reco.sql.
MATCH (moi:Adherent {id_personne: $p})-[:A_RESERVE]->(:Cours)<-[:A_RESERVE]-(voisin:Adherent)
WITH DISTINCT moi, voisin
MATCH (voisin)-[:A_RESERVE]->(c:Cours)
WHERE NOT EXISTS { (moi)-[:A_RESERVE]->(c) }
RETURN c.id_cours AS id_cours, count(DISTINCT voisin) AS score
ORDER BY score DESC, id_cours
LIMIT 10;
