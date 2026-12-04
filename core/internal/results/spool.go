// Package results spools query results to disk in fixed-size pages, so the
// UI can read any window of a result in O(1) while core memory stays bounded.
package results

import (
	"errors"
	"fmt"
	"os"
	"slices"
	"sync"

	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// PageRows is the number of rows per spool page.
const PageRows = 500

// DefaultCap is the default spool size cap per result.
const DefaultCap int64 = 2 << 30

var (
	// ErrFull is returned by Append once the size cap is reached. The result
	// is then marked truncated and the caller should stop reading.
	ErrFull = errors.New("results: spool size cap reached")
	// ErrClosed is returned for operations on a closed spool.
	ErrClosed = errors.New("results: closed")
)

type page struct {
	off int64
	n   int32
}

// Spool holds one result. One goroutine appends; any number read.
type Spool struct {
	path string
	cap  int64

	mu        sync.RWMutex
	pages     []page // one entry per full or flushed page
	size      int64  // bytes written
	flushed   uint64 // rows in flushed pages
	pending   []*queravuev1.Row
	columns   []*queravuev1.Column
	done      bool
	truncated bool
	closed    bool

	fileMu sync.RWMutex
	f      *os.File
}

// newSpool creates the spool file at path.
func newSpool(path string, capBytes int64) (*Spool, error) {
	f, err := os.OpenFile(path, os.O_RDWR|os.O_CREATE|os.O_EXCL, 0o600) //nolint:gosec // path is built by Manager from a UUID
	if err != nil {
		return nil, fmt.Errorf("results: create spool: %w", err)
	}
	if capBytes <= 0 {
		capBytes = DefaultCap
	}
	return &Spool{path: path, cap: capBytes, f: f}, nil
}

// SetColumns records the result's columns (used by CopyRange).
func (s *Spool) SetColumns(cols []*queravuev1.Column) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.columns = cols
}

// Columns returns the recorded columns.
func (s *Spool) Columns() []*queravuev1.Column {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.columns
}

// Append adds rows. Rows are buffered until a page is full. It returns
// ErrFull when the size cap is reached; rows appended before that stay.
func (s *Spool) Append(rows []*queravuev1.Row) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return ErrClosed
	}
	for _, r := range rows {
		if s.truncated {
			return ErrFull
		}
		s.pending = append(s.pending, r)
		if len(s.pending) == PageRows {
			if err := s.flushLocked(); err != nil {
				return err
			}
			if s.size >= s.cap {
				s.truncated = true
				return ErrFull
			}
		}
	}
	return nil
}

// flushLocked writes the pending rows as one page.
func (s *Spool) flushLocked() error {
	if len(s.pending) == 0 {
		return nil
	}
	b, err := proto.Marshal(&queravuev1.RowBatch{Rows: s.pending})
	if err != nil {
		return fmt.Errorf("results: encode page: %w", err)
	}
	if _, err := s.f.WriteAt(b, s.size); err != nil {
		return fmt.Errorf("results: write page: %w", err)
	}
	s.pages = append(s.pages, page{off: s.size, n: int32(len(b))}) //nolint:gosec // a page of 500 rows is far below 2 GiB
	s.size += int64(len(b))
	s.flushed += uint64(len(s.pending))
	clear(s.pending)
	s.pending = s.pending[:0]
	return nil
}

// Finish flushes the last partial page and marks the spool complete.
func (s *Spool) Finish() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed {
		return ErrClosed
	}
	s.done = true
	return s.flushLocked()
}

// Total returns the rows readable now.
func (s *Spool) Total() uint64 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.flushed + uint64(len(s.pending))
}

// State returns rows readable, whether the result is complete and whether it
// was truncated at the size cap.
func (s *Spool) State() (rows uint64, done, truncated bool) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.flushed + uint64(len(s.pending)), s.done || s.truncated, s.truncated
}

// Size returns the bytes written to disk.
func (s *Spool) Size() int64 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.size
}

// ReadRows returns up to limit rows starting at offset; fewer at the end of
// what is spooled so far. Each call reads at most ceil(limit/PageRows)+1
// pages, independent of offset.
func (s *Spool) ReadRows(offset uint64, limit int) ([]*queravuev1.Row, error) {
	s.mu.RLock()
	if s.closed {
		s.mu.RUnlock()
		return nil, ErrClosed
	}
	total := s.flushed + uint64(len(s.pending))
	if limit <= 0 || offset >= total {
		s.mu.RUnlock()
		return nil, nil
	}
	end := min(offset+uint64(limit), total)
	firstPage := int(offset / PageRows)   //nolint:gosec // page index fits int
	lastPage := int((end - 1) / PageRows) //nolint:gosec // page index fits int
	flushedPages := len(s.pages)

	var pages []page
	if firstPage < flushedPages {
		pages = slices.Clone(s.pages[firstPage:min(lastPage+1, flushedPages)])
	}
	var pendingCopy []*queravuev1.Row
	if lastPage >= flushedPages {
		pendingBase := uint64(flushedPages) * PageRows
		pendingFrom := 0
		if offset > pendingBase {
			pendingFrom = int(offset - pendingBase) //nolint:gosec // < PageRows
		}
		pendingTo := int(end - pendingBase) //nolint:gosec // <= PageRows
		pendingCopy = slices.Clone(s.pending[pendingFrom:pendingTo])
	}
	s.mu.RUnlock()

	out := make([]*queravuev1.Row, 0, end-offset)
	for i, p := range pages {
		pi := firstPage + i
		rows, err := s.readPage(pi, p)
		if err != nil {
			return nil, err
		}
		pageStart := uint64(pi) * PageRows //nolint:gosec // pi >= 0
		from := 0
		if offset > pageStart {
			from = int(offset - pageStart) //nolint:gosec // < PageRows
		}
		to := min(len(rows), from+int(end-max(offset, pageStart))) //nolint:gosec // <= limit
		out = append(out, rows[from:to]...)
	}
	out = append(out, pendingCopy...)
	return out, nil
}

func (s *Spool) readPage(pi int, p page) ([]*queravuev1.Row, error) {
	buf := make([]byte, p.n)
	s.fileMu.RLock()
	f := s.f
	if f == nil {
		s.fileMu.RUnlock()
		return nil, ErrClosed
	}
	_, err := f.ReadAt(buf, p.off)
	s.fileMu.RUnlock()
	if err != nil {
		return nil, fmt.Errorf("results: read page %d: %w", pi, err)
	}
	var batch queravuev1.RowBatch
	if err := proto.Unmarshal(buf, &batch); err != nil {
		return nil, fmt.Errorf("results: decode page %d: %w", pi, err)
	}
	return batch.Rows, nil
}

// Close deletes the spool file. It is safe to call more than once.
func (s *Spool) Close() error {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil
	}
	s.closed = true
	s.pending = nil
	s.pages = nil
	s.mu.Unlock()

	s.fileMu.Lock()
	f := s.f
	s.f = nil
	s.fileMu.Unlock()

	var err error
	if f != nil {
		err = f.Close()
	}
	if rerr := os.Remove(s.path); rerr != nil && !errors.Is(rerr, os.ErrNotExist) && err == nil {
		err = rerr
	}
	return err
}
