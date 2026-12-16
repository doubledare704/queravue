package assistant

import (
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func BenchmarkBuild500Tables(b *testing.B) {
	cat := fixture500()
	q := Question{Task: queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY, Prompt: "total of orders per customer", Query: "SELECT * FROM orders"}
	b.ReportAllocs()
	for b.Loop() {
		Build(cat, q, Scrubber{})
	}
}
