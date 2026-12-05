package mongo

import (
	"context"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"sync"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/readpref"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.GridFS = (*Conn)(nil)

const (
	// Leave room for the chunk document inside MongoDB's 16 MiB BSON limit.
	maxGridFSChunkSize  = (16 << 20) - 4096
	maxCheapBucketCount = 10_000
)

func (c *Conn) gridfsDB(op, database string) (*mongo.Database, error) {
	cl, err := c.live(op)
	if err != nil {
		return nil, err
	}
	if database == "" {
		database = c.defaultDB
	}
	if database == "" {
		return nil, engine.Errorf(engine.KindInvalidConfig, c.id, op, "database is required")
	}
	return cl.Database(database), nil
}

func (c *Conn) gridfsBucket(op, database, bucket string) (*mongo.GridFSBucket, error) {
	db, err := c.gridfsDB(op, database)
	if err != nil {
		return nil, err
	}
	if bucket == "" {
		return nil, engine.Errorf(engine.KindInvalidConfig, c.id, op, "bucket is required")
	}
	return db.GridFSBucket(options.GridFSBucket().SetName(bucket)), nil
}

func detectBuckets(specs []mongo.CollectionSpecification) []string {
	files := map[string]bool{}
	chunks := map[string]bool{}
	for _, s := range specs {
		if s.Type == "view" || strings.HasPrefix(s.Name, "system.") {
			continue
		}
		if prefix, ok := strings.CutSuffix(s.Name, ".files"); ok && prefix != "" {
			files[prefix] = true
		}
		if prefix, ok := strings.CutSuffix(s.Name, ".chunks"); ok && prefix != "" {
			chunks[prefix] = true
		}
	}
	var names []string
	for name := range files {
		if chunks[name] {
			names = append(names, name)
		}
	}
	sort.Strings(names)
	return names
}

func rawIDFilter(field string, id bson.RawValue) bson.D {
	return bson.D{{Key: field, Value: bson.D{{Key: "$eq", Value: id}}}}
}

func bsonUint64(v bson.RawValue) (uint64, bool) {
	switch v.Type {
	case bson.TypeInt64:
		n := v.Int64()
		if n < 0 {
			return 0, false
		}
		return uint64(n), true
	case bson.TypeInt32:
		n := v.Int32()
		if n < 0 {
			return 0, false
		}
		return uint64(n), true
	case bson.TypeDouble:
		d := v.Double()
		if math.IsNaN(d) || math.IsInf(d, 0) || d < 0 || d >= math.Exp2(64) || math.Trunc(d) != d {
			return 0, false
		}
		return uint64(d), true
	default:
		return 0, false
	}
}

func bsonUint32(v bson.RawValue) (uint32, bool) {
	n, ok := bsonUint64(v)
	if !ok || n > math.MaxUint32 {
		return 0, false
	}
	return uint32(n), true
}

func gridFSContentType(raw bson.Raw) string {
	if meta, ok := raw.Lookup("metadata").DocumentOK(); ok {
		if ct, ok := meta.Lookup("contentType").StringValueOK(); ok && ct != "" {
			return ct
		}
	}
	if ct, ok := raw.Lookup("contentType").StringValueOK(); ok {
		return ct
	}
	return ""
}

func decodeGridFSFile(raw bson.Raw) (engine.GridFSFile, error) {
	idVal, err := raw.LookupErr("_id")
	if err != nil {
		return engine.GridFSFile{}, fmt.Errorf("mongo: decode gridfs file _id: %w", err)
	}
	idJSON, err := valueToEJSON(idVal)
	if err != nil {
		return engine.GridFSFile{}, err
	}
	f := engine.GridFSFile{
		ID:          idJSON,
		ContentType: gridFSContentType(raw),
	}
	if name, ok := raw.Lookup("filename").StringValueOK(); ok {
		f.Filename = name
	}
	if n, ok := bsonUint64(raw.Lookup("length")); ok {
		f.Length = n
	}
	if cs, ok := bsonUint32(raw.Lookup("chunkSize")); ok {
		f.ChunkSize = cs
	}
	if ms, ok := raw.Lookup("uploadDate").DateTimeOK(); ok {
		f.UploadDate = time.UnixMilli(ms).UTC()
	}
	if meta, ok := raw.Lookup("metadata").DocumentOK(); ok {
		mJSON, err := toEJSON(meta)
		if err != nil {
			return engine.GridFSFile{}, err
		}
		f.Metadata = mJSON
	}
	return f, nil
}

// ListBuckets implements engine.GridFS.
func (c *Conn) ListBuckets(ctx context.Context, database string) ([]engine.GridFSBucket, error) {
	db, err := c.gridfsDB("list buckets", database)
	if err != nil {
		return nil, err
	}
	specs, err := db.ListCollectionSpecifications(ctx, bson.D{})
	if err != nil {
		return nil, c.fail("list buckets", err)
	}
	names := detectBuckets(specs)
	out := make([]engine.GridFSBucket, len(names))
	for i, name := range names {
		out[i] = engine.GridFSBucket{Name: name}
	}

	sem := make(chan struct{}, 8)
	var wg sync.WaitGroup
	for i := range out {
		wg.Add(1)
		sem <- struct{}{}
		go func(b *engine.GridFSBucket) {
			defer wg.Done()
			defer func() { <-sem }()
			defer func() { _ = recover() }()
			cctx, cancel := context.WithTimeout(ctx, 2*time.Second)
			defer cancel()
			files := db.Collection(b.Name + ".files")
			n, err := files.EstimatedDocumentCount(cctx)
			if err != nil || n < 0 {
				return
			}
			b.FileCountEstimate = uint64(n)
			if b.FileCountEstimate > maxCheapBucketCount {
				return
			}
			cur, err := files.Aggregate(cctx, mongo.Pipeline{{{Key: "$group", Value: bson.D{
				{Key: "_id", Value: nil},
				{Key: "total", Value: bson.D{{Key: "$sum", Value: "$length"}}},
			}}}})
			if err != nil {
				return
			}
			defer closeCursor(cur)
			if cur.Next(cctx) {
				if total, ok := bsonUint64(cur.Current.Lookup("total")); ok {
					b.TotalBytes = &total
				}
				return
			}
			if cur.Err() == nil {
				var zero uint64
				b.TotalBytes = &zero
			}
		}(&out[i])
	}
	wg.Wait()
	return out, nil
}

// ListFiles implements engine.GridFS.
func (c *Conn) ListFiles(ctx context.Context, opt engine.GridFSListOptions, sink engine.GridFSFileSink) error {
	b, err := c.gridfsBucket("list files", opt.Database, opt.Bucket)
	if err != nil {
		return err
	}
	filter, err := optionalDoc(opt.Filter, engine.InputFilter)
	if err != nil {
		return c.parseErr(err)
	}
	if filter == nil {
		filter = bson.Raw{5, 0, 0, 0, 0}
	}
	sortDoc, err := optionalDoc(opt.Sort, engine.InputSort)
	if err != nil {
		return c.parseErr(err)
	}
	batch := int(opt.BatchSize)
	if batch <= 0 {
		batch = engine.MaxDocBatch
	}
	batch = min(batch, 5000)

	ctx, cancel := withTimeout(ctx, opt.MaxTimeMS)
	defer cancel()

	cur, err := openGridFSFilesCursor(ctx, b, filter, sortDoc, opt.Skip, opt.Limit, batch)
	if err != nil {
		return c.fail("list files", err)
	}
	defer closeCursor(cur)

	files := make([]engine.GridFSFile, 0, batch)
	size := 0
	flush := func() error {
		if len(files) == 0 {
			return nil
		}
		err := sink.Batch(files)
		files, size = files[:0], 0
		return err
	}
	for cur.Next(ctx) {
		f, err := decodeGridFSFile(cur.Current)
		if err != nil {
			return relabel(&engine.Error{Kind: engine.KindServer, Op: "list files", Msg: err.Error(), Err: err}, c.id)
		}
		files = append(files, f)
		size += len(f.ID) + len(f.Filename) + len(f.ContentType) + len(f.Metadata) + 64
		if len(files) >= batch || size >= engine.MaxDocBatchBytes {
			if err := flush(); err != nil {
				if errors.Is(err, engine.ErrStopDocs) {
					return nil
				}
				return err
			}
		}
	}
	if err := cur.Err(); err != nil {
		return c.fail("list files", err)
	}
	if err := flush(); err != nil && !errors.Is(err, engine.ErrStopDocs) {
		return err
	}
	return nil
}

func openGridFSFilesCursor(ctx context.Context, b *mongo.GridFSBucket, filter, sortDoc bson.Raw, skip, limit uint64, batch int) (*mongo.Cursor, error) {
	if skip <= math.MaxInt32 && limit <= math.MaxInt32 {
		fo := options.GridFSFind().SetBatchSize(int32(batch)) //nolint:gosec // batch <= 5000
		if sortDoc != nil {
			fo.SetSort(sortDoc)
		}
		if skip > 0 {
			fo.SetSkip(int32(skip))
		}
		if limit > 0 {
			fo.SetLimit(int32(limit))
		}
		cur, err := b.Find(ctx, filter, fo)
		if err != nil {
			return nil, fmt.Errorf("mongo: list gridfs files: %w", err)
		}
		return cur, nil
	}
	fo := options.Find().SetBatchSize(int32(batch)) //nolint:gosec // batch <= 5000
	if sortDoc != nil {
		fo.SetSort(sortDoc)
	}
	if skip > 0 {
		fo.SetSkip(int64(skip)) //nolint:gosec // bounded by server int64 range
	}
	if limit > 0 {
		fo.SetLimit(int64(limit)) //nolint:gosec // bounded by server int64 range
	}
	cur, err := b.GetFilesCollection().Find(ctx, filter, fo)
	if err != nil {
		return nil, fmt.Errorf("mongo: list gridfs files: %w", err)
	}
	return cur, nil
}

func prepareGridFSIndexes(ctx context.Context, b *mongo.GridFSBucket) error {
	files := b.GetFilesCollection()
	primary := files.Clone(options.Collection().SetReadPreference(readpref.Primary()))
	_, err := primary.FindOne(ctx, bson.D{}, options.FindOne().SetProjection(bson.D{{Key: "_id", Value: 1}})).Raw()
	if !errors.Is(err, mongo.ErrNoDocuments) {
		if err != nil {
			return fmt.Errorf("check gridfs files: %w", err)
		}
		return nil
	}
	for _, index := range []struct {
		collection *mongo.Collection
		keys       bson.D
		unique     bool
	}{
		{files, bson.D{{Key: "filename", Value: int32(1)}, {Key: "uploadDate", Value: int32(1)}}, false},
		{b.GetChunksCollection(), bson.D{{Key: "files_id", Value: int32(1)}, {Key: "n", Value: int32(1)}}, true},
	} {
		cursor, err := index.collection.Indexes().List(ctx)
		if err != nil {
			return fmt.Errorf("list gridfs indexes: %w", err)
		}
		found := false
		for cursor.Next(ctx) {
			var doc struct {
				Key bson.D `bson:"key"`
			}
			if err := cursor.Decode(&doc); err != nil {
				closeCursor(cursor)
				return fmt.Errorf("decode gridfs index: %w", err)
			}
			if len(doc.Key) == len(index.keys) {
				found = true
				for i, key := range doc.Key {
					if key.Key != index.keys[i].Key || !numericIndexOne(key.Value) {
						found = false
						break
					}
				}
				if found {
					break
				}
			}
		}
		if err := cursor.Err(); err != nil {
			closeCursor(cursor)
			return fmt.Errorf("read gridfs indexes: %w", err)
		}
		closeCursor(cursor)
		if !found {
			model := mongo.IndexModel{Keys: index.keys}
			if index.unique {
				model.Options = options.Index().SetUnique(true)
			}
			if _, err := index.collection.Indexes().CreateOne(ctx, model); err != nil {
				return fmt.Errorf("create gridfs index: %w", err)
			}
		}
	}
	return nil
}

func numericIndexOne(value any) bool {
	switch n := value.(type) {
	case int32:
		return n == 1
	case int64:
		return n == 1
	case float64:
		return n == 1
	default:
		return false
	}
}

// DeleteFile implements engine.GridFS.
func (c *Conn) DeleteFile(ctx context.Context, database, bucket string, id engine.Document) error {
	b, err := c.gridfsBucket("delete", database, bucket)
	if err != nil {
		return err
	}
	idv, err := parseValue(id, engine.InputDocument)
	if err != nil {
		return c.parseErr(err)
	}
	if err := b.Delete(ctx, idv); err != nil {
		return c.fail("delete", err)
	}
	return nil
}

// RenameFile implements engine.GridFS.
func (c *Conn) RenameFile(ctx context.Context, database, bucket string, id engine.Document, filename string) error {
	b, err := c.gridfsBucket("rename", database, bucket)
	if err != nil {
		return err
	}
	if filename == "" {
		return engine.Errorf(engine.KindInvalidConfig, c.id, "rename", "filename is required")
	}
	idv, err := parseValue(id, engine.InputDocument)
	if err != nil {
		return c.parseErr(err)
	}
	if err := b.Rename(ctx, idv, filename); err != nil {
		return c.fail("rename", err)
	}
	return nil
}
