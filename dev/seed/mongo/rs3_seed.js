// Seed for the 3-member Mongo replica set fixture (mongo-rs3 profile).
// Idempotent: drops and recreates queravue.items.
const qv = db.getSiblingDB('queravue');
qv.dropDatabase();

const docs = [];
const categories = ['alpha', 'beta', 'gamma', 'delta'];
for (let i = 1; i <= 100; i++) {
  docs.push({
    _id: i,
    seq: i,
    category: categories[i % categories.length],
    label: 'rs3-item-' + i,
    createdAt: new Date(Date.UTC(2026, 0, 1, 0, 0, i)),
  });
}
qv.items.insertMany(docs);
qv.items.createIndex({ category: 1, seq: 1 });
print('rs3 seeded: items=' + qv.items.countDocuments());
