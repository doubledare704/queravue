package logical

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pglogrepl"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

const (
	replayChunkChanges = 1000
	replayChunkBytes   = 8 << 20
)

// emitBuffered decodes a committed transaction in bounded chunks. Every chunk
// but the last has no End, so consumers do not store a checkpoint before the commit boundary.
func emitBuffered(ctx context.Context, buf *txBuffer, rels map[uint32]*relationInfo, dec *decoder, keys map[changesource.Table][]string, end changesource.Checkpoint, commitTime time.Time, emit func(changesource.Transaction) error) error {
	var chunk []changesource.Change
	chunkBytes, seen := 0, 0
	err := buf.replay(func(raw []byte) error {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("postgres: stream context: %w", err)
		}
		changes, err := decodeBuffered(raw, rels, dec, keys)
		if err != nil {
			return err
		}
		seen++
		chunk = append(chunk, changes...)
		chunkBytes += len(raw)
		if seen < buf.len() && (len(chunk) >= replayChunkChanges || chunkBytes >= replayChunkBytes) {
			err := emit(changesource.Transaction{Changes: chunk, CommitTime: commitTime, Bytes: chunkBytes})
			chunk, chunkBytes = nil, 0
			return err
		}
		return nil
	})
	if err != nil {
		return err
	}
	return emit(changesource.Transaction{Changes: chunk, End: end, CommitTime: commitTime, Bytes: chunkBytes})
}

func decodeBuffered(raw []byte, rels map[uint32]*relationInfo, dec *decoder, keys map[changesource.Table][]string) ([]changesource.Change, error) {
	msg, err := pglogrepl.Parse(raw)
	if err != nil {
		return nil, fmt.Errorf("postgres: parse pgoutput message: %w", err)
	}
	relation := func(id uint32) (*relationInfo, error) {
		rel, ok := rels[id]
		if !ok {
			return nil, fmt.Errorf("postgres: change for unknown relation %d", id)
		}
		return rel, nil
	}
	var (
		rel *relationInfo
		ch  changesource.Change
	)
	switch m := msg.(type) {
	case *pglogrepl.InsertMessage:
		if rel, err = relation(m.RelationID); err == nil {
			ch, err = dec.decodeInsert(rel, m, keys[rel.Table])
		}
	case *pglogrepl.UpdateMessage:
		if rel, err = relation(m.RelationID); err == nil {
			ch, err = dec.decodeUpdate(rel, m, keys[rel.Table])
		}
	case *pglogrepl.DeleteMessage:
		if rel, err = relation(m.RelationID); err == nil {
			ch, err = dec.decodeDelete(rel, m, keys[rel.Table])
		}
	case *pglogrepl.TruncateMessage:
		changes := make([]changesource.Change, 0, len(m.RelationIDs))
		for _, id := range m.RelationIDs {
			if rel, err = relation(id); err != nil {
				return nil, err
			}
			changes = append(changes, changesource.Change{Op: changesource.OpTruncate, Table: rel.Table})
		}
		return changes, nil
	default:
		return nil, fmt.Errorf("postgres: unexpected buffered message %T", msg)
	}
	if err != nil {
		return nil, err
	}
	return []changesource.Change{ch}, nil
}
