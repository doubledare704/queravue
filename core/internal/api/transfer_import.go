package api

import (
	"errors"
	"fmt"
	"io"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

// InferImport implements the RPC.
func (t *TransferService) InferImport(stream queravuev1.TransferService_InferImportServer) error {
	first, err := stream.Recv()
	if err != nil {
		return status.Error(codes.InvalidArgument, "the first message must be the header")
	}
	hdr := first.GetHeader()
	if hdr == nil {
		return status.Error(codes.InvalidArgument, "the first message must be the header")
	}
	sess, err := getSession(t.sessions, hdr.GetSessionId())
	if err != nil {
		return err
	}
	chunks := transfer.NewChunkReader(func() ([]byte, error) {
		msg, err := stream.Recv()
		if err != nil {
			return nil, err //nolint:wrapcheck // io.EOF ends the sample
		}
		return msg.GetChunk(), nil
	})
	sample := make([]byte, 0, 64<<10)
	buf := make([]byte, 64<<10)
	for len(sample) < transfer.MaxSampleBytes {
		n, err := chunks.Read(buf)
		sample = append(sample, buf[:n]...)
		if err != nil {
			if !errors.Is(err, io.EOF) && stream.Context().Err() == nil {
				return status.Error(codes.InvalidArgument, "the upload ended unexpectedly")
			}
			break
		}
	}
	_, hasDocs := engine.As[engine.DocumentLoader](sess.Conn)
	req := transfer.InferRequest{
		Filename:  hdr.GetFilename(),
		Options:   optionsFromProto(hdr.GetFormatOptions()),
		Documents: hasDocs,
		Truncated: len(sample) >= transfer.MaxSampleBytes,
	}
	req.Format, _ = formatFromProto(hdr.GetFormat())
	inferred, inferErr := transfer.InferStream(stream.Context(), sample, req, io.MultiReader(chunks), t.parquetConfig())
	if inferErr != nil {
		return sendInferResponse(stream, &queravuev1.InferImportResponse{Error: transferErrorToProto(inferErr)})
	}
	return sendInferResponse(stream, inferResponse(inferred, sess.Dialect))
}

func inferResponse(in transfer.Inferred, dialect sqldialect.Dialect) *queravuev1.InferImportResponse {
	out := &queravuev1.InferImportResponse{
		Format:                formatToProto(in.Format),
		FormatOptions:         optionsToProto(in.Options),
		PreviewDocumentsEjson: in.PreviewDocs,
		Warnings:              in.Warnings,
	}
	for _, c := range in.Columns {
		col := &queravuev1.ImportColumn{Name: c.Name, InferredKind: results.KindToProto(c.Kind), Nullable: c.Nullable}
		if dialect != nil {
			col.SuggestedTypeName = sqldialect.ImportColumnType(dialect, c.Kind)
		}
		out.Columns = append(out.Columns, col)
	}
	if len(in.Preview) > 0 {
		out.PreviewRows = &queravuev1.RowBatch{Rows: results.RowsToProto(in.Preview)}
	}
	return out
}

// Import implements the RPC.
func (t *TransferService) Import(stream queravuev1.TransferService_ImportServer) error {
	first, err := stream.Recv()
	if err != nil || first.GetHeader() == nil {
		return status.Error(codes.InvalidArgument, "the first message must be the header")
	}
	hdr := first.GetHeader()
	sess, err := getSession(t.sessions, hdr.GetSessionId())
	if err != nil {
		return err
	}
	format, ok := formatFromProto(hdr.GetFormat())
	if !ok {
		return status.Error(codes.InvalidArgument, "a file format is required")
	}
	if err := checkImportCapabilities(sess, format, hdr); err != nil {
		return err
	}
	if rejected := transfer.ValidateImportOptions(format, hdr.GetSingleTransaction()); rejected != nil {
		return sendImportError(stream, rejected)
	}
	if isProduction(stream.Context(), t.connections, sess.ConnectionID) && !hdr.GetConfirmed() {
		return sendImportError(stream, &transfer.Error{
			Kind:    transfer.KindConfirmationRequired,
			Message: "This connection is flagged as production. Confirmation is required to import.",
		})
	}
	ctx, finish, err := beginSession(stream.Context(), sess)
	if err != nil {
		return err
	}
	defer finish()

	chunks := transfer.NewChunkReader(func() ([]byte, error) {
		msg, err := stream.Recv()
		if err != nil {
			return nil, err //nolint:wrapcheck // io.EOF ends the file
		}
		if msg.GetHeader() != nil {
			return nil, &transfer.Error{Kind: transfer.KindParse, Message: "the header was sent twice"}
		}
		return msg.GetChunk(), nil
	})

	req := buildImportRequest(sess, format, hdr, chunks, t.parquetConfig(),
		func(committed, bytesRead uint64) error {
			return sendImportEvent(stream, &queravuev1.ImportResponse{Event: &queravuev1.ImportResponse_Progress{
				Progress: &queravuev1.ImportProgress{RowsCommitted: committed, BytesRead: bytesRead},
			}})
		},
		func() {
			if t.schemaChanged != nil {
				t.schemaChanged(sess.ID)
			}
		},
	)

	outcome := transfer.RunImport(ctx, req)
	if outcome.Result.Err != nil {
		if err := sendImportError(stream, outcome.Result.Err); err != nil && ctx.Err() == nil {
			return err
		}
	}
	if err := sendImportSummary(stream, outcome); err != nil && ctx.Err() == nil {
		return err
	}
	return nil
}

func checkImportCapabilities(sess *session.Session, format transfer.Format, hdr *queravuev1.ImportHeader) error {
	_, canExec := engine.As[engine.Executor](sess.Conn)
	_, canRows := engine.As[engine.RowLoader](sess.Conn)
	_, canDocs := engine.As[engine.DocumentLoader](sess.Conn)
	switch {
	case format == transfer.SQL:
		if !canExec || sess.Dialect == nil {
			return status.Error(codes.FailedPrecondition, "connection cannot run SQL scripts")
		}
	case hdr.GetCollection() != nil:
		if !canDocs {
			return status.Error(codes.FailedPrecondition, "connection does not support document loading")
		}
	case hdr.GetExistingTable() != nil || hdr.GetNewTable() != nil:
		if !canRows {
			return status.Error(codes.FailedPrecondition, "connection does not support bulk row loading")
		}
		if hdr.GetNewTable() != nil && (!canExec || sess.Dialect == nil) {
			return status.Error(codes.FailedPrecondition, "connection cannot create tables")
		}
	default:
		return status.Error(codes.InvalidArgument, "an import target is required")
	}
	return nil
}

func buildImportRequest(
	sess *session.Session,
	format transfer.Format,
	hdr *queravuev1.ImportHeader,
	chunks *transfer.ChunkReader,
	parquet transfer.ParquetConfig,
	progress func(committed, bytesRead uint64) error,
	schemaChanged func(),
) transfer.ImportRequest {
	policy := transfer.PolicyStop
	if hdr.GetErrorPolicy() == queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP {
		policy = transfer.PolicySkip
	}
	mappings := make([]transfer.Mapping, len(hdr.GetMappings()))
	for i, m := range hdr.GetMappings() {
		mappings[i] = transfer.Mapping{SourceIndex: int(m.GetSourceIndex()), Target: m.GetTargetColumn()}
	}
	req := transfer.ImportRequest{
		Conn:          sess.Conn,
		Dialect:       sess.Dialect,
		Format:        format,
		Options:       optionsFromProto(hdr.GetFormatOptions()),
		Policy:        policy,
		MaxRowErrors:  int(hdr.GetMaxRowErrors()),
		Mappings:      mappings,
		Chunks:        chunks,
		Parquet:       parquet,
		Progress:      progress,
		SchemaChanged: schemaChanged,
	}
	switch {
	case hdr.GetCollection() != nil:
		c := hdr.GetCollection()
		req.Collection = &transfer.CollectionTarget{Database: c.GetDatabase(), Collection: c.GetCollection()}
	case hdr.GetNewTable() != nil:
		nt := hdr.GetNewTable()
		ref := nt.GetTable()
		req.NewTable = &transfer.NewTableTarget{
			Target:  engine.LoadTarget{Database: ref.GetDatabase(), Schema: ref.GetSchema(), Table: ref.GetTable()},
			Columns: transfer.ColumnDefsOfNewTable(nt),
			Design:  transfer.DesignOfNewTable(nt),
		}
	case hdr.GetExistingTable() != nil:
		ref := hdr.GetExistingTable()
		req.ExistingTable = &engine.LoadTarget{Database: ref.GetDatabase(), Schema: ref.GetSchema(), Table: ref.GetTable()}
	}
	return req
}

func sendImportEvent(stream queravuev1.TransferService_ImportServer, msg *queravuev1.ImportResponse) error {
	if err := stream.Send(msg); err != nil {
		return fmt.Errorf("transfer: send: %w", err)
	}
	return nil
}

func sendImportError(stream queravuev1.TransferService_ImportServer, err *transfer.Error) error {
	return sendImportEvent(stream, &queravuev1.ImportResponse{Event: &queravuev1.ImportResponse_Error{Error: transferErrorToProto(err)}})
}

func sendImportSummary(stream queravuev1.TransferService_ImportServer, outcome transfer.ImportOutcome) error {
	summary := &queravuev1.ImportSummary{
		RowsCommitted: outcome.Result.Committed,
		RowsSkipped:   outcome.Result.Skipped,
		Ddl:           outcome.DDL,
	}
	for _, e := range outcome.Result.RowErrors {
		summary.RowErrors = append(summary.RowErrors, &queravuev1.ImportRowError{Line: e.Line, Column: e.Column, Message: e.Message})
	}
	return sendImportEvent(stream, &queravuev1.ImportResponse{Event: &queravuev1.ImportResponse_Summary{Summary: summary}})
}

func sendInferResponse(stream queravuev1.TransferService_InferImportServer, resp *queravuev1.InferImportResponse) error {
	if err := stream.SendAndClose(resp); err != nil {
		return fmt.Errorf("transfer: send: %w", err)
	}
	return nil
}
