// Fonctions communes (chargees par load()).
const d = db.getSiblingDB('club_sport');
const cfg = db.getSiblingDB('config');
const JANVIER = { date_reservation: { $gte: ISODate('2026-01-01'), $lt: ISODate('2026-02-01') } };
const PIC = { date_reservation: { $gte: ISODate('2026-01-11'), $lt: ISODate('2026-01-12') } };

function attendreEquilibre(ns) {
  // le balanceur travaille en tache de fond : on attend qu'il se declare conforme deux fois
  let ok = 0;
  for (let i = 0; i < 90 && ok < 2; i++) {
    sleep(2000);
    ok = sh.balancerCollectionStatus(ns).balancerCompliant ? ok + 1 : 0;
  }
  print('Balanceur :', ok >= 2 ? 'conforme' : 'NON conforme apres 180 s',
        JSON.stringify(sh.balancerCollectionStatus(ns), ['balancerCompliant', 'firstComplianceViolation']));
}

// Documents par shard, lus dans le plan d'execution : les orphelins sont donc exclus
function parShard(nom, filtre) {
  const e = d.getCollection(nom).find(filtre).explain('executionStats').executionStats;
  const res = { 'shard1-rs': 0, 'shard2-rs': 0, 'shard3-rs': 0 };
  e.executionStages.shards.forEach(s => res[s.shardName] = s.nReturned);
  return res;
}

function mesurer(nom) {
  const ns = 'club_sport.' + nom;
  const uuid = cfg.collections.findOne({ _id: ns }).uuid;
  const chunks = cfg.chunks.aggregate([{ $match: { uuid: uuid } },
    { $group: { _id: '$shard', n: { $sum: 1 }, jumbo: { $sum: { $cond: ['$jumbo', 1, 0] } } } },
    { $sort: { _id: 1 } }]).toArray();
  const total = chunks.reduce((a, c) => a + c.n, 0);
  print('Chunks :', total, '->', chunks.map(c => c._id + '=' + c.n + (c.jumbo ? ' (jumbo ' + c.jumbo + ')' : '')).join(', '));
  [['tout', {}], ['janvier 2026', JANVIER], ['11/01/2026', PIC]].forEach(([lib, f]) => {
    const r = parShard(nom, f);
    const t = Object.values(r).reduce((a, b) => a + b, 0);
    print('  ' + lib.padEnd(14), Object.entries(r).map(([s, n]) =>
      s + '=' + n + ' (' + (100 * n / t).toFixed(1) + '%)').join('  '), '| total', t);
  });
}

// Combien de shards sont interroges par les requetes metier
function ciblage(nom) {
  const x = d.resa_source.findOne({ id_salle: 4 }, { _id: 0, id_cours: 1, id_adherent: 1 });
  [['par site (id_salle)', { id_salle: 4 }],
   ['par cours (id_cours)', { id_cours: x.id_cours }],
   ['par cours + site', { id_salle: 4, id_cours: x.id_cours }],
   ['par adherent (id_adherent)', { id_adherent: x.id_adherent }]].forEach(([lib, f]) => {
    const p = d.getCollection(nom).find(f).explain().queryPlanner.winningPlan;
    print('  ' + lib.padEnd(28), p.stage, '-', p.shards.length, 'shard(s)');
  });
}

function copier(nom) {
  d.resa_source.aggregate([{ $merge: { into: nom } }], { allowDiskUse: true });
}
