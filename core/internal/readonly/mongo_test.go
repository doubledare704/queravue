package readonly

import "testing"

func TestForbiddenMongoOperator(t *testing.T) {
	for _, op := range []string{"$out", "$merge", "$function", "$accumulator", "$where"} {
		if got := ForbiddenMongoOperator(`[{"$match":{}},{"` + op + `":"x"}]`); got != op {
			t.Errorf("operator %s: got %q", op, got)
		}
	}
	if got := ForbiddenMongoOperator(`{"stage":"$out"}`); got != "" {
		t.Errorf("literal value refused: %q", got)
	}
}
