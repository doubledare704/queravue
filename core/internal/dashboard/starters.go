package dashboard

import (
	"errors"
	"fmt"
	"path"
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/workspace"
)

const maxStarterSuffix = 1000

type starterQuery struct {
	file, title, sql string
}

type starterTile struct {
	id, title  string
	query      int
	chart      *queravuev1.ChartSpec
	accumulate bool
	x, y, w, h uint32
}

type starterDef struct {
	info    *queravuev1.Starter
	name    string
	queries []starterQuery
	tiles   []starterTile
}

var starters = []starterDef{postgresActivity, mysqlActivity}

func kpiChart(k *queravuev1.KpiChart) *queravuev1.ChartSpec {
	return &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Kpi{Kpi: k}}
}

func tableChart() *queravuev1.ChartSpec {
	return &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Table{Table: &queravuev1.TableChart{}}}
}

var cacheHitThresholds = []*queravuev1.KpiThreshold{
	{AtLeast: 0, Tone: queravuev1.ThresholdTone_THRESHOLD_TONE_CRITICAL},
	{AtLeast: 90, Tone: queravuev1.ThresholdTone_THRESHOLD_TONE_WARNING},
	{AtLeast: 99, Tone: queravuev1.ThresholdTone_THRESHOLD_TONE_POSITIVE},
}

var postgresActivity = starterDef{
	info: &queravuev1.Starter{
		Id: "postgres-activity", Title: "PostgreSQL activity",
		Description: "Active sessions, cache hit ratio, connections by state and the longest running queries.",
		Engines:     []string{"postgres"},
	},
	name: "postgresql-activity",
	queries: []starterQuery{
		{"active-sessions", "Active sessions",
			"SELECT count(*) AS active_sessions\nFROM pg_stat_activity\nWHERE state = 'active' AND pid <> pg_backend_pid()\n"},
		{"cache-hit-ratio", "Cache hit ratio",
			"SELECT round(100.0 * sum(blks_hit) / nullif(sum(blks_hit) + sum(blks_read), 0), 2) AS cache_hit_pct\nFROM pg_stat_database\n"},
		{"connections-by-state", "Connections by state",
			"SELECT coalesce(state, 'background') AS state, count(*) AS connections\nFROM pg_stat_activity\nGROUP BY 1\nORDER BY 2 DESC\n"},
		{"longest-queries", "Longest running queries",
			"SELECT pid, usename, round(extract(epoch FROM now() - query_start)::numeric, 1) AS seconds, left(query, 120) AS query\n" +
				"FROM pg_stat_activity\nWHERE state = 'active' AND pid <> pg_backend_pid()\nORDER BY query_start\nLIMIT 20\n"},
	},
	tiles: []starterTile{
		{"sessions", "Active sessions", 0,
			kpiChart(&queravuev1.KpiChart{ValueColumn: "active_sessions", ShowDelta: true, ShowSparkline: true}), true, 0, 0, 3, 4},
		{"cache-hit", "Cache hit ratio", 1,
			kpiChart(&queravuev1.KpiChart{ValueColumn: "cache_hit_pct", Unit: "%", ShowSparkline: true, Thresholds: cacheHitThresholds}), true, 3, 0, 3, 4},
		{"by-state", "Connections by state", 2,
			&queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Pie{Pie: &queravuev1.PieChart{LabelColumn: "state", ValueColumn: "connections", Donut: true}}}, false, 6, 0, 6, 4},
		{"longest-queries", "Longest running queries", 3, tableChart(), false, 0, 4, 12, 5},
	},
}

var mysqlActivity = starterDef{
	info: &queravuev1.Starter{
		Id: "mysql-activity", Title: "MySQL activity",
		Description: "Running threads, connected threads, threads by command and the longest running queries.",
		Engines:     []string{"mysql"},
	},
	name: "mysql-activity",
	queries: []starterQuery{
		{"running-threads", "Running threads",
			"SELECT COUNT(*) AS running_threads\nFROM information_schema.processlist\nWHERE command <> 'Sleep' AND id <> CONNECTION_ID()\n"},
		{"threads-connected", "Threads connected",
			"SELECT CAST(VARIABLE_VALUE AS UNSIGNED) AS threads_connected\nFROM performance_schema.global_status\nWHERE VARIABLE_NAME = 'Threads_connected'\n"},
		{"threads-by-command", "Threads by command",
			"SELECT command, COUNT(*) AS threads\nFROM information_schema.processlist\nGROUP BY command\nORDER BY threads DESC\n"},
		{"longest-queries", "Longest running queries",
			"SELECT id, user, db, time AS seconds, LEFT(info, 120) AS query\nFROM information_schema.processlist\n" +
				"WHERE command <> 'Sleep' AND id <> CONNECTION_ID()\nORDER BY time DESC\nLIMIT 20\n"},
	},
	tiles: []starterTile{
		{"running", "Running threads", 0,
			kpiChart(&queravuev1.KpiChart{ValueColumn: "running_threads", ShowDelta: true, ShowSparkline: true}), true, 0, 0, 3, 4},
		{"connected", "Threads connected", 1,
			kpiChart(&queravuev1.KpiChart{ValueColumn: "threads_connected", ShowSparkline: true}), true, 3, 0, 3, 4},
		{"by-command", "Threads by command", 2,
			&queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Bar{Bar: &queravuev1.BarChart{
				CategoryColumn: "command", ValueColumns: []string{"threads"},
				Orientation: queravuev1.BarOrientation_BAR_ORIENTATION_HORIZONTAL}}}, false, 6, 0, 6, 4},
		{"longest-queries", "Longest running queries", 3, tableChart(), false, 0, 4, 12, 5},
	},
}

// Starters lists the ready-made dashboards.
func Starters() []*queravuev1.Starter {
	out := make([]*queravuev1.Starter, len(starters))
	for i, s := range starters {
		out[i] = s.info
	}
	return out
}

// StarterByID returns the starter with id.
func StarterByID(id string) (*queravuev1.Starter, bool) {
	for _, s := range starters {
		if s.info.GetId() == id {
			return s.info, true
		}
	}
	return nil, false
}

// Created lists the files CreateFromStarter wrote.
type Created struct {
	DashboardPath string
	QueryPaths    []string
}

// CreateFromStarter writes the starter's saved queries and dashboard into
// folder of the root, referencing connection. It never overwrites: a taken
// name gets a numbered suffix.
func (s *Store) CreateFromStarter(rootID, folder, starterID, connection string) (*Created, *Error) {
	def, ok := findStarter(starterID)
	if !ok {
		return nil, newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_FOUND, "unknown starter")
	}
	if folder != "" {
		if err := validateRelativePath(folder, "folder"); err != nil {
			return nil, err
		}
	}
	if strings.ContainsAny(connection, "\r\n") || connection == "" {
		return nil, invalid("connection: required, on one line")
	}
	for n := 1; n <= maxStarterSuffix; n++ {
		name := def.name
		if n > 1 {
			name = fmt.Sprintf("%s-%d", def.name, n)
		}
		created, err := s.writeStarter(def, rootID, folder, name, connection)
		if err == nil {
			return created, nil
		}
		if !errors.Is(err, errNameTaken) {
			return nil, workspaceFailure(err)
		}
	}
	return nil, invalid("folder: too many dashboards named %s", def.name)
}

var errNameTaken = errors.New("name taken")

func findStarter(id string) (starterDef, bool) {
	for _, s := range starters {
		if s.info.GetId() == id {
			return s, true
		}
	}
	return starterDef{}, false
}

func (s *Store) writeStarter(def starterDef, rootID, folder, name, connection string) (*Created, error) {
	dashboardPath := path.Join(folder, name+FileSuffix)
	queryDir := path.Join(folder, name)
	if _, err := s.ws.Read(rootID, dashboardPath); !isNotFound(err) {
		// A file, an oversized file or a folder all hold the name.
		if err == nil || isOccupied(err) {
			return nil, errNameTaken
		}
		return nil, err
	}
	// Creating the folder is the atomic claim on this name.
	if _, err := s.ws.Create(rootID, queryDir, true, ""); err != nil {
		if isAlreadyExists(err) {
			return nil, errNameTaken
		}
		return nil, err
	}
	created := &Created{DashboardPath: dashboardPath}
	fail := func(err error) (*Created, error) {
		_ = s.ws.Delete(rootID, queryDir)
		return nil, err
	}
	for _, q := range def.queries {
		p := path.Join(queryDir, q.file+".sql")
		body := fmt.Sprintf("-- title: %s\n-- connection: %s\n\n%s", q.title, connection, q.sql)
		if _, err := s.ws.Create(rootID, p, false, body); err != nil {
			return fail(err)
		}
		created.QueryPaths = append(created.QueryPaths, p)
	}
	dash := def.dashboard(connection, created.QueryPaths)
	out, derr := Encode(dash, nil)
	if derr != nil {
		return fail(derr)
	}
	if _, err := s.ws.Create(rootID, dashboardPath, false, string(out)); err != nil {
		if isAlreadyExists(err) {
			_ = s.ws.Delete(rootID, queryDir)
			return nil, errNameTaken
		}
		return fail(err)
	}
	return created, nil
}

func (def starterDef) dashboard(connection string, queryPaths []string) *queravuev1.Dashboard {
	d := &queravuev1.Dashboard{
		FormatVersion: FormatVersion,
		Title:         def.info.GetTitle(),
		Description:   def.info.GetDescription(),
		Refresh:       &queravuev1.RefreshPolicy{IntervalSeconds: 30},
	}
	for _, t := range def.tiles {
		tile := &queravuev1.Tile{
			Id: t.id, Title: t.title, Chart: t.chart,
			Source: &queravuev1.TileSource{Connection: connection, Query: &queravuev1.TileSource_SavedQuery{
				SavedQuery: &queravuev1.SavedQueryRef{Path: queryPaths[t.query]}}},
			Layout: &queravuev1.Layout{X: t.x, Y: t.y, W: t.w, H: t.h},
		}
		if t.accumulate {
			tile.Accumulate = &queravuev1.AccumulatePolicy{Enabled: true, MaxPoints: DefaultAccumulatePoints}
		}
		d.Tiles = append(d.Tiles, tile)
	}
	return d
}

func isNotFound(err error) bool {
	we, ok := errors.AsType[*workspace.Error](err)
	return ok && we.Kind == workspace.KindNotFound
}

func isAlreadyExists(err error) bool {
	we, ok := errors.AsType[*workspace.Error](err)
	return ok && we.Kind == workspace.KindAlreadyExists
}

func isOccupied(err error) bool {
	we, ok := errors.AsType[*workspace.Error](err)
	return ok && (we.Kind == workspace.KindTooLarge || we.Kind == workspace.KindIO)
}
