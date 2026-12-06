package schemadiff

const pgSchema = `COALESCE(NULLIF($1, ''), current_schema())`

var postgresQueries = queries{
	takesSchema: true,
	columns: `SELECT c.relname, a.attname, a.attnum, format_type(a.atttypid, a.atttypmod), NOT a.attnotnull,
       pg_get_expr(d.adbin, d.adrelid), a.attidentity <> '',
       CASE WHEN a.attcollation <> t.typcollation THEN col.collname END,
       COALESCE((SELECT u.ord FROM pg_constraint pc
                 CROSS JOIN LATERAL unnest(pc.conkey) WITH ORDINALITY AS u(attnum, ord)
                 WHERE pc.conrelid = c.oid AND pc.contype = 'p' AND u.attnum = a.attnum), 0)
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped AND a.attgenerated = ''
JOIN pg_type t ON t.oid = a.atttypid
LEFT JOIN pg_collation col ON col.oid = a.attcollation
LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
WHERE n.nspname = ` + pgSchema + ` AND c.relkind IN ('r', 'p') AND NOT c.relispartition
ORDER BY c.relname, a.attnum`,
	indexes: `SELECT t.relname, ic.relname, ix.indisunique, am.amname, pg_get_expr(ix.indpred, ix.indrelid), k.ord, (ix.indoption[k.ord - 1] & 1) = 1,
       COALESCE(a.attname, pg_get_indexdef(ix.indexrelid, k.ord::int, true))
FROM pg_index ix
JOIN pg_class t ON t.oid = ix.indrelid
JOIN pg_class ic ON ic.oid = ix.indexrelid
JOIN pg_am am ON am.oid = ic.relam
JOIN pg_namespace n ON n.oid = t.relnamespace
CROSS JOIN LATERAL unnest(ix.indkey::int2[]) WITH ORDINALITY AS k(attnum, ord)
LEFT JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = k.attnum AND k.attnum > 0
WHERE n.nspname = ` + pgSchema + ` AND t.relkind IN ('r', 'p') AND NOT t.relispartition
  AND ix.indisvalid AND NOT ix.indisprimary AND k.ord <= ix.indnkeyatts
  AND NOT EXISTS (SELECT 1 FROM pg_constraint con WHERE con.conindid = ix.indexrelid AND con.contype IN ('p', 'u', 'x'))
ORDER BY t.relname, ic.relname, k.ord`,
	uniques: `SELECT cl.relname, con.conname, u.ord, a.attname
FROM pg_constraint con
JOIN pg_class cl ON cl.oid = con.conrelid
JOIN pg_namespace n ON n.oid = cl.relnamespace
CROSS JOIN LATERAL unnest(con.conkey) WITH ORDINALITY AS u(attnum, ord)
JOIN pg_attribute a ON a.attrelid = con.conrelid AND a.attnum = u.attnum
WHERE n.nspname = ` + pgSchema + ` AND con.contype = 'u' AND cl.relkind IN ('r', 'p') AND NOT cl.relispartition
ORDER BY cl.relname, con.conname, u.ord`,
	checks: `SELECT cl.relname, con.conname, pg_get_constraintdef(con.oid)
FROM pg_constraint con
JOIN pg_class cl ON cl.oid = con.conrelid
JOIN pg_namespace n ON n.oid = cl.relnamespace
WHERE n.nspname = ` + pgSchema + ` AND con.contype = 'c' AND cl.relkind IN ('r', 'p') AND NOT cl.relispartition
ORDER BY cl.relname, con.conname`,
	foreignKeys: `SELECT cl.relname, con.conname, u.ord, a.attname,
       CASE WHEN ref_ns.nspname = n.nspname THEN '' ELSE ref_ns.nspname END, ref_cl.relname, ra.attname,
       con.confdeltype::text, con.confupdtype::text
FROM pg_constraint con
JOIN pg_class cl ON cl.oid = con.conrelid
JOIN pg_namespace n ON n.oid = cl.relnamespace
JOIN pg_class ref_cl ON ref_cl.oid = con.confrelid
JOIN pg_namespace ref_ns ON ref_ns.oid = ref_cl.relnamespace
CROSS JOIN LATERAL unnest(con.conkey, con.confkey) WITH ORDINALITY AS u(attnum, refnum, ord)
JOIN pg_attribute a ON a.attrelid = con.conrelid AND a.attnum = u.attnum
JOIN pg_attribute ra ON ra.attrelid = con.confrelid AND ra.attnum = u.refnum
WHERE n.nspname = ` + pgSchema + ` AND con.contype = 'f' AND cl.relkind IN ('r', 'p') AND NOT cl.relispartition
ORDER BY cl.relname, con.conname, u.ord`,
	views: `SELECT c.relname, NULL FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = ` + pgSchema + ` AND c.relkind = 'v'`,
	viewDeps: `SELECT DISTINCT v.relname, t.relname, a.attname
FROM pg_class v
JOIN pg_namespace n ON n.oid = v.relnamespace
JOIN pg_rewrite r ON r.ev_class = v.oid
JOIN pg_depend d ON d.objid = r.oid AND d.classid = 'pg_rewrite'::regclass AND d.refclassid = 'pg_class'::regclass
JOIN pg_class t ON t.oid = d.refobjid AND t.oid <> v.oid AND t.relnamespace = v.relnamespace
LEFT JOIN pg_attribute a ON a.attrelid = d.refobjid AND a.attnum = d.refobjsubid AND d.refobjsubid > 0
WHERE n.nspname = ` + pgSchema + ` AND v.relkind = 'v' AND t.relkind IN ('r', 'p')`,
	unsupported: `SELECT 'trigger', count(*) FROM pg_trigger tg
  JOIN pg_class c ON c.oid = tg.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE NOT tg.tgisinternal AND n.nspname = ` + pgSchema + `
UNION ALL SELECT 'materialized_view', count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = ` + pgSchema + ` AND c.relkind = 'm'
UNION ALL SELECT 'routine', count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = ` + pgSchema + `
UNION ALL SELECT 'partition', count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = ` + pgSchema + ` AND c.relkind IN ('r', 'p') AND c.relispartition
UNION ALL SELECT 'generated_column', count(*) FROM pg_attribute a
  JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = ` + pgSchema + ` AND c.relkind IN ('r', 'p') AND a.attgenerated <> '' AND NOT a.attisdropped`,
}
