package datadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"modernc.org/sqlite"
	sqlite3 "modernc.org/sqlite/lib"
)

// DefaultDiskCap is the per-run limit when the caller does not supply one.
const DefaultDiskCap = 2 << 30

const (
	pageSize    = 4096
	spillPrefix = "diff-"
	spillSuffix = ".sqlite"
)

// Store keeps one run’s ranges in a private, temporary SQLite file.
type Store struct {
	db         *sql.DB
	path       string
	stopCancel func() bool
	closeOnce  sync.Once
	closeErr   error
	operations sync.WaitGroup
	mu         sync.Mutex
	lifetime   context.Context
	cancel     context.CancelFunc
	closing    bool
}

const spillSchema = `
CREATE TABLE source_rows (
	pair INTEGER, span INTEGER, key BLOB, hash BLOB NOT NULL,
	PRIMARY KEY (pair, span, key)
) WITHOUT ROWID;
CREATE TABLE target_rows (
	pair INTEGER, span INTEGER, key BLOB, hash BLOB NOT NULL,
	PRIMARY KEY (pair, span, key)
) WITHOUT ROWID;
CREATE TABLE diff_rows (
	pair INTEGER, span INTEGER, key BLOB, kind INTEGER NOT NULL,
	PRIMARY KEY (pair, span, key)
) WITHOUT ROWID;
CREATE TABLE range_counts (
	pair INTEGER, span INTEGER, only_source INTEGER NOT NULL,
	only_target INTEGER NOT NULL, changed INTEGER NOT NULL, same INTEGER NOT NULL,
	PRIMARY KEY (pair, span)
) WITHOUT ROWID;`

func spillDir(stateDir string) string {
	return filepath.Join(stateDir, "data-diff")
}

// CreateStore uses the run context for cleanup until a caller retains the result.
func CreateStore(ctx context.Context, stateDir string, capBytes uint64) (*Store, error) {
	if err := ctx.Err(); err != nil {
		return nil, fmt.Errorf("data diff: create spill: %w", err)
	}
	if capBytes == 0 {
		capBytes = DefaultDiskCap
	}
	pages := min(capBytes/pageSize, 4294967294)
	if pages < 5 {
		return nil, ErrTooLarge
	}
	dir, err := filepath.Abs(spillDir(stateDir))
	if err != nil {
		return nil, fmt.Errorf("data diff: resolve spill directory: %w", err)
	}
	if err := os.MkdirAll(dir, 0700); err != nil {
		return nil, fmt.Errorf("data diff: create spill directory: %w", err)
	}
	file, err := os.CreateTemp(dir, spillPrefix+"*"+spillSuffix)
	if err != nil {
		return nil, fmt.Errorf("data diff: create spill file: %w", err)
	}
	path := file.Name()
	if err = file.Close(); err != nil {
		return nil, errors.Join(err, os.Remove(path))
	}
	uri := spillURI(path)
	params := url.Values{"_pragma": {
		fmt.Sprintf("page_size(%d)", pageSize),
		fmt.Sprintf("max_page_count(%d)", pages),
		"journal_mode(MEMORY)", "synchronous(OFF)", "temp_store(FILE)", "cache_size(-8192)",
	}}
	uri.RawQuery = params.Encode()
	db, err := sql.Open("sqlite", uri.String())
	if err != nil {
		return nil, errors.Join(spillError(ctx, err), os.Remove(path))
	}
	lifetime, cancel := context.WithCancel(context.Background())
	store := &Store{db: db, path: path, lifetime: lifetime, cancel: cancel}
	db.SetMaxOpenConns(1)
	db.SetMaxIdleConns(1)
	if _, err = db.ExecContext(ctx, spillSchema); err != nil {
		return nil, errors.Join(spillError(ctx, err), store.Close())
	}
	// Register after initialization and let the callback avoid reading stopCancel.
	store.stopCancel = context.AfterFunc(ctx, func() {
		_ = store.remove()
	})
	if err := ctx.Err(); err != nil {
		return nil, errors.Join(err, store.Close())
	}
	return store, nil
}

func spillURI(path string) url.URL {
	path = filepath.ToSlash(path)
	if !strings.HasPrefix(path, "/") {
		path = "/" + path
	}
	return url.URL{Scheme: "file", Path: path}
}

func (store *Store) beginOperation(ctx context.Context) (context.Context, func(), error) {
	store.mu.Lock()
	if store.closing {
		store.mu.Unlock()
		return nil, nil, fmt.Errorf("data diff: spill is closed: %w", context.Canceled)
	}
	store.operations.Add(1)
	store.mu.Unlock()
	opCtx, cancel := context.WithCancel(ctx)
	stop := context.AfterFunc(store.lifetime, cancel)
	return opCtx, func() {
		stop()
		cancel()
		store.operations.Done()
	}, nil
}

// Retain transfers cleanup ownership from the run context to the caller.
func (store *Store) Retain() bool {
	return store.stopCancel()
}

// Close releases the database and removes the spill file.
func (store *Store) Close() error {
	if store.stopCancel != nil {
		store.stopCancel()
	}
	return store.remove()
}

func (store *Store) remove() error {
	store.closeOnce.Do(func() {
		store.mu.Lock()
		store.closing = true
		store.mu.Unlock()
		store.cancel()
		store.operations.Wait()
		store.closeErr = errors.Join(store.db.Close(), removeSpill(store.path))
	})
	return store.closeErr
}

// Sweep removes abandoned files before the process starts creating diffs.
func Sweep(ctx context.Context, stateDir string, olderThan time.Time) error {
	dir, err := os.Open(spillDir(stateDir))
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("data diff: open spill directory: %w", err)
	}
	defer func() { _ = dir.Close() }()
	for {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("data diff: sweep: %w", err)
		}
		entries, err := dir.ReadDir(64)
		if errors.Is(err, io.EOF) {
			return nil
		}
		if err != nil {
			return fmt.Errorf("data diff: read spill directory: %w", err)
		}
		for _, entry := range entries {
			if err := sweepSpill(entry, dir.Name(), olderThan); err != nil {
				return err
			}
		}
	}
}

func sweepSpill(entry os.DirEntry, dir string, olderThan time.Time) error {
	name := entry.Name()
	base, suffix, found := strings.Cut(name, spillSuffix)
	if !found || !strings.HasPrefix(base, spillPrefix) || !entry.Type().IsRegular() {
		return nil
	}
	if _, err := strconv.ParseUint(strings.TrimPrefix(base, spillPrefix), 10, 32); err != nil {
		return nil
	}
	switch suffix {
	case "", "-journal", "-wal", "-shm":
	default:
		return nil
	}
	info, err := entry.Info()
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("data diff: stat spill: %w", err)
	}
	if info.ModTime().After(olderThan) {
		return nil
	}
	return removeFile(filepath.Join(dir, name))
}

func removeSpill(path string) error {
	return errors.Join(removeFile(path), removeFile(path+"-journal"), removeFile(path+"-wal"), removeFile(path+"-shm"))
}

func removeFile(path string) error {
	err := os.Remove(path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return fmt.Errorf("data diff: remove spill: %w", err)
	}
	return nil
}

func spillError(ctx context.Context, err error) error {
	if err := ctx.Err(); err != nil {
		return fmt.Errorf("data diff: spill operation: %w", err)
	}
	var sqliteErr *sqlite.Error
	if errors.As(err, &sqliteErr) && sqliteErr.Code()&255 == sqlite3.SQLITE_FULL {
		return ErrTooLarge
	}
	// Driver error strings are omitted because they can contain statement data.
	if errors.As(err, &sqliteErr) {
		return fmt.Errorf("data diff: spill operation failed (SQLite code %d)", sqliteErr.Code())
	}
	return errors.New("data diff: spill operation failed")
}
