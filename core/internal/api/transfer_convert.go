package api

import (
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

func formatFromProto(f queravuev1.TransferFormat) (transfer.Format, bool) {
	return transfer.FormatFromProto(f)
}

func formatToProto(f transfer.Format) queravuev1.TransferFormat { return transfer.FormatToProto(f) }

func optionsFromProto(o *queravuev1.TransferFormatOptions) transfer.Options {
	return transfer.OptionsFromProto(o)
}

func optionsToProto(o transfer.Options) *queravuev1.TransferFormatOptions {
	return transfer.OptionsToProto(o)
}

var transferErrorKinds = map[transfer.ErrorKind]queravuev1.TransferErrorKind{
	transfer.KindParse:                queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_PARSE,
	transfer.KindMapping:              queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_MAPPING,
	transfer.KindConstraint:           queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_CONSTRAINT,
	transfer.KindConfirmationRequired: queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_CONFIRMATION_REQUIRED,
	transfer.KindAuth:                 queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_AUTH,
	transfer.KindNetwork:              queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_NETWORK,
	transfer.KindTimeout:              queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_TIMEOUT,
	transfer.KindCanceled:             queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_CANCELED,
	transfer.KindUnsupported:          queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_UNSUPPORTED,
	transfer.KindServer:               queravuev1.TransferErrorKind_TRANSFER_ERROR_KIND_SERVER,
}

func transferErrorToProto(err error) *queravuev1.TransferError {
	typed := transfer.Classify(err)
	return &queravuev1.TransferError{Kind: transferErrorKinds[typed.Kind], Message: typed.Message}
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

func engineKindOfProto(k queravuev1.ValueKind) engine.ValueKind {
	if out, ok := engineKindsOfProto[k]; ok {
		return out
	}
	return engine.VText
}

func engineColumnsOfProto(cols []*queravuev1.Column) []engine.Column {
	out := make([]engine.Column, len(cols))
	for i, c := range cols {
		out[i] = engine.Column{Name: c.GetName(), TypeName: c.GetTypeName(), Kind: engineKindOfProto(c.GetKind())}
	}
	return out
}
