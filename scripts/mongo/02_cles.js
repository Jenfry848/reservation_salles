// Compare quatre cles de sharding sur les memes 364516 reservations.
load('/tmp/mongo_club/00_fonctions.js');
sh.enableSharding('club_sport');
function preparer(nom, cle) {
  d.getCollection(nom).drop();
  sh.shardCollection('club_sport.' + nom, cle);
  print('\n================ ' + nom + ' : cle ' + JSON.stringify(cle) + ' ================');
  copier(nom);
}

preparer('resa_salle', { id_salle: 1 });
attendreEquilibre('club_sport.resa_salle');
print('--- A1. tel quel (reglages par defaut)'); mesurer('resa_salle');
print('--- A2. taille de plage abaissee a 1 Mo pour forcer le balanceur');
printjson(db.adminCommand({ configureCollectionBalancing: 'club_sport.resa_salle', chunkSize: 1 }).ok);
sleep(20000); attendreEquilibre('club_sport.resa_salle'); mesurer('resa_salle');
print('--- A3. decoupage manuel aux trois valeurs et un chunk par shard (le maximum possible)');
db.adminCommand({ configureCollectionBalancing: 'club_sport.resa_salle', chunkSize: 128 });
const uuidA = cfg.collections.findOne({ _id: 'club_sport.resa_salle' }).uuid;
[3, 4].forEach(v => { try { sh.splitAt('club_sport.resa_salle', { id_salle: v }); }
                     catch (e) { print('split', v, ':', e.message); } });
[[2, 'shard1-rs'], [3, 'shard2-rs'], [4, 'shard3-rs']].forEach(([v, s]) => {
  try { sh.moveChunk('club_sport.resa_salle', { id_salle: v }, s); }
  catch (e) { print('moveChunk', v, ':', e.message); } });
mesurer('resa_salle');
print('--- A4. peut-on decouper le chunk de la salle 4 ?');
try { sh.splitFind('club_sport.resa_salle', { id_salle: 4 }); print('decoupe acceptee'); }
catch (e) { print('refus :', e.message); }
ciblage('resa_salle');

preparer('resa_cours', { id_cours: 'hashed' });
attendreEquilibre('club_sport.resa_cours'); mesurer('resa_cours'); ciblage('resa_cours');

preparer('resa_adherent', { id_adherent: 'hashed' });
attendreEquilibre('club_sport.resa_adherent'); mesurer('resa_adherent'); ciblage('resa_adherent');

preparer('resa_salle_cours', { id_salle: 1, id_cours: 1 });
attendreEquilibre('club_sport.resa_salle_cours');
print('--- D1. tel quel'); mesurer('resa_salle_cours');
// coupure a la mediane des reservations de la salle 4 (la plus chargee)
const nb4 = d.resa_source.countDocuments({ id_salle: 4 });
const med = d.resa_source.find({ id_salle: 4 }).sort({ id_cours: 1 }).allowDiskUse()
             .skip(Math.floor(nb4 / 2)).limit(1).next().id_cours;
print('--- D2. coupures aux sites et a id_cours =', med, 'dans la salle 4 ; 4 chunks places a la main');
const ns = 'club_sport.resa_salle_cours';
[{ id_salle: 3, id_cours: MinKey() }, { id_salle: 4, id_cours: MinKey() }, { id_salle: 4, id_cours: med }]
  .forEach(m => sh.splitAt(ns, m));
[[{ id_salle: 2, id_cours: 1 }, 'shard1-rs'], [{ id_salle: 3, id_cours: 1 }, 'shard2-rs'],
 [{ id_salle: 4, id_cours: 1 }, 'shard3-rs'], [{ id_salle: 4, id_cours: med }, 'shard1-rs']]
  .forEach(([doc, s]) => { try { sh.moveChunk(ns, doc, s); } catch (e) { print('moveChunk :', e.message); } });
mesurer('resa_salle_cours'); ciblage('resa_salle_cours');
