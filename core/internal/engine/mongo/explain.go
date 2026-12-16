package mongo

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.Explainer = (*Conn)(nil)

// ExplainOptions implements engine.Explainer. Explaining update and delete
// reports a plan without writing, so writes can be analysed.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
}

// Explain implements engine.Explainer.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("mongo: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("mongo: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: c.id, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.Mongo == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, c.id, "explain", "only Mongo commands can be explained")
	}
	cl, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	target := req.Mongo
	database := target.Database
	if database == "" {
		database = c.defaultDB
	}
	if database == "" {
		database = "admin"
	}
	command, err := explainCommand(target, req.Mode)
	if err != nil {
		return engine.Plan{}, c.parseErr(err)
	}
	raw, err := cl.Database(database).RunCommand(ctx, command).Raw()
	if err != nil {
		return engine.Plan{}, c.explainFailure(err)
	}
	plan, err = c.readExplainReply(raw, target.Collection, req.Mode)
	if err != nil {
		return engine.Plan{}, err
	}
	return plan, nil
}

// explainFailure reports a command the server rejects as unsupported on the
// MongoDB-compatible variants, which implement explain for a subset of commands.
func (c *Conn) explainFailure(err error) error {
	var cmd mongo.CommandError
	if c.variant != VariantMongoDB && errors.As(err, &cmd) {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "this server cannot explain that command: %s", cmd.Message)
	}
	return c.fail("explain", err)
}

func (c *Conn) readExplainReply(raw bson.Raw, collection string, mode engine.ExplainMode) (engine.Plan, error) {
	text, err := bson.MarshalExtJSON(raw, false, false)
	if err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: c.id, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	dec := json.NewDecoder(bytes.NewReader(text))
	dec.UseNumber()
	var reply map[string]any
	if err := dec.Decode(&reply); err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: c.id, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	plan, err := parseMongoExplain(reply, collection, mode)
	if err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: c.id, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	var pretty bytes.Buffer
	if json.Indent(&pretty, text, "", "  ") == nil {
		plan.Raw = pretty.String()
	} else {
		plan.Raw = string(text)
	}
	plan.RawFormat = engine.PlanRawJSON
	plan.Mode = mode
	return plan, nil
}
