// Joue la panne : TEMOINS (cours par shard) et ARRETE (shard stoppe) sont passes par --eval.
const d = db.getSiblingDB('club_sport');
const sain = Object.keys(TEMOINS).find(s => s !== ARRETE);
const coursSain = TEMOINS[sain], coursHS = TEMOINS[ARRETE];
print('Shard arrete :', ARRETE, '| shard primaire de la base :',
      db.getSiblingDB('config').databases.findOne({ _id: 'club_sport' }).primary,
      '| cours temoin sain', coursSain, '(' + sain + ') | cours temoin indisponible', coursHS);
function essayer(titre, f) {
  const t0 = Date.now();
  try { const r = f(); print('\n[' + titre + '] OK :', r, '(' + (Date.now() - t0) + ' ms)'); }
  catch (e) { print('\n[' + titre + '] ERREUR ' + (e.codeName || e.name) + ' (' + e.code + ') : ' + e.message,
                    '(' + (Date.now() - t0) + ' ms)'); }
}
const resa = (id, cours, salle) => ({ _id: id, id_reservation: id, id_adherent: 1, id_cours: cours,
  id_salle: salle, date_reservation: ISODate('2026-01-11'), nb_places: 1, montant: 0, statut: 'CONFIRMEE' });

essayer('lecture ciblee, shard sain', () => d.resa_cours.find({ id_cours: coursSain }).toArray().length + ' documents');
essayer('lecture ciblee, shard arrete', () => d.resa_cours.find({ id_cours: coursHS }).toArray().length + ' documents');
essayer('lecture diffusee', () => d.resa_cours.find({ id_adherent: 1 }).toArray().length + ' documents');
essayer('lecture diffusee avec allowPartialResults', () =>
  d.resa_cours.find({}, { _id: 1 }).allowPartialResults().batchSize(20000).itcount() + ' documents sur 364516');
essayer('requete par site, cle id_cours', () => d.resa_cours.countDocuments({ id_salle: 2 }) + ' documents');
[2, 3, 4].forEach(s => essayer('requete par site, cle id_salle, salle ' + s,
  () => d.resa_salle.countDocuments({ id_salle: s }) + ' documents'));
essayer('ecriture, shard sain', () => {
  d.resa_cours.insertOne(resa(999999901, coursSain, 4)); d.resa_cours.deleteOne({ _id: 999999901, id_cours: coursSain });
  return 'inseree puis retiree'; });
essayer('ecriture, shard arrete', () => d.resa_cours.insertOne(resa(999999902, coursHS, 4)).insertedId);
essayer('transaction sur 2 shards dont un arrete', () => {
  const s = db.getMongo().startSession(); const c = s.getDatabase('club_sport').resa_cours;
  try {
    s.startTransaction();
    c.insertOne(resa(999999903, coursSain, 4));
    c.insertOne(resa(999999904, coursHS, 4));
    s.commitTransaction(); return 'validee';
  } catch (e) { try { s.abortTransaction(); } catch (ignore) {} throw e; }
  finally { s.endSession(); }
});
essayer('reste de la transaction sur le shard sain', () =>
  d.resa_cours.countDocuments({ id_cours: coursSain, _id: 999999903 }) + ' document');
