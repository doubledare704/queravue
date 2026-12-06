package datadiff

import (
	"errors"
	"fmt"
	"math"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// These errors correspond to in-band CompareError kinds.
var (
	ErrInvalid            = errors.New("INVALID")
	ErrKeyMissing         = errors.New("KEY_MISSING")
	ErrTypesNotComparable = errors.New("TYPES_NOT_COMPARABLE")
	ErrUnmappedColumns    = errors.New("UNMAPPED_COLUMNS")
	ErrTooLarge           = errors.New("TOO_LARGE")
)

// Table uses full index specs to exclude partial and expression indexes from key selection.
type Table struct {
	Columns []engine.ColumnDef
	Indexes []engine.IndexInfo
}

// ColumnPair carries the two encodings for a mapped column.
type ColumnPair struct {
	Source    string
	Target    string
	Encodings [2]Encoding
	Tolerance float64
}

// Pair describes the compared columns and the key in their respective read orders.
type Pair struct {
	Columns       []ColumnPair
	Key           []ColumnPair
	ColumnsTotal  int
	IgnoredSource []string
	IgnoredTarget []string
	Warnings      []string
}

// Coverage reports the number of mapped columns out of the logical columns in the pair.
func (pair Pair) Coverage() string {
	return fmt.Sprintf("equal on %d of %d columns", len(pair.Columns), pair.ColumnsTotal)
}

// ResolvePair validates mappings and key eligibility before either table is scanned.
func ResolvePair(spec *pb.TablePair, sourceID, targetID string, source, target Table) (Pair, error) {
	sourceColumns := columnsByName(source.Columns)
	targetColumns := columnsByName(target.Columns)
	ignoredSource, err := ignoredNames(spec.GetIgnoredColumns(), sourceColumns)
	if err != nil {
		return Pair{}, err
	}
	ignoredTarget, err := ignoredNames(spec.GetIgnoredTargetColumns(), targetColumns)
	if err != nil {
		return Pair{}, err
	}
	result := Pair{
		IgnoredSource: ignoredSource, IgnoredTarget: ignoredTarget,
		ColumnsTotal: len(source.Columns) + len(target.Columns),
	}
	explicitTargets := make(map[string]string, len(spec.GetColumnMap()))
	for src, dst := range spec.GetColumnMap() {
		if _, ok := sourceColumns[src]; !ok {
			return Pair{}, fmt.Errorf("%w: unknown source column %q", ErrInvalid, src)
		}
		if _, ok := targetColumns[dst]; !ok {
			return Pair{}, fmt.Errorf("%w: unknown target column %q", ErrInvalid, dst)
		}
		if _, exists := explicitTargets[dst]; exists {
			return Pair{}, fmt.Errorf("%w: target column %q is mapped more than once", ErrInvalid, dst)
		}
		_, sourceIgnored := slices.BinarySearch(ignoredSource, src)
		_, targetIgnored := slices.BinarySearch(ignoredTarget, dst)
		if sourceIgnored || targetIgnored {
			return Pair{}, fmt.Errorf("%w: explicit mapping includes an ignored column", ErrInvalid)
		}
		explicitTargets[dst] = src
	}
	mapped := make(map[string]string, len(source.Columns))
	used := make(map[string]bool, len(target.Columns))
	for _, src := range source.Columns {
		dstName, explicit := spec.GetColumnMap()[src.Name]
		if !explicit {
			dstName = src.Name
		}
		dst, exists := targetColumns[dstName]
		_, sourceIgnored := slices.BinarySearch(ignoredSource, src.Name)
		_, targetIgnored := slices.BinarySearch(ignoredTarget, dstName)
		if owner, reserved := explicitTargets[dstName]; reserved && owner != src.Name {
			if sourceIgnored {
				continue
			}
			return Pair{}, fmt.Errorf("%w: target column %q is mapped more than once", ErrInvalid, dstName)
		}
		if !exists {
			if sourceIgnored {
				continue
			}
			return Pair{}, fmt.Errorf("%w: source column %q", ErrUnmappedColumns, src.Name)
		}
		if sourceIgnored != targetIgnored {
			return Pair{}, fmt.Errorf("%w: matched columns %q and %q must both be ignored to exclude the match",
				ErrUnmappedColumns, src.Name, dstName)
		}
		used[dstName] = true
		result.ColumnsTotal--
		if sourceIgnored || targetIgnored {
			continue
		}
		mapped[src.Name] = dstName
		col, err := resolveColumn(sourceID, targetID, src, dst)
		if err != nil {
			return Pair{}, err
		}
		if tolerance, ok := spec.GetTolerances()[src.Name]; ok {
			if tolerance < 0 || math.IsInf(tolerance, 0) || math.IsNaN(tolerance) ||
				(col.Encodings[Source].Kind != engine.VFloat && col.Encodings[Source].Kind != engine.VDecimal &&
					col.Encodings[Source].Kind != engine.VInt) {
				return Pair{}, fmt.Errorf("%w: invalid tolerance for column %q", ErrInvalid, src.Name)
			}
			col.Tolerance = tolerance
		}
		result.Columns = append(result.Columns, col)
		if col.Encodings[Source].FoldNaN && !slices.Contains(result.Warnings, WarningNaNUnsupported) {
			result.Warnings = append(result.Warnings, WarningNaNUnsupported)
		}
	}
	for _, dst := range target.Columns {
		if !used[dst.Name] && !slices.Contains(ignoredTarget, dst.Name) {
			return Pair{}, fmt.Errorf("%w: target column %q", ErrUnmappedColumns, dst.Name)
		}
	}
	for name := range spec.GetTolerances() {
		if _, ok := mapped[name]; !ok {
			return Pair{}, fmt.Errorf("%w: tolerance requires a mapped column %q", ErrInvalid, name)
		}
	}
	keys, err := resolveKey(spec.GetKeyColumns(), source, target, mapped)
	if err != nil {
		return Pair{}, err
	}
	for _, name := range keys {
		index := slices.IndexFunc(result.Columns, func(col ColumnPair) bool { return col.Source == name })
		col := result.Columns[index]
		kind := col.Encodings[Source].Kind
		if sourceID != targetID && (!crossEngineKeyKind(kind) ||
			comparisonKind(sourceColumns[col.Source]) == engine.VText ||
			comparisonKind(targetColumns[col.Target]) == engine.VText) {
			return Pair{}, fmt.Errorf("%w: cross-engine key column %q", ErrTypesNotComparable, name)
		}
		if col.Tolerance != 0 {
			return Pair{}, fmt.Errorf("%w: key column %q has a tolerance", ErrInvalid, name)
		}
		// SQLite CHAR and mixed CHAR/VARCHAR keys can distinguish trailing spaces.
		trimKey := paddedCharKeys(sourceID) && isChar(sourceColumns[col.Source].TypeName) &&
			isChar(targetColumns[col.Target].TypeName)
		col.Encodings[Source].TrimChar = trimKey
		col.Encodings[Target].TrimChar = trimKey
		col.Encodings[Source].TimeUnit = time.Nanosecond
		col.Encodings[Target].TimeUnit = time.Nanosecond
		result.Key = append(result.Key, col)
	}
	return result, nil
}

func paddedCharKeys(id string) bool {
	switch id {
	case "postgres", "mysql", "mariadb", "mssql":
		return true
	default:
		return false
	}
}

func crossEngineKeyKind(kind engine.ValueKind) bool {
	return kind == engine.VInt || kind == engine.VUUID || kind == engine.VBytes
}

func columnsByName(columns []engine.ColumnDef) map[string]engine.ColumnDef {
	result := make(map[string]engine.ColumnDef, len(columns))
	for _, col := range columns {
		result[col.Name] = col
	}
	return result
}

func ignoredNames(names []string, columns map[string]engine.ColumnDef) ([]string, error) {
	result := slices.Clone(names)
	slices.Sort(result)
	result = slices.Compact(result)
	for _, name := range result {
		if _, ok := columns[name]; !ok {
			return nil, fmt.Errorf("%w: unknown ignored column %q", ErrInvalid, name)
		}
	}
	return result, nil
}

func resolveColumn(sourceID, targetID string, src, dst engine.ColumnDef) (ColumnPair, error) {
	a, b := comparisonKind(src), comparisonKind(dst)
	kind := a
	switch {
	case a == b && a > engine.VNull && a <= engine.VArray:
	case (a == engine.VInt && b == engine.VDecimal) || (a == engine.VDecimal && b == engine.VInt):
		kind = engine.VDecimal
	case (a == engine.VBool && b == engine.VInt) || (a == engine.VInt && b == engine.VBool):
		kind = engine.VBool
	case b == engine.VText && (a == engine.VUUID || a == engine.VJSON):
	case a == engine.VText && (b == engine.VUUID || b == engine.VJSON):
		kind = b
	default:
		return ColumnPair{}, fmt.Errorf("%w: %q and %q", ErrTypesNotComparable, src.Name, dst.Name)
	}
	encoding := Encoding{
		Kind:     kind,
		TrimChar: isChar(src.TypeName) || isChar(dst.TypeName),
		TimeUnit: max(timestampUnit(sourceID, src.TypeName), timestampUnit(targetID, dst.TypeName)),
		FoldNaN: (kind == engine.VFloat || kind == engine.VArray) &&
			(canStoreNaN(sourceID) != canStoreNaN(targetID)),
	}
	pair := ColumnPair{Source: src.Name, Target: dst.Name, Encodings: [2]Encoding{encoding, encoding}}
	pair.Encodings[Source].SQLServerWireUUID = sourceID == "mssql"
	pair.Encodings[Target].SQLServerWireUUID = targetID == "mssql"
	if kind == engine.VArray {
		elementSource := arrayElement(src)
		elementTarget := arrayElement(dst)
		element, err := resolveColumn(sourceID, targetID, elementSource, elementTarget)
		if err != nil {
			return ColumnPair{}, err
		}
		for side := range pair.Encodings {
			pair.Encodings[side].Element = &element.Encodings[side]
			pair.Encodings[side].FoldNaN = element.Encodings[side].FoldNaN
		}
	}

	return pair, nil
}

func comparisonKind(col engine.ColumnDef) engine.ValueKind {
	if col.Kind == engine.VBytes || col.Kind == engine.VArray {
		return col.Kind
	}
	switch baseType(col.TypeName) {
	case "uuid", "uniqueidentifier":
		return engine.VUUID
	case "date", "timestamp", "timestamp without time zone", "timestamp with time zone", "timestamptz",
		"datetime", "datetime2", "datetimeoffset", "smalldatetime":
		return engine.VTimestamptz
	case "json", "jsonb":
		return engine.VJSON
	}
	return col.Kind
}

func baseType(name string) string {
	base, _, _ := strings.Cut(strings.ToLower(name), "(")
	return strings.Join(strings.Fields(base), " ")
}

func isChar(name string) bool {
	switch baseType(name) {
	case "char", "character", "nchar", "bpchar", "national character", "national char":
		return true
	}
	return false
}

func timestampUnit(id, typeName string) time.Duration {
	digits := 9
	switch id {
	case "postgres", "cockroach":
		digits = 6
	case "mysql", "mariadb":
		digits = 6
		if native := baseType(typeName); (native == "datetime" || native == "timestamp") &&
			!strings.Contains(typeName, "(") {
			digits = 0
		}
	case "mssql":
		digits = 7
	}
	if _, suffix, ok := strings.Cut(typeName, "("); ok {
		if precision, _, ok := strings.Cut(suffix, ")"); ok {
			if n, err := strconv.Atoi(strings.TrimSpace(precision)); err == nil && n >= 0 {
				digits = min(n, digits)
			}
		}
	}
	unit := time.Nanosecond
	for i := digits; i < 9; i++ {
		unit *= 10
	}
	return unit
}

func canStoreNaN(id string) bool {
	switch id {
	case "mysql", "mariadb", "mssql", "sqlite":
		return false
	default:
		return true
	}
}

func arrayElement(column engine.ColumnDef) engine.ColumnDef {
	name := strings.TrimSpace(column.TypeName)
	if !strings.HasSuffix(name, "[]") {
		return engine.ColumnDef{Name: column.Name}
	}
	name = strings.TrimSpace(strings.TrimSuffix(name, "[]"))
	for strings.HasSuffix(name, "[]") {
		name = strings.TrimSpace(strings.TrimSuffix(name, "[]"))
	}
	kind := engine.VText
	switch baseType(name) {
	case "smallint", "integer", "bigint", "int2", "int4", "int8", "oid":
		kind = engine.VInt
	case "decimal", "numeric":
		kind = engine.VDecimal
	case "real", "double precision", "float4", "float8":
		kind = engine.VFloat
	case "bool", "boolean":
		kind = engine.VBool
	case "bytea":
		kind = engine.VBytes
	}
	return engine.ColumnDef{Name: column.Name, TypeName: name, Kind: kind}
}
