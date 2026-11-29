# Getting Started

> **Status:** Stages 2–7 implemented (local source systems, Snowflake setup, Airbyte ingestion, dbt, governance, Airflow, CI/CD). Later sections are completed and validated in the stage that implements them · **Last updated:** 2026-11-27

## Quick start (new machine)

Follow the sections in order. Each step links to its details.

| # | Step | Where | Done once per… |
|---|---|---|---|
| 1 | Install WSL2 + Ubuntu, Git, Make, Docker Engine and uv | [2.1](#21-install-the-tools) | machine |
| 2 | Give WSL enough memory (needed from Stage 3) | [3](#3-wsl-configuration) | machine |
| 3 | Clone the repository and set the local Git identity | [4](#4-clone-the-repository) | clone |
| 4 | `make setup`: installs Python + dependencies, creates `.env` | [5](#5-local-configuration-stage-2) | clone |
| 5 | Edit `.env` and replace every `change-me` password | [5](#5-local-configuration-stage-2) | clone |
| 6 | `make up` → `make seed` → `make stats` → `make test` | [7.1](#71-source-systems-stage-2) | clone |

```bash
# Steps 3–6, after the tools are installed
cd ~
git clone git@github.com:EdnaldoM/sales-analytics-platform.git
cd sales-analytics-platform
git config user.name  "<your name>"
git config user.email "<your personal or GitHub noreply email>"
make setup        # creates .env: edit it now and replace every "change-me"
make up
make seed
make stats
make test
```

## 1. What runs where

| Runs locally (your machine) | Runs in the cloud (external services) |
|---|---|
| PostgreSQL (Docker Compose) | Snowflake: data warehouse |
| Data generator (Python, uv) | GitHub: repository, Actions (CI/CD), Container Registry |
| Airbyte (`abctl`) | |
| Airflow (Docker Compose) | |
| dbt (development) | |
| Power BI Desktop (Windows) | |

Local services are fully defined in the repository and rebuilt from it. External services need an account and a one-time configuration, described below.

## 2. Prerequisites

Only these tools are installed on the machine. Everything else (Python itself, Python packages, PostgreSQL, later Airbyte and Airflow) is installed by the project: Python packages into `.venv` by uv, services as Docker containers.

| Requirement | Minimum / note | Tested version (machine 1) | Needed from stage |
|---|---|---|---|
| Windows 10/11 with **WSL2** and Ubuntu 24.04 | macOS/Linux should work but are not tested | Ubuntu 24.04 | 2 |
| **RAM available to WSL ≥ 12 GB** | Airbyte alone needs ~8 GB. See [section 3](#3-wsl-configuration) | — | 3 |
| Docker Engine in WSL **or** Docker Desktop with WSL integration | Docker Compose v2+ | Engine 29.4.2 · Compose v5.1.3 | 2 |
| Git | 2.40+ | 2.43.0 | 1 |
| GitHub account with SSH key | — | — | 1 |
| GNU Make | Any 4.x. Not always present on a fresh WSL install | 4.3 | 2 |
| uv | 0.13+ (`required-version` in `pyproject.toml`). Installs Python 3.12 itself if missing | 0.13.9 | 2 |
| `abctl` (Airbyte CLI) | Install: `curl -LsfS https://get.airbyte.com \| bash -` ([guide](https://docs.airbyte.com/platform/deploying-airbyte/abctl)) | v0.30.4 | 3 |
| Snowflake account | **Enterprise** edition trial | — | 3 |
| Power BI Desktop | Windows only; free; Snowflake connector 2.0 (key pair) | November 2026 release (PBIR default) | 8 |

### 2.1. Install the tools

Commands from the official documentation. Run them once per machine; skip a tool if its version check already works.

**WSL2 + Ubuntu** (PowerShell as administrator, then restart Windows if asked):

```powershell
wsl --install -d Ubuntu-24.04
```

**Git and Make** (Ubuntu terminal):

```bash
sudo apt update
sudo apt install -y git make
git --version && make --version
```

**Docker Engine** ([official guide](https://docs.docker.com/engine/install/ubuntu/), apt repository method). Skip it if you use Docker Desktop with WSL integration instead.

```bash
# Add Docker's official GPG key
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

# Add the repository to Apt sources
sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
sudo apt update

# Install Docker Engine and the Compose plugin
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Run docker without sudo (post-install guide). Close and reopen the terminal afterwards
sudo usermod -aG docker $USER
```

Check in a new terminal: `docker run hello-world` and `docker compose version`. Membership in the `docker` group grants root-level access to the machine ([post-install guide](https://docs.docker.com/engine/install/linux-postinstall/)).

**uv** ([official guide](https://docs.astral.sh/uv/getting-started/installation/)). It installs into `~/.local/bin`, for your user only:

```bash
curl -LsSf https://astral.sh/uv/0.13.9/install.sh | sh   # tested version; drop "0.13.9/" for the latest
uv --version
```

Python does not need to be installed separately: `make setup` makes uv use a Python 3.12 that is already on the system, or download one.

## 3. WSL configuration

WSL2 uses 50% of the Windows RAM by default. On a 16 GB machine that is ~8 GB, which is not enough to run Airbyte and Airflow together.

Create or edit `C:\Users\<windows-user>\.wslconfig`:

```ini
[wsl2]
memory=12GB
```

Then run `wsl --shutdown` in PowerShell and reopen the Ubuntu terminal. Validate with `free -h` (total ≈ 12 Gi).

| Machine RAM | Recommended `memory` |
|---|---|
| 16 GB | 12GB |
| 24 GB+ | Default is enough (~12 GB); 16GB if available |

## 4. Clone the repository

```bash
# Clone INSIDE the WSL filesystem (~), never under /mnt/c
cd ~
git clone git@github.com:EdnaldoM/sales-analytics-platform.git
cd sales-analytics-platform

# Repository-local Git identity (not versioned: repeat on every machine)
git config user.name  "<your name>"
git config user.email "<your personal or GitHub noreply email>"
```

**Why not under `/mnt/c`?** Files on the Windows disk are accessed through a translation layer: Docker bind mounts become very slow, and file permissions and line endings behave differently.

## 5. Local configuration *(Stage 2+)*

```bash
make setup                # 1. uv creates .venv with Python 3.12 and the locked packages (uv.lock)
                          #    and copies .env.example to .env if .env does not exist yet
code .env                 # 2. open .env (or use nano) and replace every "change-me"
openssl rand -hex 16      #    generates a random password; run once per password
```

`make setup` runs `uv sync`, uv's equivalent of `python -m venv .venv` + `pip install -r requirements.txt`, with exact versions from `uv.lock`. Run it again after pulling changes to `pyproject.toml` or `uv.lock`. Without `make`, the same is `uv sync` + `cp .env.example .env`.

| Variable group | Variables | Notes |
|---|---|---|
| PostgreSQL | `POSTGRES_PORT`, `POSTGRES_PASSWORD`, `GENERATOR_PASSWORD`, `AIRBYTE_READER_PASSWORD` | Local only. Passwords are applied when the data volume is created; after changing them, run `make reset` |
| Data generator | `GENERATOR_SEED`, `GENERATOR_ANCHOR_DATE` | Empty = defaults (`42`, `2026-11-22`). Same values reproduce the same data |
| Snowflake | `SNOWFLAKE_ACCOUNT` | Account identifier (`<orgname>-<accountname>`). Private keys stay in `~/.snowflake/keys/`, never in `.env` |
| dbt | `DBT_SNOWFLAKE_USER`, `DBT_DEVELOPER` | Your Snowflake **login name** (sign-in page; may be an email and differ from the user name) and a short name for your schemas (`ANALYTICS_DEV.DBT_<DEVELOPER>_*`). Private key: `~/.snowflake/keys/dbt_dev.p8` |
| Airbyte | `AIRBYTE_WORKSPACE_ID`, `AIRBYTE_CLIENT_ID`, `AIRBYTE_CLIENT_SECRET` | Client id and secret: `make airbyte-credentials`. Workspace id: web UI URL (`/workspaces/<id>/...`) |

`.env` is git-ignored. Never commit it.

## 6. External services setup

### 6.1. Snowflake *(Stage 3)*

1. Create a 30-day trial at [signup.snowflake.com](https://signup.snowflake.com) with a **personal email**: edition **Enterprise**, cloud **AWS**, region **US East (N. Virginia)**. Activate it from the email, create your admin user and set up MFA (required for web sign-in).
2. Note the **account identifier** (`<orgname>-<accountname>`): in Snowsight, account menu (bottom left) → **Account** → **View account details**.
3. Run the setup scripts, generate the `AIRBYTE_SVC` key pair and register its public key: step by step in [infrastructure/snowflake/README.md](../infrastructure/snowflake/README.md).

### 6.2. GitHub Actions secrets *(Stage 7)*

Snowflake account identifier, CI and prod service users, private keys. Detailed list added in Stage 7.

### 6.3. Power BI *(Stage 8)*

Power BI Desktop (Windows) connects to `ANALYTICS.MARTS` as `ANALYST_DEMO` (role `ANALYST`, key pair). Step by step: [powerbi/README.md](../powerbi/README.md#open-the-project-on-a-machine). The Power BI machine needs only Power BI Desktop, Git and its own key pair: no WSL, Docker or `.env`.

## 7. Running the platform

### 7.1. Source systems *(Stage 2)*

Run from the repository root, in the WSL terminal:

```bash
make setup      # uv installs Python 3.12 and the locked dependencies; creates .env if missing
                # edit .env and replace every "change-me" password
make up         # start PostgreSQL and wait until it is healthy
make seed       # ~1.5 min: 24 months of history (deletes existing rows first)
make stats      # row counts per table
make simulate   # one run of new activity with real timestamps; repeat as often as you like
make test       # automated tests (~5 s, no database needed)
```

| Command | What it does | Repeatable? |
|---|---|---|
| `make seed` | Empties the three databases and rebuilds the history up to the anchor date. Same seed + same anchor date = identical data | Yes. It **discards** everything added by `simulate` |
| `make simulate` | One "tick" of activity: ~400 new orders, open orders and returns move to their next status, CRM segment changes, price and cost changes | Yes. Every run adds more. Not reproducible: it depends on the clock and the current data |
| `make psql DB=ecommerce` | Opens psql in one database (`ecommerce`, `crm` or `erp`) | — |
| `make reset` | Deletes the data volume and recreates empty databases (asks for confirmation) | — |

Expected counts after `make seed` with the defaults:

| Database | Table | Rows |
|---|---|---|
| ecommerce | `customers` · `orders` · `order_items` · `payments` | 50,000 · 400,000 · 1,004,208 · 434,234 |
| ecommerce | `returns` · `return_items` | 22,609 · 37,995 |
| crm | `customers` · `customer_contacts` | 48,115 · 83,749 |
| erp | `product_categories` · `products` · `product_cost_history` | 40 · 2,000 · 4,917 |

> **After Stage 3:** once Airbyte has synced the sources, a new `make seed` rewrites history with older `updated_at` values and reuses ids. Incremental syncs would miss it, so a re-seed must be followed by a full refresh of the Airbyte connections and of `RAW`.

### 7.2. Airbyte *(Stage 3)*

Airbyte runs in a local Kubernetes cluster that `abctl` creates inside a single Docker container (`airbyte-abctl-control-plane`, a [kind](https://kind.sigs.k8s.io/) cluster). The version is pinned in the `Makefile` (`AIRBYTE_CHART_VERSION`).

```bash
make airbyte-up            # first run: installs Airbyte (~20 min, ~10 GB of images); later runs: starts it
make airbyte-credentials   # login password and API client id/secret (do not share them)
make airbyte-down          # stop it when not in use: it takes ~5 GB of RAM
make stop-all              # stop Airflow, Airbyte and PostgreSQL: run before `wsl --shutdown` or turning off the PC
```

Sources, destination and connections are code in [infrastructure/airbyte/](../infrastructure/airbyte/) (Terraform, run from its Docker image: nothing to install):

```bash
make airbyte-plan          # shows what would be created, changed or deleted (changes nothing)
make airbyte-apply         # applies it after you type "yes"
```

| Setting | Value | Why |
|---|---|---|
| Sync mode | Incremental · Append + Deduped, cursor `updated_at`, table primary key | One current row per key in `RAW`; rows re-read on cursor ties replace themselves |
| Schedule | Manual | Airflow triggers syncs from Stage 6. Until then: **Sync now** in the web UI |
| Destination schema | `RAW.ECOMMERCE`, `RAW.CRM`, `RAW.ERP` | One schema per source database |
| Decimal type | `NUMBER(38,9)` | The connector default (`FLOAT`) is approximate |
| Trim whitespace | Off | The connector default trims text; Bronze keeps source values (quality issues Q1, Q5) |

The Terraform state (`terraform.tfstate`) stays in that folder, is git-ignored and contains secrets. If it is lost, `make airbyte-apply` creates duplicates: delete the old objects in the web UI first.

**Run and check a sync** (manual until Stage 6): in the web UI, open each connection → **Sync now**. Then run [infrastructure/snowflake/checks/row_counts.sql](../infrastructure/snowflake/checks/row_counts.sql) in Snowsight and compare with `make stats`: the counts must match, and `TOTAL_ROWS = DISTINCT_KEYS` on every table.

**After a `make seed`** (K-06): in each connection, menu **⋮** → **Refresh streams** → remove existing records, then sync.

Web UI: http://localhost:8000. Airbyte reaches PostgreSQL as **`sources-postgres:5432`**: `make up` and `make airbyte-up` connect the PostgreSQL container to the `kind` Docker network under that name.

### 7.3. dbt *(Stage 4)*

dbt Core runs from the uv environment (`make setup` installs it) with the project in [dbt/](../dbt/). Before the first run: developer access in Snowflake ([infrastructure/snowflake/README.md](../infrastructure/snowflake/README.md), step 5) and the `dbt` variables in `.env`.

```bash
make dbt-debug        # checks the installation, profiles.yml and the Snowflake connection
make dbt-build        # builds and tests everything in your schemas (ANALYTICS_DEV.DBT_<DEVELOPER>_*)
make dbt-build SELECT=stg_ecommerce__orders+   # one model and everything downstream
make dbt-freshness    # when Airbyte last loaded each source table
make dbt-docs         # documentation site at http://localhost:8085 (Ctrl+C to stop)
make dbt-build-prod   # PRODUCTION (ANALYTICS) as DBT_PROD_SVC; automated by Airflow from Stage 6
make governance-test  # access-control tests T-G1..T-G7 against production
make dbt ARGS="..."   # any other dbt command
```

### 7.4. Airflow *(Stage 6)*

Airflow runs from a project image ([airflow/Dockerfile](../airflow/Dockerfile)) with Docker Compose. Before the first start: the Airflow variables in `.env` (secrets and `AIRBYTE_CONNECTION_IDS` from `make airbyte-connection-ids`) and the `DBT_PROD_SVC` key in `~/.snowflake/keys/`.

```bash
make airflow-build    # build the image (Airflow + providers + dbt venv + DAGs + dbt project), ~5 min the first time
make airflow-test     # every DAG imports without errors
make airflow-up       # starts PostgreSQL, Airbyte and Airflow; web UI http://localhost:8080 (admin / AIRFLOW_ADMIN_PASSWORD)
make airflow-logs     # follow the scheduler, where tasks run
make airflow-down     # stop Airflow (then airbyte-down and down to stop everything)
```

| DAG | Schedule | What it does |
|---|---|---|
| `sales_pipeline` | Daily 06:00 New York | New data? → 3 Airbyte syncs → `dbt source freshness` → `dbt build --target prod`. Without new data the run ends as success with every task skipped |
| `simulate_source_activity` | Manual | One run of `make simulate`, from the UI |

DAGs are paused when first deployed: unpause them in the UI. The schedule runs only while the machine is on; after downtime the latest interval runs once.

### 7.5. CI/CD *(Stage 7)*

Every pull request runs `ci.yml` on GitHub (lint, tests, image build, dbt Slim CI); `main` accepts merges only with the four checks green. Locally, the same checks:

```bash
make lint         # ruff
make lint-sql     # SQLFluff (FIX=1 applies fixes)
make test         # pytest
make airflow-build && make airflow-test
```

Release and deploy ([ADR-0020](decisions/0020-ci-cd-with-github-actions.md)):

```bash
git tag -a vX.Y.Z -m "..." && git push origin vX.Y.Z   # release.yml publishes the image to GHCR
make deploy VERSION=vX.Y.Z                             # pull it and restart Airflow with it
make deploy VERSION=<previous tag>                     # rollback
```

One-time GitHub setup (repository owner): secrets `SNOWFLAKE_ACCOUNT` and `DBT_CI_PRIVATE_KEY` (`gh secret set`), branch protection on `main`, GitHub Pages with source "GitHub Actions". Optional repository variable `DOCS_CATALOG=true` adds the production catalog to the documentation site.

### 7.6. All commands

`make help` lists every command with a one-line description.

## 8. Clean-clone acceptance test

The project is considered **reproducible** only after this checklist passes on the **second computer**, starting from an empty WSL home directory.

| # | Check | Expected result |
|---|---|---|
| CC-01 | Clone the repository and configure the local Git identity | Clone succeeds; `git config user.email` shows the personal email |
| CC-02 | `make setup` | uv installs the pinned Python and dependencies from `uv.lock`; `.env` created from `.env.example` |
| CC-03 | Fill in `.env` | No other files needed outside Git (except private keys) |
| CC-04 | `make up` + `make seed` + `make test` | PostgreSQL healthy; row counts match [section 7.1](#71-source-systems-stage-2); all tests pass |
| CC-05 | Airbyte installed and configuration applied | Sources, destination and connections created from versioned configuration |
| CC-06 | Run an Airbyte sync | Rows in `RAW`; counts match PostgreSQL |
| CC-07 | `make dbt-build` (dev target) | All models and tests pass |
| CC-08 | `make airflow-up` and trigger `sales_pipeline` | DAG run succeeds end to end |
| CC-09 | Run the pipeline again without new data | Downstream tasks skipped |
| CC-10 | Open the Power BI project and refresh | Dashboard loads; Net Revenue matches the reconciliation query |
| CC-11 | Governance tests T-G1 to T-G8 | All as expected ([data-governance.md](governance/data-governance.md#61-governance-acceptance-tests-stage-5)) |

Results are recorded in [PROJECT_CONTEXT.md](../PROJECT_CONTEXT.md) and stored as evidence.

## 9. Troubleshooting

Known issues and fixes are added here as they are found during implementation.

| Symptom | Cause | Fix |
|---|---|---|
| `make up` fails with "port is already allocated" | Another PostgreSQL (or old project container) uses port 5432 | Stop it (`docker ps`, then `docker stop <name>`), or set another `POSTGRES_PORT` in `.env` |
| `password authentication failed` after editing `.env` | Passwords are applied only when the volume is created | `make reset` (deletes the data), then `make seed` |
| Containers from other projects start again after `wsl --shutdown` | Their restart policy is `always` | `docker update --restart=no <name>` and `docker stop <name>` |
| `Missing .env` | `.env` is not versioned | `make setup`, then edit the passwords |
| Airbyte UI never answers after `wsl --shutdown` or a PC shutdown; node logs show `cpu.weight: no such file or directory` | Airbyte (kind) was killed while running and restarted during boot: its Kubernetes lost its cgroup controllers | Prevention: `make stop-all` before shutting down (the restart policy is already `no`). Recovery: see K-31 in PROJECT_CONTEXT |
| Machine slow while Airbyte runs | Airbyte uses ~5 GB of RAM and much CPU during start-up; WSL keeps memory it has used | `make airbyte-down` when not in use; `wsl --shutdown` (PowerShell) returns all memory to Windows |
| Airbyte source check fails: host `sources-postgres` not found | PostgreSQL was recreated after Airbyte started and is not on the `kind` network | `make up` (reconnects it) |
| A dbt command looks for another project's state or manifest | `DBT_DEFER`, `DBT_DEFER_STATE` or similar exported by the shell (`~/.bashrc`) for another project | `make dbt*` already ignores them; for other tools, keep per-project variables in that project (e.g. direnv) |
| `make dbt-debug`: `JWT token is invalid` | `DBT_SNOWFLAKE_USER` is the user NAME, but key-pair sign-in matches the **LOGIN_NAME** | Use the `LOGIN_NAME` shown by `DESC USER <name>` (for trial accounts often the sign-up email) |
| `make airflow-up`: `required variable ... is missing a value` | An Airflow variable is empty in `.env` | Fill it (section 7.4); `AIRBYTE_CONNECTION_IDS` comes from `make airbyte-connection-ids` |
| PostgreSQL 18 ignores a volume mounted at `/var/lib/postgresql/data` | PostgreSQL 18+ images keep data in `/var/lib/postgresql/<major>/docker` | The Compose file mounts the volume at `/var/lib/postgresql` (already done) |
