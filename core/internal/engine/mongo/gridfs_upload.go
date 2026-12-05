package mongo

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"math"
	"strings"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	gridfsCleanupTimeout   = 10 * time.Second
	gridfsUploadBatchBytes = 2 << 20
	defaultGridFSChunkSize = 255 << 10
)

func buildUploadMetadata(metaEJSON, contentType string) (bson.D, error) {
	var doc bson.D
	if strings.TrimSpace(metaEJSON) != "" {
		raw, err := parseDocument(metaEJSON, false, engine.InputDocument)
		if err != nil {
			return nil, err
		}
		if err := bson.Unmarshal(raw, &doc); err != nil {
			return nil, &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: engine.InputDocument,
				Msg: err.Error(), Err: err}
		}
	}
	if contentType != "" {
		replaced := false
		for i := range doc {
			if doc[i].Key == "contentType" {
				doc[i].Value = contentType
				replaced = true
				break
			}
		}
		if !replaced {
			doc = append(doc, bson.E{Key: "contentType", Value: contentType})
		}
	}
	if len(doc) == 0 {
		return nil, nil
	}
	return doc, nil
}

func readGridFSChunk(ctx context.Context, r io.Reader, data []byte) (int, bool, error) {
	total, emptyReads := 0, 0
	for total < len(data) {
		if err := ctx.Err(); err != nil {
			return 0, false, fmt.Errorf("gridfs upload context: %w", err)
		}
		n, err := r.Read(data[total:])
		total += n
		if errors.Is(err, io.EOF) {
			return total, true, nil
		}
		if err != nil {
			if ctxErr := ctx.Err(); ctxErr != nil {
				return 0, false, fmt.Errorf("gridfs upload context: %w", ctxErr)
			}
			return 0, false, fmt.Errorf("read gridfs chunk: %w", err)
		}
		if n == 0 {
			emptyReads++
			if emptyReads >= 100 {
				return 0, false, fmt.Errorf("read gridfs chunk: %w", io.ErrNoProgress)
			}
		} else {
			emptyReads = 0
		}
	}
	return total, false, nil
}

func writeGridFSChunks(ctx context.Context, chunks *mongo.Collection, fileID bson.ObjectID, chunkSize int, r io.Reader) (int64, error) {
	batchChunks := max(1, gridfsUploadBatchBytes/chunkSize)
	buffer := make([]byte, batchChunks*chunkSize)
	docs := make([]any, 0, batchChunks)
	var length int64
	var sequence int64
	for {
		if err := ctx.Err(); err != nil {
			return 0, fmt.Errorf("gridfs upload context: %w", err)
		}
		data := buffer[len(docs)*chunkSize : (len(docs)+1)*chunkSize]
		n, done, err := readGridFSChunk(ctx, r, data)
		if err != nil {
			return 0, err
		}
		if n > 0 {
			if sequence > math.MaxInt32 {
				return 0, fmt.Errorf("gridfs: too many chunks")
			}
			docs = append(docs, bson.D{
				{Key: "_id", Value: bson.NewObjectID()}, {Key: "files_id", Value: fileID},
				{Key: "n", Value: int32(sequence)}, {Key: "data", Value: bson.Binary{Subtype: 0, Data: data[:n]}},
			})
			sequence++
			length += int64(n)
		}
		if len(docs) == batchChunks || done {
			if len(docs) > 0 {
				if _, writeErr := chunks.InsertMany(ctx, docs); writeErr != nil {
					return 0, fmt.Errorf("insert gridfs chunks: %w", writeErr)
				}
				docs = docs[:0]
			}
		}
		if done {
			return length, nil
		}
	}
}

// Upload implements engine.GridFS.
func (c *Conn) Upload(ctx context.Context, u engine.GridFSUpload, r io.Reader) (engine.GridFSFile, error) {
	b, err := c.gridfsBucket("upload", u.Database, u.Bucket)
	if err != nil {
		return engine.GridFSFile{}, err
	}
	if u.Filename == "" {
		return engine.GridFSFile{}, engine.Errorf(engine.KindInvalidConfig, c.id, "upload", "filename is required")
	}
	if u.ChunkSizeBytes > maxGridFSChunkSize {
		return engine.GridFSFile{}, engine.Errorf(engine.KindInvalidConfig, c.id, "upload", "chunk size %d exceeds maximum %d", u.ChunkSizeBytes, maxGridFSChunkSize)
	}
	if r == nil {
		r = bytes.NewReader(nil)
	}

	var replaceID bson.RawValue
	hasReplace := strings.TrimSpace(u.ReplaceID) != ""
	if hasReplace {
		replaceID, err = parseValue(strings.TrimSpace(u.ReplaceID), engine.InputDocument)
		if err != nil {
			return engine.GridFSFile{}, c.parseErr(err)
		}
	}

	meta, err := buildUploadMetadata(u.Metadata, u.ContentType)
	if err != nil {
		return engine.GridFSFile{}, c.parseErr(err)
	}

	fileID := bson.NewObjectID()
	chunkSize := int(u.ChunkSizeBytes)
	if chunkSize == 0 {
		chunkSize = defaultGridFSChunkSize
	}
	if err := prepareGridFSIndexes(ctx, b); err != nil {
		return engine.GridFSFile{}, c.fail("upload", err)
	}
	cleanup := func() {
		cleanCtx, cancel := context.WithTimeout(context.Background(), gridfsCleanupTimeout)
		defer cancel()
		_, _ = b.GetChunksCollection().DeleteMany(cleanCtx, bson.D{{Key: "files_id", Value: fileID}})
		_, _ = b.GetFilesCollection().DeleteOne(cleanCtx, bson.D{{Key: "_id", Value: fileID}})
	}
	length, err := writeGridFSChunks(ctx, b.GetChunksCollection(), fileID, chunkSize, r)
	if err != nil {
		cleanup()
		return engine.GridFSFile{}, c.fail("upload", err)
	}
	uploadDate := bson.NewDateTimeFromTime(time.Now())
	fileDoc := bson.D{
		{Key: "_id", Value: fileID},
		{Key: "length", Value: length},
		{Key: "chunkSize", Value: int32(chunkSize)},
		{Key: "uploadDate", Value: uploadDate},
		{Key: "filename", Value: u.Filename},
	}
	if meta != nil {
		fileDoc = append(fileDoc, bson.E{Key: "metadata", Value: meta})
	}
	if _, err := b.GetFilesCollection().InsertOne(ctx, fileDoc); err != nil {
		cleanup()
		return engine.GridFSFile{}, c.fail("upload", err)
	}

	file := engine.GridFSFile{
		ID:          fmt.Sprintf(`{"$oid":"%s"}`, fileID.Hex()),
		Filename:    u.Filename,
		Length:      uint64(length), //nolint:gosec // length is non-negative
		ChunkSize:   uint32(chunkSize),
		UploadDate:  time.UnixMilli(int64(uploadDate)).UTC(),
		ContentType: metadataContentType(meta),
	}
	if meta != nil {
		mJSON, err := CanonicalEJSON(meta)
		if err != nil {
			return engine.GridFSFile{}, c.fail("upload", err)
		}
		file.Metadata = mJSON
	}

	if hasReplace {
		if derr := b.Delete(ctx, replaceID); derr != nil && !errors.Is(derr, mongo.ErrFileNotFound) {
			return file, c.fail("upload", derr)
		}
	}
	return file, nil
}

func metadataContentType(meta bson.D) string {
	for _, e := range meta {
		if e.Key == "contentType" {
			if ct, ok := e.Value.(string); ok {
				return ct
			}
			return ""
		}
	}
	return ""
}
