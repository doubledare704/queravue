package assistant

import (
	"cmp"
	"slices"
	"strings"
	"unicode"
)

const (
	scoreQueryRef   = 100
	scorePromptRef  = 80
	scoreNeighbour  = 40
	scoreVeryRecent = 20
	scoreRecent     = 10

	// SchemaTokenBudget is the most schema text sent per request.
	SchemaTokenBudget = 8000
	charsPerToken     = 4
)

// Column is one column or document field.
type Column struct {
	Name string
	Type string
	PK   bool
}

// ForeignKey points from columns of its table to another table.
type ForeignKey struct {
	Columns    []string
	RefTable   string
	RefColumns []string
}

// Table is a table, view or collection with schema metadata only.
type Table struct {
	Schema      string
	Name        string
	View        bool
	Columns     []Column
	ForeignKeys []ForeignKey
	// Recent is 0 for a table used in the last minutes, 1 for the last half hour, else 2.
	Recent int
}

// Catalog is the schema the assistant may see.
type Catalog struct {
	Dialect       string
	DefaultSchema string
	Tables        []Table
}

func (t Table) qualified(defaultSchema string) string {
	if t.Schema == "" || strings.EqualFold(t.Schema, defaultSchema) {
		return t.Name
	}
	return t.Schema + "." + t.Name
}

// Words returns the lower-case identifier words of text.
func Words(text string) map[string]bool {
	out := map[string]bool{}
	for _, w := range strings.FieldsFunc(strings.ToLower(text), func(r rune) bool {
		return !unicode.IsLetter(r) && !unicode.IsDigit(r) && r != '_'
	}) {
		out[w] = true
	}
	return out
}

func mentions(words map[string]bool, name string) bool {
	n := strings.ToLower(name)
	if words[n] || words[n+"s"] || words[n+"es"] {
		return true
	}
	return strings.HasSuffix(n, "s") && words[strings.TrimSuffix(n, "s")]
}

// Mentioned returns the indexes of names that words refer to.
func Mentioned(names []string, words map[string]bool) []int {
	var out []int
	for i, n := range names {
		if mentions(words, n) {
			out = append(out, i)
		}
	}
	return out
}

func rank(tables []Table, promptWords, queryWords map[string]bool) []int {
	score := make([]int, len(tables))
	byName := make(map[string][]int, len(tables))
	for i, t := range tables {
		byName[strings.ToLower(t.Name)] = append(byName[strings.ToLower(t.Name)], i)
	}
	neighbour := func(i, from int) {
		score[i] = max(score[i], from)
	}
	for i, t := range tables {
		hit := 0
		if mentions(queryWords, t.Name) {
			hit = scoreQueryRef
		} else if mentions(promptWords, t.Name) {
			hit = scorePromptRef
		}
		score[i] = max(score[i], hit)
		if hit == 0 {
			continue
		}
		for _, fk := range t.ForeignKeys {
			for _, j := range byName[strings.ToLower(fk.RefTable)] {
				neighbour(j, scoreNeighbour)
			}
		}
	}
	for i, t := range tables {
		for _, fk := range t.ForeignKeys {
			for _, j := range byName[strings.ToLower(fk.RefTable)] {
				if score[j] >= scorePromptRef {
					neighbour(i, scoreNeighbour)
				}
			}
		}
		switch t.Recent {
		case 0:
			score[i] += scoreVeryRecent
		case 1:
			score[i] += scoreRecent
		}
	}
	order := make([]int, len(tables))
	for i := range order {
		order[i] = i
	}
	slices.SortStableFunc(order, func(a, b int) int {
		return cmp.Or(cmp.Compare(score[b], score[a]), cmp.Compare(tables[a].qualified(""), tables[b].qualified("")))
	})
	return order
}

func renderTable(t Table, defaultSchema string) string {
	fks := map[string]string{}
	for _, fk := range t.ForeignKeys {
		for i, c := range fk.Columns {
			ref := fk.RefTable
			if i < len(fk.RefColumns) {
				ref += "." + fk.RefColumns[i]
			}
			fks[c] = ref
		}
	}
	var b strings.Builder
	if t.View {
		b.WriteString("view ")
	}
	b.WriteString(t.qualified(defaultSchema))
	b.WriteByte('(')
	for i, c := range t.Columns {
		if i > 0 {
			b.WriteString(", ")
		}
		b.WriteString(c.Name)
		if c.Type != "" {
			b.WriteByte(' ')
			b.WriteString(c.Type)
		}
		if c.PK {
			b.WriteString(" PK")
		}
		if ref, ok := fks[c.Name]; ok {
			b.WriteString(" -> " + ref)
		}
	}
	b.WriteByte(')')
	return b.String()
}

// schemaBlock picks the best-ranked tables that fit the budget and renders
// them in a fixed order, so equal selections give equal text for prompt caching.
func schemaBlock(cat Catalog, promptWords, queryWords map[string]bool, tokenBudget int) (text string, included []string) {
	type line struct{ name, text string }
	var lines []line
	used := 0
	for _, i := range rank(cat.Tables, promptWords, queryWords) {
		t := cat.Tables[i]
		l := renderTable(t, cat.DefaultSchema)
		cost := EstimateTokens(l) + 1
		if used+cost > tokenBudget {
			continue
		}
		used += cost
		lines = append(lines, line{t.qualified(cat.DefaultSchema), l})
	}
	slices.SortFunc(lines, func(a, b line) int { return cmp.Compare(a.name, b.name) })
	var b strings.Builder
	for _, l := range lines {
		b.WriteString(l.text)
		b.WriteByte('\n')
		included = append(included, l.name)
	}
	return b.String(), included
}

// EstimateTokens approximates the token count of text.
func EstimateTokens(text string) int { return (len(text) + charsPerToken - 1) / charsPerToken }
