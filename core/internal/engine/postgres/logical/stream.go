package logical

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgproto3"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine"
)

const receivePollTimeout = 200 * time.Millisecond

// Stream starts logical replication from checkpoint `from` and calls emit once
// per committed non-empty source transaction in commit order.
func (s *Source) Stream(ctx context.Context, spec changesource.Spec, from changesource.Checkpoint, emit func(changesource.Transaction) error) error {
	handle := SlotName(spec.Handle)

	var startLSN pglogrepl.LSN
	if from != "" {
		parsed, err := pglogrepl.ParseLSN(string(from))
		if err != nil {
			return engine.Errorf(engine.KindInvalidConfig, engineID, "stream", "invalid checkpoint LSN %q", from)
		}
		startLSN = parsed
	}

	repl, err := s.takeOrOpenReplConn(ctx)
	if err != nil {
		return err
	}

	lastSentAck := startLSN
	if uint64(startLSN) > s.ackLSN.Load() {
		s.ackLSN.Store(uint64(startLSN))
	}
	defer func() {
		// Flush any final target-committed LSN before closing the stream socket.
		if acked := pglogrepl.LSN(s.ackLSN.Load()); acked > lastSentAck {
			ackCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
			_ = sendStatus(ackCtx, repl, acked)
			cancel()
		}
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		_ = repl.Close(closeCtx)
		cancel()
	}()

	err = pglogrepl.StartReplication(ctx, repl, handle, startLSN, pglogrepl.StartReplicationOptions{
		PluginArgs: []string{
			"proto_version '1'",
			fmt.Sprintf("publication_names '%s'", handle),
		},
	})
	if err != nil {
		if isLostSlotError(err) {
			return changesource.ErrRecopyRequired
		}
		return classifyPG(engineID, "start replication", err, s.cfg.Secret)
	}

	// Relation messages are resent per connection; never share across reconnects.
	rels := make(map[uint32]*relationInfo)
	dec := newDecoder()
	expected, keys := s.snapshotMetadata()
	maxTxChanges := s.cfg.MaxTxChanges
	if maxTxChanges <= 0 {
		maxTxChanges = defaultMaxTxChanges
	}

	var txChanges []changesource.Change
	var txCommitTime time.Time
	lastEmittedLSN := startLSN
	inTx := false

	for {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("postgres: stream context: %w", err)
		}
		if acked := pglogrepl.LSN(s.ackLSN.Load()); acked > lastSentAck {
			if err := sendStatus(ctx, repl, acked); err != nil {
				return classifyPG(engineID, "standby status update", err, s.cfg.Secret)
			}
			lastSentAck = acked
		}

		rctx, cancel := context.WithTimeout(ctx, receivePollTimeout)
		raw, err := repl.ReceiveMessage(rctx)
		cancel()
		if err != nil {
			if pgconn.Timeout(err) && ctx.Err() == nil {
				continue
			}
			if cerr := ctx.Err(); cerr != nil {
				return fmt.Errorf("postgres: stream context: %w", cerr)
			}
			return classifyPG(engineID, "receive replication message", err, s.cfg.Secret)
		}

		if pgErr, ok := raw.(*pgproto3.ErrorResponse); ok {
			err := &pgconn.PgError{Code: pgErr.Code, Message: pgErr.Message}
			if isLostSlotError(err) {
				return changesource.ErrRecopyRequired
			}
			return classifyPG(engineID, "replication stream error", err, s.cfg.Secret)
		}

		cd, ok := raw.(*pgproto3.CopyData)
		if !ok || len(cd.Data) == 0 {
			continue
		}

		switch cd.Data[0] {
		case pglogrepl.PrimaryKeepaliveMessageByteID:
			ka, err := pglogrepl.ParsePrimaryKeepaliveMessage(cd.Data[1:])
			if err != nil {
				return fmt.Errorf("postgres: parse keepalive: %w", err)
			}
			if ka.ReplyRequested {
				ack := pglogrepl.LSN(s.ackLSN.Load())
				if ack < lastSentAck {
					ack = lastSentAck
				}
				// Advance past filtered/other-table WAL when no emitted work is pending.
				if !inTx && ack >= lastEmittedLSN && ka.ServerWALEnd > ack {
					ack = ka.ServerWALEnd
					s.advanceAckLSN(ack)
				}
				if err := sendStatus(ctx, repl, ack); err != nil {
					return classifyPG(engineID, "standby keepalive reply", err, s.cfg.Secret)
				}
				lastSentAck = ack
			}

		case pglogrepl.XLogDataByteID:
			xld, err := pglogrepl.ParseXLogData(cd.Data[1:])
			if err != nil {
				return fmt.Errorf("postgres: parse xlog data: %w", err)
			}
			msg, err := pglogrepl.Parse(xld.WALData)
			if err != nil {
				return fmt.Errorf("postgres: parse pgoutput message: %w", err)
			}
			switch m := msg.(type) {
			case *pglogrepl.BeginMessage:
				txChanges = txChanges[:0]
				txCommitTime = m.CommitTime
				inTx = true

			case *pglogrepl.RelationMessage:
				rel := relationFromMsg(m)
				if err := validateRelation(rel, rels[m.RelationID], expected[rel.Table]); err != nil {
					return err
				}
				rels[m.RelationID] = rel

			case *pglogrepl.InsertMessage:
				if len(txChanges) >= maxTxChanges {
					return fmt.Errorf("%w (%d changes)", ErrTransactionTooLarge, maxTxChanges)
				}
				rel, ok := rels[m.RelationID]
				if !ok {
					return fmt.Errorf("postgres: insert for unknown relation %d", m.RelationID)
				}
				ch, err := dec.decodeInsert(rel, m, keys[rel.Table])
				if err != nil {
					return err
				}
				txChanges = append(txChanges, ch)

			case *pglogrepl.UpdateMessage:
				if len(txChanges) >= maxTxChanges {
					return fmt.Errorf("%w (%d changes)", ErrTransactionTooLarge, maxTxChanges)
				}
				rel, ok := rels[m.RelationID]
				if !ok {
					return fmt.Errorf("postgres: update for unknown relation %d", m.RelationID)
				}
				ch, err := dec.decodeUpdate(rel, m, keys[rel.Table])
				if err != nil {
					return err
				}
				txChanges = append(txChanges, ch)

			case *pglogrepl.DeleteMessage:
				if len(txChanges) >= maxTxChanges {
					return fmt.Errorf("%w (%d changes)", ErrTransactionTooLarge, maxTxChanges)
				}
				rel, ok := rels[m.RelationID]
				if !ok {
					return fmt.Errorf("postgres: delete for unknown relation %d", m.RelationID)
				}
				ch, err := dec.decodeDelete(rel, m, keys[rel.Table])
				if err != nil {
					return err
				}
				txChanges = append(txChanges, ch)

			case *pglogrepl.TruncateMessage:
				for _, rid := range m.RelationIDs {
					if len(txChanges) >= maxTxChanges {
						return fmt.Errorf("%w (%d changes)", ErrTransactionTooLarge, maxTxChanges)
					}
					rel, ok := rels[rid]
					if !ok {
						return fmt.Errorf("postgres: truncate for unknown relation %d", rid)
					}
					txChanges = append(txChanges, changesource.Change{
						Op:    changesource.OpTruncate,
						Table: rel.Table,
					})
				}

			case *pglogrepl.CommitMessage:
				inTx = false
				if len(txChanges) > 0 {
					batch := make([]changesource.Change, len(txChanges))
					copy(batch, txChanges)
					commitTime := m.CommitTime
					if commitTime.IsZero() {
						commitTime = txCommitTime
					}
					lastEmittedLSN = m.TransactionEndLSN
					if err := emit(changesource.Transaction{
						Changes:    batch,
						End:        changesource.Checkpoint(m.TransactionEndLSN.String()),
						CommitTime: commitTime,
					}); err != nil {
						return err
					}
					if acked := pglogrepl.LSN(s.ackLSN.Load()); acked > lastSentAck {
						if err := sendStatus(ctx, repl, acked); err != nil {
							return classifyPG(engineID, "standby status update", err, s.cfg.Secret)
						}
						lastSentAck = acked
					}
				}
				txChanges = txChanges[:0]
			}
		}
	}
}

func (s *Source) takeOrOpenReplConn(ctx context.Context) (*pgconn.PgConn, error) {
	s.mu.Lock()
	if s.closed {
		s.mu.Unlock()
		return nil, engine.Errorf(engine.KindConnectionLost, engineID, "stream", "source is closed")
	}
	repl := s.repl
	s.repl = nil
	s.mu.Unlock()
	if repl != nil && !repl.IsClosed() {
		return repl, nil
	}
	return s.openReplConn(ctx)
}

func (s *Source) snapshotMetadata() (map[changesource.Table][]string, map[changesource.Table][]string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	exp := make(map[changesource.Table][]string, len(s.expectedCols))
	for k, v := range s.expectedCols {
		exp[k] = append([]string(nil), v...)
	}
	keys := make(map[changesource.Table][]string, len(s.tableKeys))
	for k, v := range s.tableKeys {
		keys[k] = append([]string(nil), v...)
	}
	return exp, keys
}

func (s *Source) advanceAckLSN(lsn pglogrepl.LSN) {
	for {
		cur := s.ackLSN.Load()
		if uint64(lsn) <= cur {
			return
		}
		if s.ackLSN.CompareAndSwap(cur, uint64(lsn)) {
			return
		}
	}
}

func sendStatus(ctx context.Context, repl *pgconn.PgConn, lsn pglogrepl.LSN) error {
	if err := pglogrepl.SendStandbyStatusUpdate(ctx, repl, pglogrepl.StandbyStatusUpdate{
		WALWritePosition: lsn,
		WALFlushPosition: lsn,
		WALApplyPosition: lsn,
	}); err != nil {
		return fmt.Errorf("postgres: send standby status update: %w", err)
	}
	return nil
}

func isLostSlotError(err error) bool {
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) {
		return false
	}
	// 42704 = undefined_object (slot missing), 55000 = object_not_in_prerequisite_state (invalidated).
	return pgErr.Code == "42704" || pgErr.Code == "55000"
}
