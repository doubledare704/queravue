package main

import (
	"encoding/json"
	"fmt"
	"strings"
)

const (
	seedRows   = 100000
	pgService  = "postgres"
	pgSrcDB    = "qv_cmp_src"
	pgTgtDB    = "qv_cmp_tgt"
	mongoSrcDB = "qv_cmp_src"
	mongoTgtDB = "qv_cmp_tgt"

	divergeInserted = 500
	divergeDeleted  = 300
	divergeChanged  = 700
)

// expectation is what the app flow must report, recorded from the divergence script itself.
type expectation struct {
	SchemaChanges int `json:"schemaChanges"`
	OnlySource    int `json:"onlySource"`
	OnlyTarget    int `json:"onlyTarget"`
	Changed       int `json:"changed"`
}

func marshalExpectations(m map[string]expectation) string {
	b, _ := json.Marshal(m)
	return string(b)
}

func pgSeedSQL(canary string) string {
	return fmt.Sprintf(`
CREATE TABLE customers (id bigint PRIMARY KEY, name text NOT NULL, email text NOT NULL, country text NOT NULL, created_at timestamptz NOT NULL);
CREATE TABLE orders (id bigint PRIMARY KEY, customer_id bigint NOT NULL REFERENCES customers(id), status text NOT NULL, total numeric(12,2) NOT NULL, note text);
INSERT INTO customers SELECT g, CASE WHEN g %% 1000 = 0 THEN '%[1]s-' || g ELSE 'customer ' || g END, 'c' || g || '@example.test',
  (ARRAY['DE','FR','PL','UA','US'])[1 + g %% 5], timestamptz '2024-01-01 00:00:00+00' + g * interval '1 minute' FROM generate_series(1, %[2]d) g;
INSERT INTO orders SELECT g, 1 + (g * 7) %% %[2]d, 'open', (g %% 1000)::numeric / 10 + 5, NULL FROM generate_series(1, %[2]d) g;
CREATE INDEX orders_customer_idx ON orders (customer_id);
CREATE VIEW order_totals AS SELECT customer_id, sum(total) AS total FROM orders GROUP BY customer_id;
ANALYZE;
`, canary, seedRows)
}

const (
	pgSourceSchemaDivergence = `
ALTER TABLE customers ADD COLUMN tier text;
CREATE TABLE coupons (code text PRIMARY KEY, percent int NOT NULL);
CREATE INDEX orders_status_idx ON orders (status);
`
	pgTargetSchemaDivergence = `CREATE INDEX orders_total_idx ON orders (total);`
)

func pgSourceDataDivergence(canary string) string {
	return fmt.Sprintf(`
WITH r AS (INSERT INTO orders SELECT g, 1 + (g * 7) %% %[1]d, 'open', 1, NULL FROM generate_series(%[1]d + 1, %[1]d + %[2]d) g RETURNING 1) SELECT 'inserted', count(*) FROM r;
WITH r AS (DELETE FROM orders WHERE id <= %[3]d RETURNING 1) SELECT 'deleted', count(*) FROM r;
WITH r AS (UPDATE orders SET status = 'changed', note = '%[5]s' WHERE id > 1000 AND id <= 1000 + %[4]d RETURNING 1) SELECT 'changed', count(*) FROM r;
`, seedRows, divergeInserted, divergeDeleted, divergeChanged, canary)
}

const pgDataHashSQL = `SELECT md5(concat_ws('|',
 (SELECT md5(string_agg(row(id, name, email, country, created_at)::text, E'\n' ORDER BY id)) FROM customers),
 (SELECT md5(string_agg(row(id, customer_id, status, total, note)::text, E'\n' ORDER BY id)) FROM orders)))`

const pgFingerprintSQL = `SELECT md5(concat_ws('|',
 (SELECT string_agg(table_name || '.' || column_name || ':' || data_type, ',' ORDER BY table_name, ordinal_position) FROM information_schema.columns WHERE table_schema = 'public'),
 (SELECT string_agg(indexdef, ',' ORDER BY indexname) FROM pg_indexes WHERE schemaname = 'public'),
 (SELECT string_agg(conname::text || contype::text, ',' ORDER BY conname) FROM pg_constraint WHERE connamespace = 'public'::regnamespace),
 (` + pgDataHashSQL + `)))`

func (e *testEnv) pgHashes(db string) (data, fingerprint string) {
	return e.mustPsql(pgService, db, pgDataHashSQL), e.mustPsql(pgService, db, pgFingerprintSQL)
}

func mongoSeedJS(canary string) string {
	return fmt.Sprintf(`
db.dropDatabase();
const N = %[1]d, countries = ['DE','FR','PL','UA','US'];
for (let from = 1; from <= N; from += 10000) {
  const customers = [], orders = [];
  for (let id = from; id < from + 10000 && id <= N; id++) {
    customers.push({_id: id, name: id %% 1000 === 0 ? '%[2]s-' + id : 'customer ' + id, email: 'c' + id + '@example.test', country: countries[id %% 5], created_at: new Date(Date.UTC(2024, 0, 1) + id * 60000)});
    orders.push({_id: id, customer_id: 1 + (id * 7) %% N, status: 'open', total: NumberInt((id %% 1000) + 5)});
  }
  db.customers.insertMany(customers, {ordered: false});
  db.orders.insertMany(orders, {ordered: false});
}
db.orders.createIndex({customer_id: 1}, {name: 'orders_customer_idx'});
db.createView('order_totals', 'orders', [{$group: {_id: '$customer_id', total: {$sum: '$total'}}}]);
print('seeded');
`, seedRows, canary)
}

const (
	mongoSourceSchemaDivergence = `db.createCollection('coupons'); db.orders.createIndex({status: 1}, {name: 'orders_status_idx'}); print('ok');`
	mongoTargetSchemaDivergence = `db.orders.createIndex({total: 1}, {name: 'orders_total_idx'}); print('ok');`
)

func mongoSourceDataDivergence(canary string) string {
	return fmt.Sprintf(`
const N = %[1]d, docs = [];
for (let id = N + 1; id <= N + %[2]d; id++) docs.push({_id: id, customer_id: 1 + (id * 7) %% N, status: 'open', total: NumberInt(1)});
const inserted = db.orders.insertMany(docs).insertedIds ? docs.length : 0;
const deleted = db.orders.deleteMany({_id: {$lte: %[3]d}}).deletedCount;
const changed = db.orders.updateMany({_id: {$gt: 1000, $lte: 1000 + %[4]d}}, {$set: {status: 'changed', note: '%[5]s'}}).modifiedCount;
print(JSON.stringify({inserted, deleted, changed}));
`, seedRows, divergeInserted, divergeDeleted, divergeChanged, canary)
}

const mongoHashJS = `
const crypto = require('crypto');
const sortKeys = (v) => Array.isArray(v) ? v.map(sortKeys)
  : (v && typeof v === 'object' && !v._bsontype && !(v instanceof Date)) ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sortKeys(v[k])])) : v;
const canon = (v) => EJSON.stringify(sortKeys(v), {relaxed: false});
const dataHash = crypto.createHash('md5'), shape = crypto.createHash('md5');
for (const c of db.getCollectionInfos({name: {$not: /^system\./}}, {nameOnly: false}).sort((a, b) => a.name < b.name ? -1 : 1)) {
  shape.update(canon({name: c.name, type: c.type, options: c.options}) + '\n');
  if (c.type === 'view') continue;
  for (const ix of db.getCollection(c.name).getIndexes().sort((a, b) => a.name < b.name ? -1 : 1)) shape.update(canon({n: c.name, ix: ix.name, key: ix.key, unique: !!ix.unique}) + '\n');
  const cursor = db.getCollection(c.name).find().sort({_id: 1});
  while (cursor.hasNext()) dataHash.update(canon(cursor.next()) + '\n');
}
print(dataHash.digest('hex') + ' ' + shape.digest('hex'));
`

// mongoHashes returns the data hash and a shape+data fingerprint of one database.
func (e *testEnv) mongoHashes(db string) (data, fingerprint string) {
	parts := strings.Fields(e.mustMongo(db, mongoHashJS))
	if len(parts) != 2 {
		fail(fmt.Errorf("mongo hash output %q", parts))
	}
	return parts[0], parts[0] + parts[1]
}
