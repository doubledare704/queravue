package mongo

import (
	"bytes"
	"context"
	"errors"
	"io"
	"math"
	"sync"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const gridfsDownloadBatchBytes = 4 << 20

var errNoMoreRangeChunks = errors.New("no more range chunks")

// OpenDownload implements engine.GridFS.
func (c *Conn) OpenDownload(ctx context.Context, database, bucket string, id engine.Document, offset uint64) (engine.GridFSFile, io.ReadCloser, error) {
	b, err := c.gridfsBucket("download", database, bucket)
	if err != nil {
		return engine.GridFSFile{}, nil, err
	}
	idv, err := parseValue(id, engine.InputDocument)
	if err != nil {
		return engine.GridFSFile{}, nil, c.parseErr(err)
	}
	raw, err := b.GetFilesCollection().FindOne(ctx, rawIDFilter("_id", idv)).Raw()
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return engine.GridFSFile{}, nil, engine.Errorf(engine.KindNotFound, c.id, "download", "file not found")
		}
		return engine.GridFSFile{}, nil, c.fail("download", err)
	}
	if lv, lerr := raw.LookupErr("length"); lerr == nil {
		if _, ok := bsonUint64(lv); !ok {
			return engine.GridFSFile{}, nil, engine.Errorf(engine.KindCorrupt, c.id, "download", "invalid file length")
		}
	}
	file, err := decodeGridFSFile(raw)
	if err != nil {
		return engine.GridFSFile{}, nil, c.fail("download", err)
	}
	if file.Length > 0 && (file.ChunkSize == 0 || file.ChunkSize > maxGridFSChunkSize) {
		return engine.GridFSFile{}, nil, engine.Errorf(engine.KindCorrupt, c.id, "download", "invalid chunk size %d", file.ChunkSize)
	}
	if file.Length == 0 || offset >= file.Length {
		return file, io.NopCloser(bytes.NewReader(nil)), nil
	}
	return c.openChunkDownload(ctx, b, idv, file, offset)
}

func (c *Conn) openChunkDownload(ctx context.Context, b *mongo.GridFSBucket, idv bson.RawValue, file engine.GridFSFile, offset uint64) (engine.GridFSFile, io.ReadCloser, error) {
	chunkSize := uint64(file.ChunkSize)
	startChunk := offset / chunkSize
	skipInFirst := int(offset % chunkSize) //nolint:gosec // modulo by chunkSize <= maxGridFSChunkSize
	numChunks := (file.Length + chunkSize - 1) / chunkSize

	var startVal any
	if startChunk <= math.MaxInt32 {
		startVal = int32(startChunk)
	} else {
		startVal = int64(startChunk) //nolint:gosec // bounded by file length / chunk size
	}
	filter := bson.D{
		{Key: "files_id", Value: bson.D{{Key: "$eq", Value: idv}}},
		{Key: "n", Value: bson.D{{Key: "$gte", Value: startVal}}},
	}
	batchSize := int32(max(1, gridfsDownloadBatchBytes/file.ChunkSize)) //nolint:gosec // bounded by gridfsDownloadBatchBytes
	cur, err := b.GetChunksCollection().Find(ctx, filter, options.Find().SetSort(bson.D{{Key: "n", Value: 1}}).SetBatchSize(batchSize))
	if err != nil {
		return engine.GridFSFile{}, nil, c.fail("download", err)
	}
	return file, &rangeDownloadReader{
		conn:          c,
		ctx:           ctx,
		cur:           cur,
		buf:           make([]byte, file.ChunkSize),
		chunkSize:     file.ChunkSize,
		fileLen:       file.Length,
		numChunks:     numChunks,
		expectedChunk: startChunk,
		skipInFirst:   skipInFirst,
	}, nil
}

type rangeDownloadReader struct {
	mu            sync.Mutex
	conn          *Conn
	ctx           context.Context
	cur           *mongo.Cursor
	buf           []byte
	bufStart      int
	bufEnd        int
	chunkSize     uint32
	fileLen       uint64
	numChunks     uint64
	expectedChunk uint64
	skipInFirst   int
	done          bool
	closed        bool
}

func (r *rangeDownloadReader) Read(p []byte) (int, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.closed {
		return 0, r.conn.fail("download", mongo.ErrStreamClosed)
	}
	if r.done {
		return 0, io.EOF
	}
	bytesCopied := 0
	for bytesCopied < len(p) {
		if r.bufStart >= r.bufEnd {
			if err := r.fillBuffer(); err != nil {
				if errors.Is(err, errNoMoreRangeChunks) {
					if bytesCopied == 0 {
						r.done = true
						return 0, io.EOF
					}
					return bytesCopied, nil
				}
				return bytesCopied, err
			}
		}
		n := copy(p[bytesCopied:], r.buf[r.bufStart:r.bufEnd])
		bytesCopied += n
		r.bufStart += n
	}
	return bytesCopied, nil
}

func (r *rangeDownloadReader) fillBuffer() error {
	if !r.cur.Next(r.ctx) {
		r.done = true
		if err := r.cur.Err(); err != nil {
			closeCursor(r.cur)
			r.cur = nil
			return r.conn.fail("download", err)
		}
		if r.expectedChunk != r.numChunks {
			return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "missing chunk %d of %d", r.expectedChunk, r.numChunks)
		}
		return errNoMoreRangeChunks
	}
	nVal, err := r.cur.Current.LookupErr("n")
	if err != nil {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk missing n field")
	}
	idx, ok := bsonUint64(nVal)
	if !ok {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk has invalid n field")
	}
	if idx != r.expectedChunk {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "missing chunk %d (got %d)", r.expectedChunk, idx)
	}
	dataVal, err := r.cur.Current.LookupErr("data")
	if err != nil {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk %d missing data field", idx)
	}
	_, dataBytes, ok := dataVal.BinaryOK()
	if !ok {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk %d data is not binary", idx)
	}

	expectedLen := uint64(r.chunkSize)
	if r.expectedChunk+1 == r.numChunks {
		expectedLen = r.fileLen - r.expectedChunk*uint64(r.chunkSize)
	}
	if uint64(len(dataBytes)) != expectedLen {
		return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk %d length %d does not match expected %d", idx, len(dataBytes), expectedLen)
	}

	copied := copy(r.buf, dataBytes)
	start := 0
	if r.skipInFirst > 0 {
		if r.skipInFirst >= copied {
			return engine.Errorf(engine.KindCorrupt, r.conn.id, "download", "chunk %d shorter than offset", idx)
		}
		start = r.skipInFirst
		r.skipInFirst = 0
	}
	r.bufStart = start
	r.bufEnd = copied
	r.expectedChunk++
	return nil
}

func (r *rangeDownloadReader) Close() error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.closed {
		return nil
	}
	r.closed = true
	if r.cur != nil {
		closeCursor(r.cur)
		r.cur = nil
	}
	return nil
}
