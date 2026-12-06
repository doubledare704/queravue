package schemadiff

const mssqlSchema = `COALESCE(NULLIF(@p1, ''), SCHEMA_NAME())`

const mssqlTypeText = `CASE
  WHEN ty.name IN ('varchar', 'char', 'varbinary', 'binary') THEN ty.name + '(' + IIF(c.max_length = -1, 'max', CAST(c.max_length AS varchar(10))) + ')'
  WHEN ty.name IN ('nvarchar', 'nchar') THEN ty.name + '(' + IIF(c.max_length = -1, 'max', CAST(c.max_length / 2 AS varchar(10))) + ')'
  WHEN ty.name IN ('decimal', 'numeric') THEN ty.name + '(' + CAST(c.precision AS varchar(10)) + ',' + CAST(c.scale AS varchar(10)) + ')'
  WHEN ty.name IN ('datetime2', 'datetimeoffset', 'time') THEN ty.name + '(' + CAST(c.scale AS varchar(10)) + ')'
  ELSE ty.name END`

var mssqlQueries = queries{
	takesSchema: true,
	columns: `SELECT t.name, c.name, c.column_id, ` + mssqlTypeText + `, c.is_nullable, dc.definition, c.is_identity,
       CASE WHEN c.collation_name = CAST(DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS sysname) THEN NULL ELSE c.collation_name END,
       COALESCE(ic.key_ordinal, 0)
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.columns c ON c.object_id = t.object_id AND c.is_computed = 0
JOIN sys.types ty ON ty.user_type_id = c.user_type_id
LEFT JOIN sys.default_constraints dc ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id
LEFT JOIN sys.indexes pk ON pk.object_id = t.object_id AND pk.is_primary_key = 1
LEFT JOIN sys.index_columns ic ON ic.object_id = pk.object_id AND ic.index_id = pk.index_id AND ic.column_id = c.column_id
WHERE s.name = ` + mssqlSchema + ` AND t.is_ms_shipped = 0
ORDER BY t.name, c.column_id`,
	indexes: `SELECT t.name, i.name, i.is_unique, i.type_desc, i.filter_definition, ic.key_ordinal, ic.is_descending_key, c.name
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.indexes i ON i.object_id = t.object_id AND i.type > 0 AND i.is_primary_key = 0 AND i.is_unique_constraint = 0
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0 AND ic.is_included_column = 0
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE s.name = ` + mssqlSchema + ` AND t.is_ms_shipped = 0
ORDER BY t.name, i.name, ic.key_ordinal`,
	uniques: `SELECT t.name, i.name, ic.key_ordinal, c.name
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.indexes i ON i.object_id = t.object_id AND i.is_unique_constraint = 1
JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id AND ic.key_ordinal > 0
JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
WHERE s.name = ` + mssqlSchema + ` AND t.is_ms_shipped = 0
ORDER BY t.name, i.name, ic.key_ordinal`,
	checks: `SELECT t.name, cc.name, cc.definition
FROM sys.check_constraints cc
JOIN sys.tables t ON t.object_id = cc.parent_object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = ` + mssqlSchema + ` AND t.is_ms_shipped = 0
ORDER BY t.name, cc.name`,
	foreignKeys: `SELECT t.name, fk.name, fkc.constraint_column_id, pc.name,
       CASE WHEN rs.name = s.name THEN '' ELSE rs.name END, rt.name, rc.name,
       fk.delete_referential_action_desc, fk.update_referential_action_desc
FROM sys.foreign_keys fk
JOIN sys.tables t ON t.object_id = fk.parent_object_id
JOIN sys.schemas s ON s.schema_id = t.schema_id
JOIN sys.foreign_key_columns fkc ON fkc.constraint_object_id = fk.object_id
JOIN sys.columns pc ON pc.object_id = fkc.parent_object_id AND pc.column_id = fkc.parent_column_id
JOIN sys.tables rt ON rt.object_id = fk.referenced_object_id
JOIN sys.schemas rs ON rs.schema_id = rt.schema_id
JOIN sys.columns rc ON rc.object_id = fkc.referenced_object_id AND rc.column_id = fkc.referenced_column_id
WHERE s.name = ` + mssqlSchema + ` AND t.is_ms_shipped = 0
ORDER BY t.name, fk.name, fkc.constraint_column_id`,
	views: `SELECT v.name, NULL FROM sys.views v JOIN sys.schemas s ON s.schema_id = v.schema_id
WHERE s.name = ` + mssqlSchema + ` AND v.is_ms_shipped = 0`,
	viewDeps: `SELECT DISTINCT v.name, t.name, c.name
FROM sys.sql_expression_dependencies d
JOIN sys.views v ON v.object_id = d.referencing_id
JOIN sys.schemas s ON s.schema_id = v.schema_id
JOIN sys.tables t ON t.object_id = d.referenced_id
LEFT JOIN sys.columns c ON c.object_id = d.referenced_id AND c.column_id = d.referenced_minor_id AND d.referenced_minor_id > 0
WHERE s.name = ` + mssqlSchema + ` AND t.schema_id = v.schema_id`,
	unsupported: `SELECT 'trigger', COUNT(*) FROM sys.triggers tr JOIN sys.tables t ON t.object_id = tr.parent_id
  JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE tr.parent_class = 1 AND s.name = ` + mssqlSchema + `
UNION ALL SELECT 'routine', COUNT(*) FROM sys.objects o JOIN sys.schemas s ON s.schema_id = o.schema_id
  WHERE o.type IN ('P', 'FN', 'IF', 'TF') AND o.is_ms_shipped = 0 AND s.name = ` + mssqlSchema + `
UNION ALL SELECT 'generated_column', COUNT(*) FROM sys.columns c JOIN sys.tables t ON t.object_id = c.object_id
  JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE c.is_computed = 1 AND s.name = ` + mssqlSchema,
}
