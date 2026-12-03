package transfer

import (
	"maps"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

var protoFormats = map[queravuev1.TransferFormat]Format{
	queravuev1.TransferFormat_TRANSFER_FORMAT_CSV:     CSV,
	queravuev1.TransferFormat_TRANSFER_FORMAT_TSV:     TSV,
	queravuev1.TransferFormat_TRANSFER_FORMAT_JSON:    JSON,
	queravuev1.TransferFormat_TRANSFER_FORMAT_NDJSON:  NDJSON,
	queravuev1.TransferFormat_TRANSFER_FORMAT_SQL:     SQL,
	queravuev1.TransferFormat_TRANSFER_FORMAT_PARQUET: Parquet,
}

// FormatFromProto maps the contract enum to a Format.
func FormatFromProto(f queravuev1.TransferFormat) (Format, bool) {
	out, ok := protoFormats[f]
	return out, ok
}

// FormatToProto maps a Format to the contract enum.
func FormatToProto(f Format) queravuev1.TransferFormat {
	for p, v := range protoFormats {
		if v == f {
			return p
		}
	}
	return queravuev1.TransferFormat_TRANSFER_FORMAT_UNSPECIFIED
}

// OptionsFromProto maps the contract's format options.
func OptionsFromProto(o *queravuev1.TransferFormatOptions) Options {
	return Options{
		Delimiter: o.GetDelimiter(), Quote: o.GetQuote(), Header: o.GetHeader(), NullText: o.GetNullText(),
		CanonicalJSON: o.GetJsonFlavor() == queravuev1.JsonFlavor_JSON_FLAVOR_CANONICAL,
		SQLIncludeDDL: o.GetSqlIncludeDdl(), SQLTable: o.GetSqlTargetTable(),
	}
}

// OptionsToProto maps options to the contract message.
func OptionsToProto(o Options) *queravuev1.TransferFormatOptions {
	flavor := queravuev1.JsonFlavor_JSON_FLAVOR_RELAXED
	if o.CanonicalJSON {
		flavor = queravuev1.JsonFlavor_JSON_FLAVOR_CANONICAL
	}
	return &queravuev1.TransferFormatOptions{
		Delimiter: o.Delimiter, Quote: o.Quote, Header: o.Header, NullText: o.NullText, JsonFlavor: flavor,
		SqlIncludeDdl: o.SQLIncludeDDL, SqlTargetTable: o.SQLTable,
	}
}

var engineKindsOfProto = map[queravuev1.ValueKind]engine.ValueKind{
	queravuev1.ValueKind_VALUE_KIND_BOOL:        engine.VBool,
	queravuev1.ValueKind_VALUE_KIND_INT:         engine.VInt,
	queravuev1.ValueKind_VALUE_KIND_FLOAT:       engine.VFloat,
	queravuev1.ValueKind_VALUE_KIND_DECIMAL:     engine.VDecimal,
	queravuev1.ValueKind_VALUE_KIND_TEXT:        engine.VText,
	queravuev1.ValueKind_VALUE_KIND_BYTES:       engine.VBytes,
	queravuev1.ValueKind_VALUE_KIND_TIMESTAMPTZ: engine.VTimestamptz,
	queravuev1.ValueKind_VALUE_KIND_JSON:        engine.VJSON,
	queravuev1.ValueKind_VALUE_KIND_UUID:        engine.VUUID,
	queravuev1.ValueKind_VALUE_KIND_ARRAY:       engine.VArray,
}

// EngineKindOfProto maps a contract value kind; unknown kinds are text.
func EngineKindOfProto(k queravuev1.ValueKind) engine.ValueKind {
	if out, ok := engineKindsOfProto[k]; ok {
		return out
	}
	return engine.VText
}

// ColumnDefsOfNewTable lists the columns of a table an import creates.
func ColumnDefsOfNewTable(nt *queravuev1.NewTable) []engine.ColumnDef {
	out := make([]engine.ColumnDef, len(nt.GetColumns()))
	for i, c := range nt.GetColumns() {
		out[i] = engine.ColumnDef{Name: c.GetName(), TypeName: c.GetTypeName(), Kind: EngineKindOfProto(c.GetKind()), Nullable: c.GetNullable()}
	}
	return out
}

// DesignOfNewTable is the CREATE TABLE design of a table an import creates.
func DesignOfNewTable(nt *queravuev1.NewTable) sqldialect.TableDesign {
	design := sqldialect.TableDesign{}
	keys := map[uint32]string{}
	for _, c := range nt.GetColumns() {
		design.Columns = append(design.Columns, sqldialect.ColumnSpec{
			Name: c.GetName(), TypeName: c.GetTypeName(), Nullable: c.GetNullable(),
			Default: c.DefaultValue, Identity: c.GetIdentity(), Collation: c.Collation,
		})
		if c.GetIsPrimaryKey() {
			keys[c.GetPrimaryKeyOrder()] = c.GetName()
		}
	}
	for _, order := range slices.Sorted(maps.Keys(keys)) {
		design.PrimaryKey = append(design.PrimaryKey, keys[order])
	}
	return design
}
