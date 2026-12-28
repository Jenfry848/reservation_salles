// Rejouable : vide le graphe du projet puis recharge les CSV deposes dans /donnees/club_g8.
MATCH (n) WHERE n:Adherent OR n:Cours CALL (n) { DETACH DELETE n } IN TRANSACTIONS OF 5000 ROWS;
CREATE CONSTRAINT adherent_id IF NOT EXISTS FOR (a:Adherent) REQUIRE a.id_personne IS UNIQUE;
CREATE CONSTRAINT cours_id IF NOT EXISTS FOR (c:Cours) REQUIRE c.id_cours IS UNIQUE;
LOAD CSV WITH HEADERS FROM 'file:///club_g8/cours.csv' AS l
CALL (l) {
  CREATE (:Cours {id_cours: toInteger(l.id_cours), libelle: l.libelle, categorie: l.categorie,
                  site: l.site, debut: localdatetime(l.debut)})
} IN TRANSACTIONS OF 10000 ROWS;
LOAD CSV WITH HEADERS FROM 'file:///club_g8/reservations.csv' AS l
CALL (l) {
  MERGE (:Adherent {id_personne: toInteger(l.id_personne)})
} IN TRANSACTIONS OF 10000 ROWS;
LOAD CSV WITH HEADERS FROM 'file:///club_g8/reservations.csv' AS l
CALL (l) {
  MATCH (a:Adherent {id_personne: toInteger(l.id_personne)})
  MATCH (c:Cours {id_cours: toInteger(l.id_cours)})
  CREATE (a)-[:A_RESERVE {nb: toInteger(l.nb)}]->(c)
} IN TRANSACTIONS OF 10000 ROWS;
CALL db.awaitIndexes(120);
