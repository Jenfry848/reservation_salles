MATCH (a:Adherent) RETURN 'Adherent' AS element, count(a) AS nombre
UNION ALL MATCH (c:Cours) RETURN 'Cours' AS element, count(c) AS nombre
UNION ALL MATCH (:Adherent)-[r:A_RESERVE]->(:Cours) RETURN 'A_RESERVE' AS element, count(r) AS nombre
UNION ALL MATCH (:Adherent)-[r:A_RESERVE]->(:Cours) RETURN 'somme des nb' AS element, sum(r.nb) AS nombre;
MATCH (n) UNWIND keys(n) AS propriete RETURN DISTINCT labels(n) AS noeud, propriete ORDER BY noeud, propriete;
