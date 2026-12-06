package schemadiff

import (
	"fmt"
	"strconv"
	"strings"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const maxLength = 1 << 30

var integerRank = map[string]int{"tinyint": 1, "smallint": 2, "mediumint": 3, "integer": 4, "int": 4, "bigint": 5}

var textRank = map[string]int{"char": 1, "varchar": 2, "nchar": 1, "nvarchar": 2, "tinytext": 3, "text": 4, "mediumtext": 5, "longtext": 6}

type parsedType struct {
	base   string
	args   []int
	suffix string
}

func parseType(t string) parsedType {
	base, rest, hasArgs := strings.Cut(t, "(")
	p := parsedType{base: strings.TrimSpace(base)}
	if !hasArgs {
		p.base, p.suffix = splitSuffix(p.base)
		return p
	}
	args, after, _ := strings.Cut(rest, ")")
	for _, a := range strings.Split(args, ",") {
		if strings.TrimSpace(a) == "max" {
			p.args = append(p.args, maxLength)
		} else if n, err := strconv.Atoi(strings.TrimSpace(a)); err == nil {
			p.args = append(p.args, n)
		}
	}
	p.suffix = strings.TrimSpace(after)
	return p
}

func splitSuffix(base string) (string, string) {
	if i := strings.Index(base, " unsigned"); i > 0 {
		return base[:i], base[i+1:]
	}
	return base, ""
}

// typeChange grades turning column type from into to. Widening is safe;
// anything that may cut or convert values is lossy.
func typeChange(f Family, from, to string) (pb.ChangeRisk, string) {
	if from == to {
		return pb.ChangeRisk_CHANGE_RISK_SAFE, ""
	}
	a, b := parseType(from), parseType(to)
	lossy := func() (pb.ChangeRisk, string) {
		return pb.ChangeRisk_CHANGE_RISK_LOSSY, fmt.Sprintf("type %s to %s may lose values", from, to)
	}
	safe := pb.ChangeRisk_CHANGE_RISK_SAFE
	if a.suffix != b.suffix {
		return lossy()
	}
	if ra, ok := integerRank[a.base]; ok {
		if rb, ok := integerRank[b.base]; ok && rb >= ra {
			return safe, ""
		}
		return lossy()
	}
	if ra, ok := textRank[a.base]; ok {
		if rb, ok := textRank[b.base]; ok && rb >= ra && textCapacity(f, a) <= textCapacity(f, b) && unicodeKept(a, b) {
			return safe, ""
		}
		return lossy()
	}
	if a.base == b.base && len(a.args) == 2 && len(b.args) == 2 {
		if b.args[1] >= a.args[1] && b.args[0]-b.args[1] >= a.args[0]-a.args[1] {
			return safe, ""
		}
		return lossy()
	}
	if a.base == b.base && len(a.args) == 1 && len(b.args) == 1 && b.args[0] >= a.args[0] {
		return safe, ""
	}
	if a.base == "real" && b.base == "double precision" || a.base == "float" && b.base == "double" {
		return safe, ""
	}
	return lossy()
}

var mysqlTextCapacity = map[string]int{"tinytext": 255, "text": 65535, "mediumtext": 1 << 24, "longtext": maxLength}

// textCapacity is the number of characters (bytes for MySQL text types) a column holds.
func textCapacity(f Family, t parsedType) int {
	if len(t.args) == 1 {
		return t.args[0]
	}
	if c, ok := mysqlTextCapacity[t.base]; ok && f == MySQL {
		return c
	}
	if t.base == "char" || t.base == "nchar" {
		return 1
	}
	return maxLength
}

func unicodeKept(from, to parsedType) bool {
	return !strings.HasPrefix(from.base, "n") || strings.HasPrefix(to.base, "n")
}
