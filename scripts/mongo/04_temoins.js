// Un cours par shard dans resa_cours, choisi avant la panne. Imprime un objet JSON.
const c = db.getSiblingDB('club_sport').resa_cours;
const t = {};
for (let id = 1; Object.keys(t).length < 3 && id < 1000; id++) {
  const p = c.find({ id_cours: id }).explain('executionStats');
  if (p.executionStats.nReturned > 0) t[p.queryPlanner.winningPlan.shards[0].shardName] = id;
}
print(JSON.stringify(t));
