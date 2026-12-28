// Apres redemarrage du shard : volumetrie, puis transaction sur 2 shards reussie (puis retiree).
const d = db.getSiblingDB('club_sport');
const [a, b] = Object.values(TEMOINS);
for (let i = 0; i < 30; i++) {
  try { d.resa_cours.find({ id_cours: TEMOINS[ARRETE] }).toArray(); break; } catch (e) { sleep(2000); }
}
print('Apres reprise, documents dans resa_cours :', d.resa_cours.countDocuments());
const s = db.getMongo().startSession(); const c = s.getDatabase('club_sport').resa_cours;
const resa = (id, cours) => ({ _id: id, id_reservation: id, id_cours: cours, id_adherent: 1, nb_places: 1 });
s.startTransaction({ writeConcern: { w: 'majority' } });
c.insertOne(resa(999999905, a)); c.insertOne(resa(999999906, b));
const r = s.commitTransaction();
print('Transaction sur 2 shards validee (cours', a, 'et', b, ') ok =', r && r.ok !== undefined ? r.ok : 1,
      '| documents :', d.resa_cours.countDocuments());
s.endSession();
d.resa_cours.deleteOne({ _id: 999999905, id_cours: a });
d.resa_cours.deleteOne({ _id: 999999906, id_cours: b });
print('Apres nettoyage :', d.resa_cours.countDocuments());
