package transfer

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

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
