// Cle retenue (id_cours hache) : requete ciblee, requete diffusee, unicite, transaction sur 2 shards.
load('/tmp/mongo_club/00_fonctions.js');
const c = d.resa_cours;
const uneResa = d.resa_source.findOne({ id_salle: 4 });
function expliquer(titre, filtre) {
  const x = c.find(filtre).explain('executionStats');
  const p = x.queryPlanner.winningPlan, e = x.executionStats;
  print('\n--- ' + titre + ' : find(' + JSON.stringify(filtre) + ')');
  print('mergeur :', p.stage, '| shards interroges :', p.shards.length, '| documents rendus :', e.nReturned,
        '| documents examines :', e.totalDocsExamined, '| cles examinees :', e.totalKeysExamined);
  p.shards.forEach(s => {
    const etapes = [];
    let q = s.winningPlan.queryPlan || s.winningPlan;
    while (q) { etapes.push(q.stage + (q.indexName ? ' ' + q.indexName : '')); q = q.inputStage; }
    print('  ', s.shardName, ':', etapes.join(' <- '));
  });
}
expliquer('CIBLEE (avec la cle)', { id_cours: uneResa.id_cours });
expliquer('DIFFUSEE (sans la cle)', { id_adherent: uneResa.id_adherent });

print('\n--- unicite de id_reservation sur une collection shardee par id_cours');
try { c.createIndex({ id_reservation: 1 }, { unique: true }); print('index unique cree'); }
catch (e) { print('refus :', e.message); }
