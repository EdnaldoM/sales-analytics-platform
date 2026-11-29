# Developer commands for the Sales Analytics Platform.
# Run `make` or `make help` to list them.
#
# Recipe lines MUST be indented with a TAB character, not spaces.

SHELL := /bin/bash
.DEFAULT_GOAL := help

ENV_FILE := .env
COMPOSE  := docker compose --env-file $(ENV_FILE) -f infrastructure/postgres/compose.yaml
# Runs the generator inside the uv environment, with the variables from .env
GENERATOR := uv run --env-file $(ENV_FILE) python -m data_generator

# Database used by `make psql`. Override on the command line: make psql DB=crm
DB ?= postgres

# Airbyte, installed by abctl (version: `abctl version`, see PROJECT_CONTEXT.md).
# Chart versions: https://airbytehq.github.io/charts (chart X.Y.Z = Airbyte X.Y.Z)
AIRBYTE_CHART_VERSION := 2.6.0
AIRBYTE_PORT          := 8000
# Docker container that runs the kind cluster created by abctl
AIRBYTE_NODE          := airbyte-abctl-control-plane
# Host name of PostgreSQL as seen from Airbyte (also the default in infrastructure/airbyte/variables.tf)
AIRBYTE_PG_HOST       := sources-postgres
# Terraform for the Airbyte configuration, run from its Docker image
TERRAFORM             := infrastructure/airbyte/tf.sh

# dbt runs from the dbt/ folder with the variables from .env.
# profiles.yml is in dbt/ (versioned, no secrets). The private key path can be
# overridden in the shell: make dbt-debug DBT_PRIVATE_KEY_PATH=/path/to/key.p8
DBT_PRIVATE_KEY_PATH ?= $(HOME)/.snowflake/keys/dbt_dev.p8
# Production builds use the service user DBT_PROD_SVC and its own key
DBT_PROD_KEY_PATH ?= $(HOME)/.snowflake/keys/dbt_prod_svc.p8
# env -u: ignore dbt settings exported by the shell for other projects (defer,
# state, git credentials), so this project always runs with its own configuration.
DBT_ISOLATE := env -u DBT_DEFER -u DBT_DEFER_STATE -u DBT_STATE -u DBT_FAVOR_STATE \
	-u DBT_ENV_SECRET_GIT_CREDENTIAL
DBT := cd dbt && $(DBT_ISOLATE) DBT_PROFILES_DIR=. DBT_PRIVATE_KEY_PATH=$(DBT_PRIVATE_KEY_PATH) \
	uv run --env-file ../$(ENV_FILE) dbt

# Airflow (local): image built from airflow/Dockerfile, run with airflow/compose.yaml
AIRFLOW_IMAGE ?= sales-analytics-airflow:dev
# Released images (release workflow, on version tags); GHCR names are lowercase
GHCR_IMAGE ?= ghcr.io/ednaldom/sales-analytics-airflow
AIRFLOW_COMPOSE := AIRFLOW_UID=$$(id -u) AIRFLOW_IMAGE=$(AIRFLOW_IMAGE) \
	docker compose --progress plain --env-file $(ENV_FILE) -f airflow/compose.yaml
UV_EXPORT := uv export --no-default-groups --no-hashes --no-header --no-annotate --format requirements-txt

# Targets that are command names, not files
.PHONY: help setup check-env up down ps logs psql reset seed simulate stats test lint format \
	airbyte-up airbyte-down airbyte-credentials airbyte-upgrade airbyte-network airbyte-no-autostart \
	airbyte-plan airbyte-apply \
	dbt dbt-deps dbt-debug dbt-build dbt-build-prod dbt-freshness dbt-docs governance-test \
	airflow-requirements airflow-build airflow-up airflow-down airflow-logs airflow-test airbyte-connection-ids lint-sql deploy stop-all

help: ## Show this list of commands
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*## "} {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ---------------------------------------------------------------
# Setup
# ---------------------------------------------------------------
setup: ## Install Python dependencies and create .env from the template if missing
	uv sync
	@if [ ! -f $(ENV_FILE) ]; then \
		cp .env.example $(ENV_FILE); \
		echo "Created $(ENV_FILE) from .env.example: set your passwords before 'make up'."; \
	fi

# Internal helper (no "##", so it is not listed by `make help`)
check-env:
	@test -f $(ENV_FILE) || { echo "Missing $(ENV_FILE). Run 'make setup' and set the passwords."; exit 1; }

# ---------------------------------------------------------------
# PostgreSQL (operational sources)
# ---------------------------------------------------------------
up: check-env ## Start PostgreSQL and wait until it is healthy
	$(COMPOSE) up -d --wait
	@$(MAKE) --no-print-directory airbyte-network

down: check-env ## Stop and remove the container (the data volume is kept)
	$(COMPOSE) down

ps: check-env ## Show the container status
	$(COMPOSE) ps

logs: check-env ## Follow the PostgreSQL logs (Ctrl+C to exit)
	$(COMPOSE) logs -f postgres

psql: check-env ## Open psql as superuser (choose the database with DB=ecommerce|crm|erp)
	$(COMPOSE) exec postgres psql -U postgres -d $(DB)

reset: check-env ## DELETE the data volume and recreate empty databases
	@read -r -p "This deletes all source data. Type 'yes' to continue: " answer \
		&& [ "$$answer" = "yes" ] || { echo "Cancelled."; exit 1; }
	$(COMPOSE) down -v
	$(COMPOSE) up -d --wait

# ---------------------------------------------------------------
# Data generator
# ---------------------------------------------------------------
seed: up ## Rebuild the historical source data (deletes existing rows). Options: SEED=n ANCHOR=YYYY-MM-DD
	$(GENERATOR) seed $(if $(SEED),--seed $(SEED)) $(if $(ANCHOR),--anchor-date $(ANCHOR))

simulate: up ## Add one run of new source activity (real timestamps). Options: ORDERS=n
	$(GENERATOR) simulate $(if $(ORDERS),--orders $(ORDERS))

stats: check-env ## Show row counts per table in the source databases
	$(GENERATOR) stats

# ---------------------------------------------------------------
# Airbyte (local, installed by abctl in a kind cluster)
# ---------------------------------------------------------------
airbyte-up: up ## Install Airbyte on the first run, start it afterwards (http://localhost:8000)
	@if docker container inspect $(AIRBYTE_NODE) >/dev/null 2>&1; then \
		docker start $(AIRBYTE_NODE) >/dev/null; \
		echo "Airbyte started. The web UI takes 1-3 minutes to answer at http://localhost:$(AIRBYTE_PORT)"; \
	else \
		abctl local install --chart-version $(AIRBYTE_CHART_VERSION) --port $(AIRBYTE_PORT) --no-browser; \
	fi
	@$(MAKE) --no-print-directory airbyte-no-autostart
	@$(MAKE) --no-print-directory airbyte-network

airbyte-down: ## Stop Airbyte (configuration and sync history are kept)
	docker stop $(AIRBYTE_NODE)
	@$(MAKE) --no-print-directory airbyte-no-autostart

# Internal helper: kind creates its container with restart policy "on-failure".
# After `wsl --shutdown` or a Docker restart, Docker would start Airbyte again
# (~5 GB of RAM) and the cluster often comes back half-broken. "no" = Airbyte
# starts only with `make airbyte-up`.
airbyte-no-autostart:
	@docker update --restart=no $(AIRBYTE_NODE) >/dev/null 2>&1 || true

airbyte-credentials: ## Show the Airbyte login (email, password) and API client id and secret
	abctl local credentials

airbyte-upgrade: ## Install or upgrade to AIRBYTE_CHART_VERSION (configuration is kept)
	abctl local install --chart-version $(AIRBYTE_CHART_VERSION) --port $(AIRBYTE_PORT) --no-browser

# Sources, destination and connections as code (Terraform in Docker, see tf.sh)
airbyte-plan: check-env ## Show what Terraform would change in Airbyte (changes nothing)
	$(TERRAFORM) init -input=false >/dev/null
	$(TERRAFORM) plan

airbyte-apply: check-env ## Create or update sources, destination and connections (asks for "yes")
	$(TERRAFORM) init -input=false >/dev/null
	$(TERRAFORM) apply

# Internal helper: lets Airbyte reach PostgreSQL. Airbyte runs inside the kind
# container, where "localhost" is that container, not this machine. The
# PostgreSQL container joins kind's Docker network under the name in
# AIRBYTE_PG_HOST. Its published port stays bound to 127.0.0.1.
# Does nothing if Airbyte is not installed (no kind network) or PostgreSQL is down.
airbyte-network:
	@pg=$$($(COMPOSE) ps -q postgres 2>/dev/null); \
	if [ -n "$$pg" ] && docker network inspect kind >/dev/null 2>&1; then \
		if docker network inspect kind --format '{{range .Containers}}{{.Name}} {{end}}' \
			| grep -qw "$$(docker inspect --format '{{.Name}}' $$pg | tr -d /)"; then \
			: already connected; \
		else \
			docker network connect --alias $(AIRBYTE_PG_HOST) kind $$pg \
				&& echo "PostgreSQL reachable from Airbyte as $(AIRBYTE_PG_HOST):5432"; \
		fi; \
	fi

# ---------------------------------------------------------------
# dbt (development target: your own schemas in ANALYTICS_DEV)
# ---------------------------------------------------------------
dbt-deps: check-env ## Install the dbt packages listed in dbt/packages.yml
	$(DBT) deps

dbt-debug: check-env ## Check the dbt installation and the Snowflake connection
	$(DBT) debug

dbt-build: check-env dbt-deps ## Build and test everything (models, seeds, snapshots, tests). Options: SELECT=...
	$(DBT) build $(if $(SELECT),--select $(SELECT))

dbt-build-prod: check-env dbt-deps ## Build and test PRODUCTION (ANALYTICS) as DBT_PROD_SVC. Airflow does this from Stage 6
	$(MAKE) --no-print-directory dbt ARGS="build --target prod" DBT_PRIVATE_KEY_PATH=$(DBT_PROD_KEY_PATH)

governance-test: check-env ## Run the governance acceptance tests T-G1..T-G7 against production (Snowflake)
	$(DBT_ISOLATE) DBT_PRIVATE_KEY_PATH=$(DBT_PRIVATE_KEY_PATH) \
		uv run --env-file $(ENV_FILE) python infrastructure/snowflake/checks/governance_tests.py

dbt-freshness: check-env ## Check when Airbyte last loaded each source table
	$(DBT) source freshness

dbt-docs: check-env dbt-deps ## Generate the documentation site and open it at http://localhost:8085
	$(DBT) docs generate
	$(DBT) docs serve --port 8085 --no-browser

dbt: check-env ## Run any dbt command. Example: make dbt ARGS="run --select stg_ecommerce__orders"
	$(DBT) $(ARGS)

# ---------------------------------------------------------------
# Airflow (local orchestration: needs Airbyte and PostgreSQL running)
# ---------------------------------------------------------------
airflow-requirements: ## Export pinned dbt and generator requirements from uv.lock for the image
	$(UV_EXPORT) --group dbt -o airflow/requirements-dbt.txt
	$(UV_EXPORT) --group generator -o airflow/requirements-generator.txt

airflow-build: ## Build the Airflow image (Airflow + providers + dbt venv + DAGs + dbt project)
	docker build -f airflow/Dockerfile -t $(AIRFLOW_IMAGE) .

airflow-up: check-env airbyte-up ## Start Airflow at http://localhost:8080 (user admin, password AIRFLOW_ADMIN_PASSWORD)
	mkdir -p airflow/logs
	$(AIRFLOW_COMPOSE) up -d --wait

airflow-down: check-env ## Stop Airflow (the metadata database volume is kept)
	$(AIRFLOW_COMPOSE) down

stop-all: check-env ## Stop EVERYTHING cleanly (Airflow, Airbyte, PostgreSQL). Run before shutting down WSL or the PC
	-$(AIRFLOW_COMPOSE) down
	-@docker container inspect $(AIRBYTE_NODE) >/dev/null 2>&1 && $(MAKE) --no-print-directory airbyte-down
	$(COMPOSE) down
	@echo "All stopped. Safe to run 'wsl --shutdown' or turn off the PC."

airflow-logs: check-env ## Follow the scheduler logs, where tasks run (Ctrl+C to exit)
	$(AIRFLOW_COMPOSE) logs -f airflow-scheduler

airflow-test: ## Check that every DAG imports without errors (runs inside the image)
	docker run --rm --entrypoint python -e AIRFLOW__CORE__LOAD_EXAMPLES=false \
		-v ./airflow/tests:/opt/tests:ro $(AIRFLOW_IMAGE) \
		/opt/tests/check_dags.py

deploy: check-env ## Run a RELEASED image from GHCR (built by the release workflow): make deploy VERSION=vX.Y.Z
	@test -n "$(VERSION)" || { echo "Usage: make deploy VERSION=vX.Y.Z"; exit 1; }
	docker pull $(GHCR_IMAGE):$(VERSION)
	$(MAKE) --no-print-directory airflow-up AIRFLOW_IMAGE=$(GHCR_IMAGE):$(VERSION)
	@echo "Airflow is running $(GHCR_IMAGE):$(VERSION). Rollback: make deploy VERSION=<previous tag>"

airbyte-connection-ids: check-env ## Print the Airbyte connection ids as one line of JSON (for AIRBYTE_CONNECTION_IDS)
	@$(TERRAFORM) output -json connection_ids 2>/dev/null | tr -d ' \n'; echo

# ---------------------------------------------------------------
# Code quality
# ---------------------------------------------------------------
test: ## Run the automated tests (no database needed)
	uv run pytest

lint: ## Check Python code style and common bugs (ruff)
	uv run ruff check .
	uv run ruff format --check .

lint-sql: ## Check the dbt SQL style (SQLFluff, conventions in dbt/README.md). FIX=1 applies fixes
	cd dbt && uv run sqlfluff $(if $(FIX),fix -f,lint) models tests --config .sqlfluff

format: ## Fix Python formatting and auto-fixable issues (ruff)
	uv run ruff format .
	uv run ruff check --fix .
