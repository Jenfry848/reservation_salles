-- Comptes Oracle a comparer au graphe.
SET LINESIZE 150 PAGESIZE 100 FEEDBACK OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE
SELECT COUNT(*) AS resa_confirmees, COUNT(DISTINCT a.id_personne) AS personnes,
       COUNT(DISTINCT r.id_cours) AS cours, COUNT(DISTINCT a.id_personne || '-' || r.id_cours) AS couples
FROM reservation r JOIN adherent a ON a.id_adherent = r.id_adherent
WHERE r.statut = 'CONFIRMEE';
SELECT (SELECT COUNT(*) FROM personne) AS personnes_total, (SELECT COUNT(*) FROM adherent) AS fiches,
       (SELECT COUNT(*) FROM cours) AS cours_total FROM dual;
