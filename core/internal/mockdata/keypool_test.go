package mockdata

import (
	"math/rand/v2"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestKeyPoolCapsAndReservoirSamplesDeterministically(t *testing.T) {
	const poolCap = 500
	const total = poolCap * 4

	fill := func() *KeyPool {
		p := &KeyPool{cap: poolCap}
		for i := range total {
			p.Add(engine.Int(int64(i)))
		}
		return p
	}

	p1 := fill()
	p2 := fill()

	if p1.Len() != poolCap {
		t.Fatalf("Len() = %d, want %d", p1.Len(), poolCap)
	}

	var early, late int
	for i := range poolCap {
		if p1.ints[i] != p2.ints[i] {
			t.Fatalf("reservoir sample not deterministic at %d: %d vs %d", i, p1.ints[i], p2.ints[i])
		}
		if p1.ints[i] < poolCap {
			early++
		} else {
			late++
		}
	}
	if early == 0 || late == 0 {
		t.Fatalf("expected reservoir sample across early and late keys, got early=%d late=%d", early, late)
	}

	rng := rand.New(rand.NewPCG(1, 2))
	for range 100 {
		v, ok := p1.Pick(rng)
		if !ok || v.Kind != engine.VInt || v.Int < 0 || v.Int >= total {
			t.Fatalf("Pick() = %+v, %v", v, ok)
		}
	}
}

func TestKeyPoolDefaultCapBoundsGrowth(t *testing.T) {
	p := &KeyPool{}
	for i := range DefaultExistingKeySampleCap * 2 {
		p.Add(engine.Int(int64(i)))
	}
	if p.Len() != DefaultExistingKeySampleCap {
		t.Fatalf("Len() = %d, want %d", p.Len(), DefaultExistingKeySampleCap)
	}
}

func TestKeyPoolReservoirSpillsMixedTypes(t *testing.T) {
	p := &KeyPool{cap: 16}
	for i := range 16 {
		p.Add(engine.Int(int64(i)))
	}
	for i := range 200 {
		p.Add(engine.Text("k" + string(rune('a'+i%26))))
	}
	if p.Len() != 16 {
		t.Fatalf("Len() = %d, want 16", p.Len())
	}
	if len(p.vals) != 16 || len(p.ints) != 0 || len(p.strs) != 0 {
		t.Fatalf("expected spill to vals, got ints=%d strs=%d vals=%d", len(p.ints), len(p.strs), len(p.vals))
	}
}
