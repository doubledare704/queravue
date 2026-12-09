package logical

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"os"
)

const (
	defaultSpillThreshold = 4 << 20
	defaultMaxTxBytes     = 4 << 30
	spillFilePattern      = "queravue-sync-tx-*.spill"
)

// txBuffer holds the raw pgoutput messages of one open source transaction:
// in memory up to spillThreshold, then in a temporary file.
type txBuffer struct {
	spillDir       string
	spillThreshold int
	maxBytes       int64

	memory  bytes.Buffer
	file    *os.File
	writer  *bufio.Writer
	records int
	bytes   int64
}

func newTxBuffer(spillDir string, spillThreshold int, maxBytes int64) *txBuffer {
	return &txBuffer{spillDir: spillDir, spillThreshold: spillThreshold, maxBytes: maxBytes}
}

func (b *txBuffer) len() int { return b.records }

func (b *txBuffer) add(message []byte) error {
	b.bytes += int64(len(message))
	if b.bytes > b.maxBytes {
		return fmt.Errorf("%w (%d bytes)", ErrTransactionTooLarge, b.maxBytes)
	}
	var prefix [binary.MaxVarintLen64]byte
	prefixLen := binary.PutUvarint(prefix[:], uint64(len(message)))
	var out io.Writer = &b.memory
	if b.file != nil {
		out = b.writer
	}
	if _, err := out.Write(prefix[:prefixLen]); err != nil {
		return fmt.Errorf("postgres: buffer transaction: %w", err)
	}
	if _, err := out.Write(message); err != nil {
		return fmt.Errorf("postgres: buffer transaction: %w", err)
	}
	b.records++
	if b.file == nil && b.memory.Len() > b.spillThreshold {
		return b.spill()
	}
	return nil
}

func (b *txBuffer) spill() error {
	file, err := os.CreateTemp(b.spillDir, spillFilePattern)
	if err != nil {
		return fmt.Errorf("postgres: spill transaction: %w", err)
	}
	b.file = file
	b.writer = bufio.NewWriterSize(file, 64<<10)
	if _, err := b.writer.Write(b.memory.Bytes()); err != nil {
		return fmt.Errorf("postgres: spill transaction: %w", err)
	}
	b.memory = bytes.Buffer{}
	return nil
}

// replay calls fn with every buffered message in order; each message is a fresh slice.
func (b *txBuffer) replay(fn func(message []byte) error) error {
	var source io.Reader = bytes.NewReader(b.memory.Bytes())
	if b.file != nil {
		if err := b.writer.Flush(); err != nil {
			return fmt.Errorf("postgres: replay transaction: %w", err)
		}
		if _, err := b.file.Seek(0, io.SeekStart); err != nil {
			return fmt.Errorf("postgres: replay transaction: %w", err)
		}
		source = b.file
	}
	reader := bufio.NewReaderSize(source, 64<<10)
	for {
		size, err := binary.ReadUvarint(reader)
		if errors.Is(err, io.EOF) {
			return nil
		}
		if err != nil {
			return fmt.Errorf("postgres: replay transaction: %w", err)
		}
		message := make([]byte, size)
		if _, err := io.ReadFull(reader, message); err != nil {
			return fmt.Errorf("postgres: replay transaction: %w", err)
		}
		if err := fn(message); err != nil {
			return err
		}
	}
}

// reset empties the buffer and deletes any spill file, ready for the next transaction.
func (b *txBuffer) reset() {
	if b.file != nil {
		name := b.file.Name()
		_ = b.file.Close()
		_ = os.Remove(name)
	}
	b.file, b.writer = nil, nil
	b.memory.Reset()
	b.records, b.bytes = 0, 0
}
