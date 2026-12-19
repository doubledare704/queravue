package mongo

import (
	"container/heap"
	"encoding/base64"
	"encoding/json"
	"errors"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func pageSize(p engine.PageQuery) int {
	if p.Size <= 0 {
		return engine.DefaultPageSize
	}
	return min(p.Size, engine.MaxPageSize)
}

func encodeOpaqueToken[K any](k K) string {
	b, err := json.Marshal(k)
	if err != nil {
		return ""
	}
	return base64.RawURLEncoding.EncodeToString(b)
}

func decodeOpaqueToken[K any](token string) (K, bool, error) {
	var k K
	if token == "" {
		return k, false, nil
	}
	b, err := base64.RawURLEncoding.DecodeString(token)
	if err != nil {
		return k, false, errors.New("invalid page token")
	}
	if err := json.Unmarshal(b, &k); err != nil {
		return k, false, errors.New("invalid page token")
	}
	return k, true, nil
}

type windowEntry[T, K any] struct {
	val T
	key K
}

type maxHeap[T, K any] struct {
	items []windowEntry[T, K]
	cmp   func(a, b K) int
}

func (h maxHeap[T, K]) Len() int           { return len(h.items) }
func (h maxHeap[T, K]) Less(i, j int) bool { return h.cmp(h.items[i].key, h.items[j].key) > 0 }
func (h maxHeap[T, K]) Swap(i, j int)      { h.items[i], h.items[j] = h.items[j], h.items[i] }
func (h *maxHeap[T, K]) Push(x any)        { h.items = append(h.items, x.(windowEntry[T, K])) }
func (h *maxHeap[T, K]) Pop() any {
	n := len(h.items)
	item := h.items[n-1]
	var zero windowEntry[T, K]
	h.items[n-1] = zero
	h.items = h.items[:n-1]
	return item
}

// topWindow keeps only the smallest limit items whose key is strictly greater than after.
type topWindow[T, K any] struct {
	limit    int
	hasAfter bool
	after    K
	keyOf    func(T) K
	h        maxHeap[T, K]
}

func newTopWindow[T, K any](limit int, after K, hasAfter bool, keyOf func(T) K, cmp func(a, b K) int) *topWindow[T, K] {
	return &topWindow[T, K]{limit: limit, after: after, hasAfter: hasAfter, keyOf: keyOf, h: maxHeap[T, K]{cmp: cmp}}
}

func (w *topWindow[T, K]) add(v T) {
	k := w.keyOf(v)
	if w.hasAfter && w.h.cmp(k, w.after) <= 0 {
		return
	}
	if w.h.Len() < w.limit {
		heap.Push(&w.h, windowEntry[T, K]{val: v, key: k})
		return
	}
	if w.h.cmp(k, w.h.items[0].key) < 0 {
		w.h.items[0] = windowEntry[T, K]{val: v, key: k}
		heap.Fix(&w.h, 0)
	}
}

func (w *topWindow[T, K]) sorted() []T {
	slices.SortFunc(w.h.items, func(a, b windowEntry[T, K]) int {
		return w.h.cmp(a.key, b.key)
	})
	out := make([]T, len(w.h.items))
	for i, it := range w.h.items {
		out[i] = it.val
	}
	return out
}
