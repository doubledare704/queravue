// Seed for the sharded Mongo cluster fixture (mongo-sharded profile).
// Enables sharding on `queravue` and shards `queravue.events` across both shards.
function mustOK(res, label) {
  if (!res || res.ok !== 1) {
    throw new Error(label + ' failed: ' + JSON.stringify(res));
  }
}

const cfg = db.getSiblingDB('config');
cfg.settings.updateOne(
  { _id: 'chunksize' },
  { $set: { value: 1 } },
  { upsert: true }
);

const existingShards = new Set(
  db.adminCommand({ listShards: 1 }).shards.map((s) => s._id)
);
if (!existingShards.has('shard1RS')) {
  mustOK(sh.addShard('shard1RS/mongo-shard1:27018'), 'addShard shard1RS');
}
if (!existingShards.has('shard2RS')) {
  mustOK(sh.addShard('shard2RS/mongo-shard2:27018'), 'addShard shard2RS');
}

const qv = db.getSiblingDB('queravue');
qv.events.drop();

mustOK(db.adminCommand({ enableSharding: 'queravue' }), 'enableSharding');
mustOK(
  db.adminCommand({
    shardCollection: 'queravue.events',
    key: { tenant: 'hashed' },
    numInitialChunks: 4,
  }),
  'shardCollection'
);

const pad = 'x'.repeat(512);
const kinds = ['click', 'view', 'buy', 'scroll'];
const totalDocs = 10000;
const batchSize = 1000;
for (let start = 0; start < totalDocs; start += batchSize) {
  const batch = [];
  for (let i = start; i < start + batchSize; i++) {
    batch.push({
      tenant: i % 100,
      seq: i,
      kind: kinds[i % kinds.length],
      at: new Date(Date.UTC(2026, 0, 1, 0, 0, i % 3600)),
      payload: pad,
    });
  }
  qv.events.insertMany(batch, { ordered: false });
}
qv.events.createIndex({ kind: 1, at: -1 });

const collMeta = cfg.collections.findOne({ _id: 'queravue.events' });
if (!collMeta) {
  throw new Error('queravue.events missing from config.collections');
}
const chunkCounts = {};
cfg.chunks
  .aggregate([
    { $match: { uuid: collMeta.uuid } },
    { $group: { _id: '$shard', chunks: { $sum: 1 } } },
  ])
  .forEach((row) => {
    chunkCounts[row._id] = row.chunks;
  });

const stats = qv.events.stats();
const shardDocs = {};
for (const [shardName, shardStats] of Object.entries(stats.shards || {})) {
  shardDocs[shardName] = shardStats.count;
}

print('sharded seeded: total=' + qv.events.countDocuments() +
      ' chunks=' + JSON.stringify(chunkCounts) +
      ' docsPerShard=' + JSON.stringify(shardDocs));

const shardsWithChunks = Object.values(chunkCounts).filter((n) => n > 0).length;
const shardsWithDocs = Object.values(shardDocs).filter((n) => n > 0).length;
if (shardsWithChunks < 2 || shardsWithDocs < 2) {
  throw new Error(
    'expected chunks and docs on both shards, got chunks=' +
      JSON.stringify(chunkCounts) +
      ' docs=' +
      JSON.stringify(shardDocs)
  );
}
