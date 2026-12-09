package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Schema changes the divergence scripts create, as the Compare tab lists them:
// add column, add table, add index (source side) and drop index (target-only index).
const (
	pgSchemaChanges    = 4
	mongoSchemaChanges = 3
)

func runCompare(e *testEnv) error {
	if err := seedCompareDatabases(e); err != nil {
		return err
	}
	expected, err := divergeCompareDatabases(e)
	if err != nil {
		return err
	}

	pgTgtData, pgTgtPrint := e.pgHashes(pgTgtDB)
	mongoTgtData, mongoTgtPrint := e.mongoHashes(mongoTgtDB)
	_, pgSrcPrint := e.pgHashes(pgSrcDB)
	_, mongoSrcPrint := e.mongoHashes(mongoSrcDB)
	if pgSrcPrint == pgTgtPrint || mongoSrcPrint == mongoTgtPrint {
		return fmt.Errorf("the divergence script left the source and target identical")
	}

	cfg, sync := filepath.Join(e.root, "cfg"), filepath.Join(e.root, "sync")
	for _, dir := range []string{cfg, sync} {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			return err
		}
	}
	bin := filepath.Join(e.root, "queravued")
	if err := sh(filepath.Join(e.repo, "core"), nil, "go", "build", "-o", bin, "./cmd/queravued"); err != nil {
		return fmt.Errorf("build core: %w", err)
	}
	env := cleanEnv(
		"QUERAVUE_CONFIG_DIR="+cfg,
		"QUERAVUE_STATE_DIR="+cfg,
		"QUERAVUE_SECRETS=memory",
		"QUERAVUE_AGENT=off",
		"QUERAVUE_CORE_BIN="+bin,
		"QV_E2E_DIR="+sync,
		"QV_E2E_EXPECT="+marshalExpectations(expected),
	)
	flutter := startFlutter(filepath.Join(e.repo, "app"), env, "integration_test/compare_exit_test.dart")
	defer flutter.kill()

	engines := []struct {
		name      string
		dataHash  string
		targetNow func() (string, string)
		stale     string
	}{
		{"postgres", pgTgtData, func() (string, string) { return e.pgHashes(pgTgtDB) }, pgTgtPrint},
		{"mongodb", mongoTgtData, func() (string, string) { return e.mongoHashes(mongoTgtDB) }, mongoTgtPrint},
	}
	for _, eng := range engines {
		schemaMarker := filepath.Join(sync, "prod-schema-"+eng.name)
		if err := waitFile(schemaMarker+".ready", flutter, 10*time.Minute); err != nil {
			return err
		}
		if _, print := eng.targetNow(); print != eng.stale {
			return fmt.Errorf("%s: the production-flagged schema apply changed the target without confirmation", eng.name)
		}
		fmt.Println(eng.name, "production schema apply refused, target unchanged")
		if err := touch(schemaMarker + ".go"); err != nil {
			return err
		}

		dataMarker := filepath.Join(sync, "prod-data-"+eng.name)
		if err := waitFile(dataMarker+".ready", flutter, 10*time.Minute); err != nil {
			return err
		}
		if data, _ := eng.targetNow(); data != eng.dataHash {
			return fmt.Errorf("%s: the production-flagged data apply changed rows without confirmation", eng.name)
		}
		fmt.Println(eng.name, "production data apply refused, rows unchanged")
		if err := touch(dataMarker + ".go"); err != nil {
			return err
		}
	}
	if err := flutter.wait(10 * time.Minute); err != nil {
		return err
	}

	pgSrcData, pgSrcPrint := e.pgHashes(pgSrcDB)
	pgTgtData, pgTgtPrint = e.pgHashes(pgTgtDB)
	if pgSrcData != pgTgtData || pgSrcPrint != pgTgtPrint {
		return fmt.Errorf("postgres: source and target differ after apply (data %s/%s, fingerprint %s/%s)", pgSrcData, pgTgtData, pgSrcPrint, pgTgtPrint)
	}
	mongoSrcData, mongoSrcPrint := e.mongoHashes(mongoSrcDB)
	mongoTgtData, mongoTgtPrint = e.mongoHashes(mongoTgtDB)
	if mongoSrcData != mongoTgtData || mongoSrcPrint != mongoTgtPrint {
		return fmt.Errorf("mongodb: source and target differ after apply (data %s/%s, fingerprint %s/%s)", mongoSrcData, mongoTgtData, mongoSrcPrint, mongoTgtPrint)
	}
	fmt.Println("independent hashes equal for PostgreSQL and MongoDB")

	if err := scanForCanary(e.canary, flutter.out.String(), cfg); err != nil {
		return err
	}
	fmt.Println("PASS: Gate 1 (compare and sync apply, production refusal, canary clean)")
	return nil
}

func seedCompareDatabases(e *testEnv) error {
	for _, db := range []string{pgSrcDB, pgTgtDB} {
		e.mustPsql(pgService, "postgres", fmt.Sprintf("DROP DATABASE IF EXISTS %[1]s WITH (FORCE); CREATE DATABASE %[1]s;", db))
		e.mustPsql(pgService, db, pgSeedSQL(e.canary))
	}
	for _, db := range []string{mongoSrcDB, mongoTgtDB} {
		e.mustMongo(db, mongoSeedJS(e.canary))
	}
	srcData, _ := e.pgHashes(pgSrcDB)
	tgtData, _ := e.pgHashes(pgTgtDB)
	mSrc, _ := e.mongoHashes(mongoSrcDB)
	mTgt, _ := e.mongoHashes(mongoTgtDB)
	if srcData != tgtData || mSrc != mTgt {
		return fmt.Errorf("seeded databases differ before the divergence")
	}
	if n := e.mustPsql(pgService, pgSrcDB, "SELECT count(*) FROM orders"); n != strconv.Itoa(seedRows) {
		return fmt.Errorf("seeded %s orders, want %d", n, seedRows)
	}
	return nil
}

func divergeCompareDatabases(e *testEnv) (map[string]expectation, error) {
	e.mustPsql(pgService, pgSrcDB, pgSourceSchemaDivergence)
	e.mustPsql(pgService, pgTgtDB, pgTargetSchemaDivergence)
	pg := expectation{SchemaChanges: pgSchemaChanges}
	counts := map[string]int{}
	for _, line := range strings.Split(e.mustPsql(pgService, pgSrcDB, pgSourceDataDivergence(e.canary)), "\n") {
		name, n, _ := strings.Cut(line, "|")
		counts[name], _ = strconv.Atoi(n)
	}
	pg.OnlySource, pg.OnlyTarget, pg.Changed = counts["inserted"], counts["deleted"], counts["changed"]

	e.mustMongo(mongoSrcDB, mongoSourceSchemaDivergence)
	e.mustMongo(mongoTgtDB, mongoTargetSchemaDivergence)
	var mongo expectation
	out := e.mustMongo(mongoSrcDB, mongoSourceDataDivergence(e.canary))
	if _, err := fmt.Sscanf(out, `{"inserted":%d,"deleted":%d,"changed":%d}`, &mongo.OnlySource, &mongo.OnlyTarget, &mongo.Changed); err != nil {
		return nil, fmt.Errorf("mongo divergence output %q: %w", out, err)
	}
	mongo.SchemaChanges = mongoSchemaChanges

	for name, x := range map[string]expectation{"postgres": pg, "mongodb": mongo} {
		if x.OnlySource != divergeInserted || x.OnlyTarget != divergeDeleted || x.Changed != divergeChanged {
			return nil, fmt.Errorf("%s divergence applied %d/%d/%d rows, want %d/%d/%d", name, x.OnlySource, x.OnlyTarget, x.Changed, divergeInserted, divergeDeleted, divergeChanged)
		}
	}
	return map[string]expectation{"postgres": pg, "mongodb": mongo}, nil
}
