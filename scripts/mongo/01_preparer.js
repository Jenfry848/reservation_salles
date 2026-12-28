// Construit club_sport.resa_source : reservations VALIDES (memes regles que 02_load_data.sql),
// enrichies de l'id_salle du cours (le "site"). Collections brutes importees par run_mongo.sh.
const d = db.getSiblingDB('club_sport');
d.cours_brut.createIndex({ id_cours: 1 }, { unique: true });
d.resa_brute.aggregate([
  { $lookup: { from: 'cours_brut', localField: 'id_cours', foreignField: 'id_cours', as: 'c' } },
  { $unwind: '$c' },                                                  // cours inexistant : ecarte
  { $match: { montant: { $gte: 0 },
              $expr: { $lte: ['$date_reservation', '$c.debut'] } } }, // montant et date invalides
  { $set: { id_salle: '$c.id_salle' } },
  { $unset: 'c' },
  { $out: 'resa_source' }
], { allowDiskUse: true });

const n = { brutes: d.resa_brute.countDocuments(), cours: d.cours_brut.countDocuments(),
            valides: d.resa_source.countDocuments() };
print('Lignes importees : reservations', n.brutes, '| cours', n.cours, '| reservations valides', n.valides);
if (n.valides !== 364516) throw new Error('volumetrie inattendue : ' + n.valides + ' au lieu de 364516');
print('Taille moyenne d un document (octets) :', d.resa_source.stats().avgObjSize);
const site = d.resa_source.aggregate([
  { $group: { _id: '$id_salle', total: { $sum: 1 },
      janvier_2026: { $sum: { $cond: [{ $and: [
        { $gte: ['$date_reservation', ISODate('2026-01-01')] },
        { $lt: ['$date_reservation', ISODate('2026-02-01')] }] }, 1, 0] } } } },
  { $sort: { _id: 1 } }]).toArray();
print('Reservations par salle (total, janvier 2026) :');
site.forEach(s => print('  salle', s._id, ':', s.total, '|', s.janvier_2026));
['id_salle', 'id_cours', 'id_adherent'].forEach(k => {
  const r = d.resa_source.aggregate([
    { $group: { _id: '$' + k, n: { $sum: 1 } } },
    { $group: { _id: null, valeurs: { $sum: 1 }, max: { $max: '$n' } } }]).toArray()[0];
  print('Cle', k, ':', r.valeurs, 'valeurs distinctes, au plus', r.max, 'documents par valeur');
});
