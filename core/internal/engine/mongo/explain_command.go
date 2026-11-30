package mongo

import (
	"fmt"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func verbosityOf(mode engine.ExplainMode) string {
	if mode == engine.ExplainAnalyze {
		return "executionStats"
	}
	return "queryPlanner"
}

// explainCommand wraps the command named by target in an explain command.
func explainCommand(target *engine.MongoExplainTarget, mode engine.ExplainMode) (bson.D, error) {
	body := bson.D{}
	if strings.TrimSpace(target.BodyJSON) != "" {
		raw, err := parseDocument(target.BodyJSON, false, engine.InputDocument)
		if err != nil {
			return nil, err
		}
		if err := bson.Unmarshal(raw, &body); err != nil {
			return nil, fmt.Errorf("mongo: read explain body: %w", err)
		}
	}
	inner, err := innerCommand(target.Command, target.Collection, body)
	if err != nil {
		return nil, &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: engine.InputDocument, Msg: err.Error(), Err: err}
	}
	return bson.D{{Key: "explain", Value: inner}, {Key: "verbosity", Value: verbosityOf(mode)}}, nil
}

func bodyValue(body bson.D, keys ...string) (any, bool) {
	for _, k := range keys {
		for _, e := range body {
			if e.Key == k {
				return e.Value, true
			}
		}
	}
	return nil, false
}

func bodyDoc(body bson.D, keys ...string) any {
	if v, ok := bodyValue(body, keys...); ok {
		return v
	}
	return bson.D{}
}

func innerCommand(command, collection string, body bson.D) (bson.D, error) {
	cmd := bson.D{{Key: command, Value: collection}}
	switch command {
	case "find":
		cmd = append(cmd, bson.E{Key: "filter", Value: bodyDoc(body, "filter", "query")})
		cmd = appendFrom(cmd, body, "projection", "sort", "skip", "limit", "hint", "collation")
	case "aggregate":
		pipeline, ok := bodyValue(body, "pipeline")
		if !ok {
			return nil, fmt.Errorf("an aggregate needs a pipeline")
		}
		cmd = append(cmd, bson.E{Key: "pipeline", Value: pipeline}, bson.E{Key: "cursor", Value: bson.D{}})
		cmd = appendFrom(cmd, body, "hint", "collation", "allowDiskUse")
	case "count":
		cmd = append(cmd, bson.E{Key: "query", Value: bodyDoc(body, "filter", "query")})
		cmd = appendFrom(cmd, body, "skip", "limit", "hint")
	case "distinct":
		key, ok := bodyValue(body, "key")
		if !ok {
			return nil, fmt.Errorf("a distinct needs a key")
		}
		cmd = append(cmd, bson.E{Key: "key", Value: key}, bson.E{Key: "query", Value: bodyDoc(body, "filter", "query")})
	case "update":
		update, ok := bodyValue(body, "update", "u")
		if !ok {
			return nil, fmt.Errorf("an update needs an update document")
		}
		entry := bson.D{{Key: "q", Value: bodyDoc(body, "filter", "q")}, {Key: "u", Value: update}}
		entry = appendFrom(entry, body, "multi", "upsert", "hint", "collation")
		cmd = append(cmd, bson.E{Key: "updates", Value: bson.A{entry}})
	case "delete":
		limit := 1
		if multi, ok := bodyValue(body, "multi"); ok && multi == true {
			limit = 0
		}
		if l, ok := bodyValue(body, "limit"); ok {
			if n, isNumber := asInt(l); isNumber {
				limit = n
			}
		}
		entry := bson.D{{Key: "q", Value: bodyDoc(body, "filter", "q")}, {Key: "limit", Value: limit}}
		entry = appendFrom(entry, body, "hint", "collation")
		cmd = append(cmd, bson.E{Key: "deletes", Value: bson.A{entry}})
	default:
		return nil, fmt.Errorf("%q cannot be explained", command)
	}
	return cmd, nil
}

func appendFrom(cmd, body bson.D, keys ...string) bson.D {
	for _, k := range keys {
		if v, ok := bodyValue(body, k); ok {
			cmd = append(cmd, bson.E{Key: k, Value: v})
		}
	}
	return cmd
}

func asInt(v any) (int, bool) {
	switch n := v.(type) {
	case int32:
		return int(n), true
	case int64:
		return int(n), true
	case float64:
		return int(n), true
	}
	return 0, false
}
