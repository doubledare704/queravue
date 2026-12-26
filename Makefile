# Queravue developer tasks. Run `make help` for a list.

VERSION    ?= 0.1.0-dev
CORE_BIN   := core/bin/queravued
LDFLAGS    := -s -w -X github.com/doubledare704/queravue/core/internal/version.Version=$(VERSION)
COMPOSE    := docker compose -f dev/docker-compose.yml
DART_FILES  = $(shell find app/lib app/test app/integration_test app/test_driver -name '*.dart' -not -path '*/gen/*')

.DEFAULT_GOAL := help
.PHONY: linux-packages dmg-macos test-integration-compare-sync db-compare-sync-up perf-compare perf-compare-10m perf-sync perf-idle-core perf-db-down test-perf-compare-pages test-perf-compare-rowview test-perf-rbac test-e2e-rbac test-e2e-compare test-e2e-sync test-e2e-sync-abort db-reset-mysql db-reset-mariadb test-seed-utf8 test-e2e-agent test-e2e-mcp test-e2e-assistant test-agent-launchd perf-idle-release perf-transfer-release perf-monitor-release perf-dashboard-release test-perf-completion help proto core core-duckdb test-core-duckdb lint-core-duckdb app-run app-build app-build-debug app-build-linux app-build-windows test test-core test-app test-integration test-e2e test-e2e-mongo test-e2e-shell test-e2e-dashboard test-e2e-workload test-integration-workload test-perf-plan-graph workload test-e2e-designer test-e2e-designer-postgres test-e2e-diagram-design test-e2e-panels test-e2e-mock-data test-e2e-transfer test-perf lint lint-proto lint-core lint-app db-up db-down db-only db-postgres-replica-up db-postgres-replica-down db-postgres-logical-up db-postgres-logical-down db-mongo-rs3-up db-mongo-rs3-down db-mongo-sharded-up db-mongo-sharded-down db-redis-cluster-up db-redis-cluster-down test-docdb test-cosmos seed-sqlite

help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-26s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

proto: ## Lint the contract and regenerate Go + Dart code
	cd proto && buf format -w && buf lint && buf generate

core: ## Build the core sidecar into core/bin/
	cd core && CGO_ENABLED=0 go build -trimpath -ldflags '$(LDFLAGS)' -o bin/queravued ./cmd/queravued

core-duckdb: ## Build the core with the DuckDB engine into core/bin/ (cgo; a C compiler is required)
	cd core && CGO_ENABLED=1 go build -trimpath -tags duckdb -ldflags '$(LDFLAGS)' -o bin/queravued ./cmd/queravued

# The "Embed queravued" Xcode build phase builds $(CORE_BIN) if missing or
# stale and copies it into Queravue.app/Contents/MacOS/ on every macOS build,
# so the binary stays in sync even when running `flutter run` directly.
app-run: core ## Build the core, embed it in the app bundle, run the app
	cd app && flutter run -d macos

app-build: core ## Build the release macOS app bundle with embedded core
	cd app && flutter build macos --release

BUILD_NUMBER ?= 1
dmg-macos: $(if $(QUERAVUE_CORE_BUILD),,core-duckdb) ## Self-signed DMG in dist/: make dmg-macos IDENTITY=... KEYCHAIN=... [VERSION=] (docs/releasing-macos.md)
	@test -n "$(IDENTITY)" -a -n "$(KEYCHAIN)" || { echo "usage: make dmg-macos IDENTITY=<hash> KEYCHAIN=<path>"; exit 2; }
	cd app && flutter build macos --release --build-name=$(firstword $(subst -, ,$(VERSION))) --build-number=$(BUILD_NUMBER) --dart-define=QUERAVUE_VERSION=$(VERSION)
	dev/package-macos.sh app/build/macos/Build/Products/Release/Queravue.app "$(IDENTITY)" "$(KEYCHAIN)" "$(VERSION)" dist

linux-packages: $(if $(QUERAVUE_CORE_BUILD),,core-duckdb) ## AppImage and .deb in dist/ (on x64 Linux; docs/releasing-linux.md)
	cd app && flutter build linux --release --build-name=$(firstword $(subst -, ,$(VERSION))) --build-number=$(BUILD_NUMBER) --dart-define=QUERAVUE_VERSION=$(VERSION)
	dev/package-linux.sh app/build/linux/x64/release/bundle "$(VERSION)" dist

app-build-linux: core ## Build the release Linux bundle with embedded core
	cd app && flutter build linux --release

app-build-windows: ## Build the release Windows bundle with embedded core (run from Git Bash on Windows)
	cd core && CGO_ENABLED=0 go build -trimpath -ldflags '$(LDFLAGS)' -o bin/queravued.exe ./cmd/queravued
	cd app && flutter build windows --release

app-build-debug: core ## Build the debug macOS app bundle with embedded core
	cd app && flutter build macos --debug

test: test-core test-app ## Run core and app unit tests

test-core:
	cd core && go test -race ./...

test-e2e-agent: ## Exit test: kill the UI, the background agent still runs a scheduled export and webhook, a new UI attaches (macOS)
	cd dev/e2e/agentexit && go run . -repo $(CURDIR)

test-e2e-mcp: db-up ## Exit test (Iteration 18): queravued mcp over stdio against the docker PostgreSQL: read, refusals, production, approvals, audit canary
	cd core && go test -tags integration -race -count=1 -run TestE2EMcpOverStdio -v ./cmd/queravued/

test-e2e-assistant: db-up core ## Exit test (Iteration 18): fake provider, ask/fix/explain land as diffs, request canary, production refused by core
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/assistant_exit_test.dart -d macos

test-e2e-compare: ## Gate 1 (Iteration 16): schema + data compare and apply on scratch PostgreSQL and MongoDB databases, production refusal
	$(COMPOSE) up -d --wait postgres mongo
	cd dev/e2e/compare && go run . -gate compare -repo $(CURDIR)

test-e2e-sync: db-postgres-logical-up ## Gate 2 (Iteration 16): real-time sync via the agent, kill -9 under load, slot cleanup (macOS, uses the keychain for scratch passwords)
	$(COMPOSE) up -d --wait mongo
	cd dev/e2e/compare && go run . -gate sync -repo $(CURDIR)

test-e2e-sync-abort: db-postgres-logical-up ## Gate 2 abort path: inject failures mid-stream and at kill -9, assert nothing is left (agent, slot, keychain, temp dirs)
	$(COMPOSE) up -d --wait mongo
	dev/e2e/compare/abort.sh

test-agent-launchd: ## Opt-in: register a throwaway LaunchAgent (macOS only), check it, remove it
	cd core && go test -tags agentlaunchd -run TestLaunchdLifecycle -count=1 -v ./internal/agent/service/

test-core-duckdb: ## Run the core tests with the DuckDB engine (cgo)
	cd core && CGO_ENABLED=1 go test -race -tags duckdb ./...

test-app:
	cd app && flutter test

test-integration: db-up ## Run core integration tests against the docker DBs (QUERAVUE_IT_KEYCHAIN=1 uses the real keychain)
	cd core && go test -count=1 -tags=integration ./...

db-compare-sync-up: ## Start the databases the compare and sync integration tests need (as in CI)
	$(COMPOSE) --profile postgres-logical up -d --wait --wait-timeout 600 postgres postgres-logical mysql mariadb mssql mongo
	$(COMPOSE) --profile seed run --rm --no-deps mssql-seed

test-integration-compare-sync: db-compare-sync-up ## Compare and sync integration tests (schema/data diff, data sync, PostgreSQL and MongoDB sync); fails on any skip
	dev/run-compare-sync-tests.sh

test-e2e: core ## Run the macOS integration test (real app + core, kill -9 recovery)
	cd app && QUERAVUE_E2E=1 flutter test integration_test/core_lifecycle_test.dart -d macos

test-e2e-mongo: core ## Mongo UI flow against the seeded docker replica set (make db-up; --profile seed up mongo-seed)
	cd app && QUERAVUE_E2E=1 flutter test integration_test/documents_test.dart -d macos

test-e2e-designer: core ## Table designer flow on a SQLite file: design, review the DDL, apply, edit
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/designer_test.dart -d macos

test-e2e-designer-postgres: db-up core ## Table designer against the docker PostgreSQL: constraints, then edits
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/designer_postgres_test.dart -d macos

test-e2e-diagram-design: db-up core ## Diagram design mode on SQLite and the docker PostgreSQL: draft tables and a relation, apply
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/diagram_design_test.dart -d macos

test-e2e-panels: db-up core ## Indexes, Stats and Validation sections on SQLite and the docker Mongo
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/panels_test.dart -d macos

test-e2e-mock-data: db-up core ## Mock data designer: 10k related rows into the docker PostgreSQL and 10k documents into the docker Mongo
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/mock_data_test.dart -d macos

test-e2e-shell: db-up core ## Shell + workspace flow: save a script, restart the app, reopen and run it (docker Mongo)
	cd app && QUERAVUE_E2E=1 QUERAVUE_WORKSPACE=$$(mktemp -d) QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/shell_workspace_test.dart -d macos

test-e2e-dashboard: db-up core ## Exit test (Iteration 17): five-tile dashboard on the docker PostgreSQL: refresh, restart, production guard, refresh rules
	cd app && QUERAVUE_E2E=1 QUERAVUE_WORKSPACE=$$(mktemp -d) QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/dashboard_exit_test.dart -d macos

test-perf-completion: core ## Completion budget: keystroke to popup on the 500-table schema (profile build)
	docker compose -f dev/docker-compose.yml --profile large-schema up -d --wait postgres
	docker compose -f dev/docker-compose.yml --profile large-schema up postgres-large-seed
	cd app && QUERAVUE_E2E=1 flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/completion_perf_test.dart

test-perf-diagram: core ## Diagram budget: open, pan and zoom the 500-table schema (profile build)
	docker compose -f dev/docker-compose.yml --profile large-schema up -d --wait postgres
	docker compose -f dev/docker-compose.yml --profile large-schema up postgres-large-seed
	cd app && QUERAVUE_E2E=1 flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/diagram_perf_test.dart

test-e2e-transfer: db-up core ## CSV import, grid and CSV export on SQLite and the docker PostgreSQL
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/transfer_test.dart -d macos

test-perf-assistant: db-up core ## Iteration 18: assistant panel frame times while a fake provider streams 2,000 tokens (profile build)
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/assistant_perf_test.dart

perf-mcp: ## Iteration 18: agent RSS with and without an MCP client, run_query overhead, describe_schema on 500 tables
	docker compose -f dev/docker-compose.yml --profile large-schema up -d --wait postgres
	docker compose -f dev/docker-compose.yml --profile large-schema up postgres-large-seed
	cd core && MCP_PERF=1 go test -tags integration -count=1 -v -timeout 20m -run 'TestIntegrationPerf(McpBridge|RunQueryOverhead)' ./cmd/queravued ./internal/mcp

test-assistant-quality: db-up ## Iteration 18: NL-to-SQL corpus against OLLAMA_MODEL and/or ANTHROPIC_API_KEY (not a gate)
	cd core && go test -tags quality -count=1 -v -timeout 30m -run 'TestQuality' ./internal/assistant

test-perf-plan-graph: ## Plan graph budget: pan and zoom a 500-node plan (profile build, no core)
	cd app && flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/plan_graph_perf_test.dart

test-e2e-workload: db-up core ## Exit test: start the workload, find the three planted slow queries in the monitor and explain them (Postgres, and Mongo when up)
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/workload_exit_test.dart -d macos

test-integration-workload: db-up ## Exit test over the core API on Postgres, MySQL, SQL Server and Mongo
	cd core && go test -tags integration -run TestIntegrationWorkloadExit -v ./cmd/queravued/

workload: ## Run the slow-query workload until Ctrl-C: make workload ENGINE=postgres|mysql|mssql|mongo
	@test -n "$(ENGINE)" || { echo "usage: make workload ENGINE=postgres|mysql|mssql|mongo"; exit 2; }
	cd dev/workload && go run . -engine $(ENGINE)

test-perf: db-up core ## Grid perf budget: 1M rows through the real core and Postgres (profile build)
	cd app && QUERAVUE_E2E=1 flutter drive --profile -d macos --driver=test_driver/perf_driver.dart --target=integration_test/grid_perf_test.dart

perf-compare: ## Iteration 16: schema diff on the 500-table seed and a 1M-row data diff (own compose project, ports 25432/25434)
	dev/perf-compare.sh

perf-compare-10m: ## Iteration 16: data diff at 10,000,000 keys per side (several minutes, about 2 GiB of docker disk)
	COMPARE_PERF_ROWS=10000000 QUERAVUE_PERF_OUT=app/build/perf/compare-10m.txt dev/perf-compare.sh

perf-sync: ## Iteration 16: sync throughput, lag, RSS, retained WAL (about 20 minutes)
	dev/perf-sync.sh

perf-idle-core: ## Idle core RSS for REF (default HEAD); run for two refs to compare, e.g. make perf-idle-core REF=7d8a132
	dev/perf-idle-core.sh $(REF)

perf-idle-agent: ## Idle agent RSS for REF (default HEAD); run for two refs to compare
	dev/perf-idle-agent.sh $(REF)

perf-db-down: ## Remove the perf compose project and its volumes
	dev/perf-compare-db.sh down

test-perf-compare-pages: ## Iteration 16: page latency of a 1M-row data diff through the real core (profile build; needs rv_src.orders and rv_tgt.orders in the dev PostgreSQL, see the test header)
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter drive --profile -d macos --driver=test_driver/compare_page_perf_driver.dart --target=integration_test/compare_page_perf_test.dart

test-perf-compare-rowview: ## Iteration 16: scroll a 1M-row data diff in the row view (profile build, fake repository, no core)
	cd app && flutter drive --profile -d macos --driver=test_driver/compare_perf_driver.dart --target=integration_test/compare_rowview_perf_test.dart

test-perf-rbac: ## Iteration 19: scroll 5,000 principals (profile build, fake repository, no core)
	cd app && flutter drive --profile -d macos --driver=test_driver/rbac_perf_driver.dart --target=integration_test/rbac_perf_test.dart

test-e2e-rbac: db-up core ## Users and roles against the docker PostgreSQL
	cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$$(mktemp -d) flutter test integration_test/rbac_postgres_test.dart -d macos

perf-idle-release: ## App memory on a macOS release build with the real core and docker Mongo (seeded)
	dev/perf-release-app.sh

perf-transfer-release: ## App memory during a 1M-row export and a 1 GiB import on a macOS release build with the real core and docker Postgres
	dev/perf-release-transfer.sh

perf-monitor-release: ## App memory with the monitoring dashboard open for 10 minutes on a macOS release build with the real core and docker Postgres
	dev/perf-release-monitor.sh

perf-dashboard-release: ## Iteration 17: 12 tiles at 5 s for 10 minutes, open time and frame times on a macOS release build with the real core and docker Postgres
	dev/perf-release-dashboard.sh

lint: lint-proto lint-core lint-app ## Run all linters

lint-proto:
	cd proto && buf format --diff --exit-code && buf lint

lint-core:
	cd core && golangci-lint run --build-tags=integration

lint-core-duckdb:
	cd core && CGO_ENABLED=1 golangci-lint run --build-tags=integration,duckdb

lint-app:
	cd app && flutter analyze
	dart format --output=none --set-exit-if-changed $(DART_FILES)

db-up: ## Start test databases and wait until healthy
	$(COMPOSE) up -d --wait --wait-timeout 600

db-down: ## Stop test databases (data volumes are kept)
	$(COMPOSE) down

db-reset-mysql db-reset-mariadb: ## Delete this engine's data volume and recreate its seeded database
	@engine=$(@:db-reset-%=%); \
	volume=$$($(COMPOSE) config --format json | python3 -c 'import json,sys; print(json.load(sys.stdin)["volumes"][sys.argv[1]]["name"])' "$$engine") && \
	$(COMPOSE) rm -sf "$$engine" && \
	if docker volume inspect "$$volume" >/dev/null 2>&1; then docker volume rm "$$volume"; fi && \
	$(COMPOSE) up -d --wait --wait-timeout 600 "$$engine"

test-seed-utf8: ## Check UTF-8 seed values in running mysql, mariadb and seeded tidb
	dev/check-mysql-seed-utf8.sh

# Free memory while working on one engine: stop every compose service, then
# start only the named one (dependencies come along). Volumes are kept.
#   make db-only DB=documentdb
db-only: ## Stop all test databases, then start only DB=<service>
	@test -n "$(DB)" || { echo "usage: make db-only DB=<service>"; exit 2; }
	$(COMPOSE) down
	$(COMPOSE) up -d --wait --wait-timeout 600 $(DB)

db-postgres-replica-up: ## Start PostgreSQL primary and streaming replica profile
	$(COMPOSE) --profile postgres-replica up -d --wait --wait-timeout 300 postgres-replica

db-postgres-replica-down: ## Stop and remove the PostgreSQL replica container and volume
	$(COMPOSE) --profile postgres-replica rm -sf postgres-replica
	docker volume rm -f queravue-dev_postgres-replica >/dev/null 2>&1 || true

db-postgres-logical-up: ## Start PostgreSQL with wal_level=logical (real-time sync tests)
	$(COMPOSE) --profile postgres-logical up -d --wait --wait-timeout 300 postgres-logical

db-postgres-logical-down: ## Stop and remove the logical PostgreSQL container and volume
	$(COMPOSE) --profile postgres-logical rm -sf postgres-logical
	docker volume rm -f queravue-dev_postgres-logical >/dev/null 2>&1 || true

db-mongo-rs3-up: ## Start and seed the 3-member Mongo replica set profile
	$(COMPOSE) --profile mongo-rs3 up -d --wait --wait-timeout 300 mongo-rs3-1 mongo-rs3-2 mongo-rs3-3
	$(COMPOSE) --profile mongo-rs3 run --rm --no-deps mongo-rs3-seed

db-mongo-rs3-down: ## Stop and remove the 3-member Mongo replica set containers
	$(COMPOSE) --profile mongo-rs3 rm -sf mongo-rs3-seed mongo-rs3-3 mongo-rs3-2 mongo-rs3-1

db-mongo-sharded-up: ## Start and seed the sharded Mongo cluster profile
	$(COMPOSE) --profile mongo-sharded up -d --wait --wait-timeout 300 mongo-cfg mongo-shard1 mongo-shard2 mongo-mongos
	$(COMPOSE) --profile mongo-sharded run --rm --no-deps mongo-sharded-seed

db-mongo-sharded-down: ## Stop and remove the sharded Mongo cluster containers
	$(COMPOSE) --profile mongo-sharded rm -sf mongo-sharded-seed mongo-mongos mongo-shard2 mongo-shard1 mongo-cfg

db-redis-cluster-up: ## Start the 3-master Redis Cluster profile
	$(COMPOSE) --profile redis-cluster up -d --wait --wait-timeout 300 redis-cluster

db-redis-cluster-down: ## Stop and remove the Redis Cluster container
	$(COMPOSE) --profile redis-cluster rm -sf redis-cluster

DOCDB_URI ?= mongodb://queravue:Queravue_dev1@127.0.0.1:10260/?tls=true&tlsAllowInvalidCertificates=true&directConnection=true

test-docdb: ## DocumentDB smoke tests against the documentdb compose service (starts only that service)
	$(COMPOSE) up -d --wait --wait-timeout 300 documentdb
	cd core && QV_DOCDB_URI='$(DOCDB_URI)' go test -count=1 -tags=integration -run 'TestSmokeDocumentDB|TestIntegrationExplainDocumentDB' -v ./internal/engine/mongo/
	cd core && QV_DOCDB_URI='$(DOCDB_URI)' go test -count=1 -tags=integration -run TestSmokeShellDocumentDB -v ./internal/shell/

test-cosmos: ## Cosmos DB (Mongo API) smoke tests; needs QV_COSMOS_URI of a real account
	@test -n "$$QV_COSMOS_URI" || { echo "set QV_COSMOS_URI (see docs/engines/cosmosdb.md)"; exit 2; }
	cd core && go test -count=1 -tags=integration -run TestSmokeCosmosDB -v ./internal/engine/mongo/

seed-sqlite: ## Create dev/demo.sqlite with fake data
	rm -f dev/demo.sqlite && sqlite3 dev/demo.sqlite < dev/seed/sqlite/01_seed.sql
