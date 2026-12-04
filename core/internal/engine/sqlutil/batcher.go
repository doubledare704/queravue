package sqlutil

import "github.com/doubledare704/queravue/core/internal/engine"

// RowBatcher accumulates result rows in a single reusable Value slab and
// delivers them to a RowSink in batches of engine.MaxBatchRows.
type RowBatcher struct {
	rows     [][]engine.Value
	n        int
	rowsRead int64
}

// NewRowBatcher allocates a slab for engine.MaxBatchRows rows of nCols values.
func NewRowBatcher(nCols int) *RowBatcher {
	rows := make([][]engine.Value, engine.MaxBatchRows)
	if nCols > 0 {
		slab := make([]engine.Value, engine.MaxBatchRows*nCols)
		for i := range rows {
			start := i * nCols
			rows[i] = slab[start : start+nCols : start+nCols]
		}
	}
	return &RowBatcher{rows: rows}
}

// NextRow returns the next row slice from the slab to populate before Commit.
func (b *RowBatcher) NextRow() []engine.Value {
	return b.rows[b.n]
}

// Commit records the row populated via NextRow and delivers the batch to sink
// once engine.MaxBatchRows rows have accumulated.
func (b *RowBatcher) Commit(sink engine.RowSink) error {
	b.n++
	if b.n == len(b.rows) {
		return b.Flush(sink)
	}
	return nil
}

// Flush delivers any pending rows to sink and resets the batch index.
func (b *RowBatcher) Flush(sink engine.RowSink) error {
	if b.n == 0 {
		return nil
	}
	n := b.n
	b.n = 0
	b.rowsRead += int64(n)
	return sink.Batch(b.rows[:n])
}

// RowsRead returns the total number of rows delivered to the sink.
func (b *RowBatcher) RowsRead() int64 {
	return b.rowsRead
}
