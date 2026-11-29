# Project Context

> Living document that keeps the technical context of the project across work sessions. **Updated at the end of every stage.**
>
> **Current stage:** Final validation (clean-clone test, `v1.0.0`) · **Status:** Pending · **Last completed:** Stage 8 (`v0.8.0`) · **Last updated:** 2026-11-29

## 1. Current architecture (summary)

```
Python/Faker → PostgreSQL (ecommerce, crm, erp) → Airbyte (cursor incremental)
  → Snowflake RAW (Bronze) → dbt: STAGING / INTERMEDIATE / SNAPSHOTS (Silver) → MARTS (Gold, star schema)
  → Power BI (role ANALYST, PII masked)
Orchestration: Airflow 3 (Docker Compose, LocalExecutor) · CI/CD: GitHub Actions + GHCR
```

Details: [docs/architecture/architecture-overview.md](docs/architecture/architecture-overview.md)

## 2. Approved decisions

### 2.1. Business and modeling

| # | Decision | Reference |
|---|---|---|
| D-01 | Fictional company **Cedar & Co.**: US online retailer, home & lifestyle goods, USD, state sales tax, timezone America/New_York | [business-context.md](docs/business/business-context.md) |
| D-02 | Net Revenue = Gross − Discounts − Returns; recognized at order date (`paid`, `shipped`, `delivered`) | [ADR-0004](docs/decisions/0004-net-revenue-recognition-rules.md) |
| D-03 | Cancelled orders excluded from Gross; reported as Cancelled Order Value | ADR-0004 |
| D-04 | Returns reduce revenue on the **refund date**, only when `refunded`, net of tax; cohort view available as analysis | ADR-0004 |
| D-05 | Order coupons allocated proportionally to items; shipping and tax excluded | ADR-0004 |
| D-06 | Gross Margin in scope, with cost from ERP `product_cost_history` | [ADR-0014](docs/decisions/0014-customer-history-via-source-snapshot.md) |
| D-07 | Region = order shipping state → census region (seed) | [data-model.md](docs/architecture/data-model.md) |
| D-08 | Source tables as documented, including e-commerce `customers`, `returns`, `return_items` and ERP `product_cost_history`; guest checkout (~5%) | [source-systems.md](docs/architecture/source-systems.md) |
| D-09 | 12 planned data quality issues (Q1–Q12); 24 months of history; ~1M order items | source-systems.md |
| D-10 | `fct_sales` (order item, all statuses + `is_recognized_sale`), `fct_returns` (refunded return items) | [ADR-0013](docs/decisions/0013-separate-sales-and-returns-facts.md) |
| D-11 | `dim_customer` anchored on the e-commerce account, enriched by CRM; SCD2 on segment via **snapshot of the CRM source**; CRM-only customers out of Gold | ADR-0014 |
| D-12 | Payments stay in Silver (reconciliation tests only); no aggregate marts initially | data-model.md |
| D-13 | Hash surrogate keys; unknown members `-1` | data-model.md |

### 2.2. Architecture and platform

| # | Decision | Reference |
|---|---|---|
| D-14 | Medallion architecture with dimensional Gold | [ADR-0002](docs/decisions/0002-medallion-architecture-with-dimensional-gold.md) |
| D-15 | **Snowflake Enterprise** trial (Databricks Free Edition rejected) | [ADR-0003](docs/decisions/0003-use-snowflake-enterprise-as-data-warehouse.md) |
| D-16 | Snowflake account created **only at the start of Stage 3**. After the trial: on-demand with a low cap, or a new account rebuilt from scripts | ADR-0003 |
| D-17 | Snowflake layout: databases `RAW`, `ANALYTICS`, `ANALYTICS_DEV`; warehouses `INGEST_WH`, `TRANSFORM_WH`, `REPORTING_WH`; roles `LOADER`, `TRANSFORMER`, `TRANSFORMER_PROD`, `ANALYST` | [architecture-overview.md](docs/architecture/architecture-overview.md#4-snowflake-layout) |
| D-18 | Snowflake configuration as versioned SQL; Terraform migration as a post-v1.0.0 improvement | [ADR-0007](docs/decisions/0007-snowflake-configuration-as-versioned-sql.md) |
| D-19 | PostgreSQL: one container, three databases | [ADR-0005](docs/decisions/0005-simulate-sources-as-postgres-databases.md) |
| D-20 | Cursor-based incremental ingestion on `updated_at`; no hard deletes | [ADR-0006](docs/decisions/0006-cursor-based-incremental-ingestion.md) |
| D-21 | Airflow with official Docker Compose (LocalExecutor), not Astro CLI | [ADR-0008](docs/decisions/0008-airflow-with-docker-compose.md) |
| D-22 | dbt run by BashOperator from an isolated virtualenv inside the Airflow image | [ADR-0009](docs/decisions/0009-run-dbt-with-bashoperator-in-isolated-venv.md) |
| D-23 | Deployment as a versioned image in GHCR, pulled by the local host | [ADR-0010](docs/decisions/0010-container-image-deployment-model.md) |
| D-24 | Source activity simulation outside the main DAG; `ShortCircuitOperator` skips runs without new data | [ADR-0015](docs/decisions/0015-skip-pipeline-when-no-new-data.md) |
| D-25 | PII = email and phone; partial dynamic masking in Gold; names not masked (documented) | [data-governance.md](docs/governance/data-governance.md) |

### 2.3. DataOps and tooling

| # | Decision | Reference |
|---|---|---|
| D-26 | GitHub Flow, squash merge, Conventional Commits, SemVer tag per stage | [ADR-0011](docs/decisions/0011-github-flow-and-semantic-versioning.md) |
| D-27 | Public repository from the first push | ADR-0011 |
| D-28 | uv for Python, Make as command entry point | [ADR-0012](docs/decisions/0012-uv-and-make-for-local-tooling.md) |
| D-29 | `.gitattributes` enforcing LF line endings | — |
| D-30 | Repository-local Git identity (personal email); the global Git identity of the machine is not used | — |
| D-31 | Diagrams: Mermaid for ERDs and flows; diagrams.net (`.drawio.svg`) for the architecture overview | [docs/README.md](docs/README.md#diagrams) |
| D-32 | MIT license; repository made public on 2026-11-23 | [LICENSE](LICENSE) |

### 2.4. Stage 2: source systems and data generator

| # | Decision | Reference |
|---|---|---|
| D-33 | Image `postgres:18.7`; named volume mounted at `/var/lib/postgresql` (PostgreSQL 18+ layout); port bound to `127.0.0.1`; memory limit 1 GB; TCP healthcheck | `infrastructure/postgres/compose.yaml` |
| D-34 | Roles: `generator` owns databases and tables; `airbyte_reader` is read-only (`CONNECT`, `USAGE`, `SELECT` + default privileges); `PUBLIC` revoked | `infrastructure/postgres/init/` |
| D-35 | `updated_at` maintained by `BEFORE UPDATE` triggers `WHEN (OLD IS DISTINCT FROM NEW)`: no-op updates do not move the cursor | `infrastructure/postgres/init/` |
| D-36 | Generator as a Python package (`python -m data_generator`), Faker + psycopg; bulk load with `COPY`; one transaction per database; dependency groups in `pyproject.toml` | `data_generator/` |
| D-37 | Reproducibility: default seed `42`, anchor date `2026-11-22`; one independent random stream per domain (`random.Random("<seed>:<stream>")`) | `data_generator/config.py` |
| D-38 | Clean data first; quality issues Q1–Q12 injected in a separate step (`quality.py`) with explicit rates and its own random stream. Q8 and Q9 are inherent to the generation | `data_generator/quality.py` |
| D-39 | All time arithmetic in UTC; conversion to each system's convention only when a row is built (daylight saving time makes local wall-clock comparisons wrong) | `data_generator/timeutils.py` |
| D-40 | Coupon rounding residual goes to the item with the largest base, **the first one by line number on ties**. dbt must apply the same rule | [metrics-definition.md](docs/business/metrics-definition.md) |
| D-41 | Orders generated as monthly batches (Python generator) to keep memory low (~220 MB peak) | `data_generator/orders.py` |
| D-42 | `make simulate`: one "tick" per run with real timestamps (database defaults and triggers), three independent transactions, same quality issues as the history; not reproducible by design | `data_generator/simulate.py` |
| D-43 | Automated tests run on a small in-memory dataset, without a database: business rules on clean data, structural rules on data with issues | `tests/` |

### 2.5. Stage 3: Snowflake + Airbyte

| # | Decision | Reference |
|---|---|---|
| D-44 | Airbyte installed with `abctl` v0.30.4, chart/platform **2.6.0** pinned in the `Makefile` (`AIRBYTE_CHART_VERSION`) | `Makefile` |
| D-45 | Snowflake setup SQL run by the administrator in Snowsight (not Snowflake CLI); 5 ordered, idempotent scripts + read-only checks | [infrastructure/snowflake/](infrastructure/snowflake/README.md) |
| D-46 | `AIRBYTE_SVC`: `TYPE = SERVICE`, key-pair authentication (unencrypted PKCS#8, `chmod 600`, in `~/.snowflake/keys/`), role `LOADER`. dbt users follow the same pattern (Stages 4 and 7) | `05_users.sql` |
| D-47 | `RAW` schemas `ECOMMERCE`, `CRM`, `ERP`, `AIRBYTE_INTERNAL` created by the setup script and owned by `LOADER`; `LOADER` also has `CREATE SCHEMA` on `RAW` | `04_databases.sql` |
| D-48 | Airbyte reaches PostgreSQL through the `kind` Docker network as `sources-postgres:5432`; the published port stays bound to `127.0.0.1` | `Makefile` (`airbyte-network`) |
| D-49 | Account resource monitor: 20 credits per month (notify 50% and 75%, suspend 100%, suspend immediately 110%); warehouses X-Small, auto-suspend 60 s, statement timeout 1 h | `01_resource_monitor.sql`, `03_warehouses.sql` |
| D-50 | Sync mode *Incremental · Append + Deduped* (cursor `updated_at`, table primary key); dbt reads `RAW.<SYSTEM>.<TABLE>`; watermark `_AIRBYTE_EXTRACTED_AT`; Airbyte configured with Terraform; Airbyte kept, dlt documented as alternative (P-01, P-02, P-03, P-11) | [ADR-0016](docs/decisions/0016-airbyte-ingestion-configuration.md) |
| D-51 | Snowflake destination: `NUMBER(38,9)` for decimals and `trim_space = false` (connector defaults are `FLOAT` and `true`); internal schema `AIRBYTE_INTERNAL`; manual schedule until Stage 6; new source columns propagated | `infrastructure/airbyte/main.tf` |

### 2.6. Stage 4: dbt

| # | Decision | Reference |
|---|---|---|
| D-52 | dbt Core **1.12** (not dbt v2), `dbt` dependency group in the uv project, project in `dbt/`, commands via `make dbt-*` | [ADR-0017](docs/decisions/0017-dbt-transformation-layer.md) |
| D-53 | Developer access: key pair on the personal Snowflake user, role `TRANSFORMER`; profile uses the **login name** | ADR-0017 |
| D-54 | `06_transform_grants.sql`: dbt roles read `RAW` source schemas (current and future tables), create schemas in `ANALYTICS_DEV` / `ANALYTICS` | `infrastructure/snowflake/setup/` |
| D-55 | Schemas: `DBT_<DEVELOPER>_<FOLDER>` (dev), `CI_PR_<n>_<FOLDER>` (CI), `<FOLDER>` (prod) | `dbt/macros/generate_schema_name.sql` |
| D-56 | `profiles.yml` versioned without secrets; targets dev, ci, prod | `dbt/profiles.yml` |
| D-57 | Tests: generic per model, singular DQ-01…DQ-08 + integrity, unit tests for money and matching rules, source freshness | ADR-0017 |
| D-58 | Conventions: YAML next to each model, import CTEs only for `ref`/`source`, no table aliases, no vertical alignment (SQLFluff in Stage 7) | [dbt/README.md](dbt/README.md) |
| D-59 | `make dbt*` ignores `DBT_*` variables exported by the shell for other projects | `Makefile` |
| D-60 | Incremental facts: `merge`, watermark = latest load of item or header, lookback 3 days, `on_schema_change = append_new_columns` (P-04); intermediate views except identity resolution (P-05) | ADR-0017 |

### 2.7. Stage 5: governance

| # | Decision | Reference |
|---|---|---|
| D-61 | Grants as SQL owned by governance (schema-level future grants), not dbt `grants`; production schemas pre-created, owner `TRANSFORMER_PROD`; `ANALYST` reads `MARTS` only; `TRANSFORMER` reads all `ANALYTICS` (P-06a) | [ADR-0018](docs/decisions/0018-access-and-pii-masking.md) |
| D-62 | Tag-based masking: tag `GOVERNANCE.TAGS.PII` (`email`, `phone`) + policy `PII_STRING_MASK`; clear for `TRANSFORMER`/`TRANSFORMER_PROD` (P-06b) | ADR-0018 |
| D-63 | dbt classifies PII in YAML (`meta: {pii: ...}`); post-hook `apply_pii_tags` tags the columns after every build | `dbt/macros/apply_pii_tags.sql` |
| D-64 | Governance objects in database `GOVERNANCE`, owned by `ACCOUNTADMIN`; dbt roles have `APPLY` on the tag | `07_governance.sql` |
| D-65 | `DBT_PROD_SVC` and the first production build moved to Stage 5 (`make dbt-build-prod`); `ANALYST_DEMO` moved to Stage 8 | ADR-0018 |
| D-66 | Contracts enforced on the 6 Gold models; freshness warn 26 h / error 50 h; expected-anomaly tests (orphan SKU < 0.5%, unmatched < 35%, warn) | `dbt/models/marts/*.yml`, `dbt/tests/` |
| D-67 | Governance tests T-G1…T-G7 automated (`make governance-test`, Python connector, `USE SECONDARY ROLES NONE`) | [evidence](docs/governance/evidence/stage-5-governance-tests.md) |

### 2.8. Stage 6: Airflow

| # | Decision | Reference |
|---|---|---|
| D-68 | Airflow 3.4.0 (Python 3.12) + providers pinned to the official constraints | [ADR-0019](docs/decisions/0019-airflow-local-deployment.md) |
| D-69 | One image: Airflow + providers, `/opt/dbt-venv`, `/opt/generator-venv`, dbt project with packages, DAGs; no secrets | `airflow/Dockerfile` |
| D-70 | Trimmed official Compose, LocalExecutor, 6 services with memory limits, SimpleAuthManager | `airflow/compose.yaml` |
| D-71 | Airflow joins the `kind` network: `sources-postgres`, `airbyte-abctl-control-plane` | ADR-0019 |
| D-72 | Connections as `AIRFLOW_CONN_*` from `.env`; `airbyte_connection_ids` variable; prod key mounted read-only | ADR-0019 |
| D-73 | `check_new_source_data`: source newer than RAW **or** RAW newer than Gold | ADR-0019, ADR-0015 update |
| D-74 | Airbyte trigger (async) + deferrable sensor, 3 connections in parallel | `airflow/dags/sales_pipeline.py` |
| D-75 | `dbt source freshness` → `dbt build --target prod` (`BashOperator`) | ADR-0019 |
| D-76 | Manual DAG `simulate_source_activity` | `airflow/dags/` |
| D-77 | Daily 06:00 America/New_York, `catchup=False`, `max_active_runs=1`, 2 retries | ADR-0019 |
| D-78 | DAG integrity check inside the image (`make airflow-test`) | `airflow/tests/check_dags.py` |

### 2.9. Stage 7: CI/CD

| # | Decision | Reference |
|---|---|---|
| D-79 | CI on every pull request: `python`, `sql-lint`, `airflow-image`, `dbt` (required checks) | [ADR-0020](docs/decisions/0020-ci-cd-with-github-actions.md) |
| D-80 | Slim CI: `state:modified+ --defer` against the production manifest, `DBT_CI_SVC` in `CI_PR_<n>_*`; full build without manifest | ADR-0020 |
| D-81 | `pr-cleanup.yml` drops `CI_PR_<n>_*` when the pull request closes | `dbt/macros/drop_ci_schemas.sql` |
| D-82 | `release.yml`: tag `v*` → image in GHCR (`vX.Y.Z`, `latest`) | ADR-0020 |
| D-83 | Manual deployment `make deploy VERSION=...`; rollback = previous tag | `Makefile` |
| D-84 | No `cd-dbt.yml`: production dbt only inside Airflow (updates ADR-0010) | ADR-0020 |
| D-85 | dbt docs on GitHub Pages (`docs.yml`), optional production catalog (`DOCS_CATALOG=true`) | ADR-0020 |
| D-86 | Actions pinned to release tags; secrets via environment variables | `.github/workflows/` |
| D-87 | Airbyte container restart policy set to `no` by `make airbyte-up/down`; `make stop-all` stops Airflow, Airbyte and PostgreSQL before shutting down WSL or the PC | `Makefile` |

### 2.10. Stage 8: Power BI

| # | Decision | Reference |
|---|---|---|
| D-88 | `ANALYST_DEMO`: `PERSON`, role `ANALYST`, `REPORTING_WH`, secondary roles off, key pair only | [ADR-0021](docs/decisions/0021-power-bi-semantic-model-and-report.md) |
| D-89 | One key per machine (`RSA_PUBLIC_KEY`, `RSA_PUBLIC_KEY_2`) | ADR-0021 |
| D-90 | Import mode on `ANALYTICS.MARTS` | ADR-0021 |
| D-91 | Connection parameters; server kept out of commits (`skip-worktree`) | [powerbi/README.md](powerbi/README.md) |
| D-92 | PBIP: TMDL model written as code, PBIR pages generated and polished in Desktop | ADR-0021 |
| D-93 | 6 tables, single-direction relationships, date table, inactive order-date relationship for the cohort view | ADR-0021 |
| D-94 | 20 DAX measures mirroring metrics-definition.md, with descriptions and display folders | `powerbi/.../tables/fct_*.tmdl` |
| D-95 | Explicit types in Power Query (`Int64`, `Currency`) | ADR-0021 |
| D-96 | 6 pages incl. Reconciliation; dark high-contrast theme | ADR-0021 |

## 3. Pending decisions

| # | Topic | Stage | Notes |
|---|---|---|---|
| ~~P-01~~ | ~~Airbyte destination sync mode and dbt source tables~~ | — | Resolved: Append + Deduped, final tables (D-50) |
| ~~P-02~~ | ~~Airbyte configuration as code~~ | — | Resolved: Terraform provider (D-50) |
| ~~P-03~~ | ~~Incremental watermark~~ | — | Resolved: `_AIRBYTE_EXTRACTED_AT` (D-50) |
| ~~P-04~~ | ~~`on_schema_change` for incremental models~~ | — | Resolved: `append_new_columns` (D-60) |
| ~~P-05~~ | ~~Intermediate model materializations~~ | — | Resolved: views, identity resolution as table (D-60) |
| ~~P-06~~ | ~~Grants mechanism; column vs tag-based masking~~ | — | Resolved: future grants in SQL, tag-based masking (D-61, D-62) |
| ~~P-07~~ | ~~Production manifest storage~~ | — | Resolved: GitHub Actions artifact from `dbt parse` on `main` (ADR-0020) |
| ~~P-08~~ | ~~SQLFluff templater; pre-commit~~ | — | Resolved: `jinja` templater, AL07 forced; no pre-commit (ADR-0020) |
| ~~P-09~~ | ~~Branch protection and Actions minutes~~ | — | Resolved: `main` protected with 4 required checks; free for public repositories (ADR-0020) |
| ~~P-10~~ | ~~Repository license~~ | — | Resolved: MIT (D-32) |
| ~~P-11~~ | ~~Ingestion tool~~ | — | Resolved: Airbyte kept, dlt documented in ADR-0016 (D-50) |

## 4. Repository structure

**Current (Stage 7):**

```text
.
├── README.md
├── PROJECT_CONTEXT.md
├── LICENSE
├── .gitignore · .gitattributes · .python-version · .env.example
├── Makefile                 make help
├── pyproject.toml · uv.lock
├── infrastructure/postgres/ compose.yaml + init/ (databases, roles, tables, grants)
├── infrastructure/snowflake/ README + setup/ (01–07) + checks/ (setup_check, row_counts, governance_tests.py)
├── infrastructure/airbyte/  Terraform: versions · variables · main · outputs + .terraform.lock.hcl + tf.sh
├── .github/workflows/       ci · manifest · pr-cleanup · docs · release
├── powerbi/                 SalesAnalytics.pbip · .SemanticModel (TMDL) · .Report (PBIR, dark theme) · README
├── airflow/                 Dockerfile · compose.yaml · requirements-*.txt · dags/ · tests/check_dags.py
├── dbt/                     dbt_project · profiles · packages · macros · seeds · snapshots
│                            models/{staging/<system>, intermediate, marts} (SQL + YAML pairs) · tests (DQ)
│                            .sqlfluff · sqlfluff_libs/ (lint stand-ins for dbt_utils)
├── data_generator/          cli · config · catalog · records · timeutils · reference · orders
│                            quality · simulate · seed · db
├── tests/                   conftest + test_money · test_determinism · test_invariants
└── docs/
    ├── README.md
    ├── getting-started.md
    ├── business/        business-context.md · analytical-requirements.md · metrics-definition.md
    ├── architecture/    architecture-overview.md · data-flow.md · source-systems.md · data-model.md
    ├── governance/      data-governance.md + evidence/
    ├── dataops/         dataops-strategy.md
    ├── modernization/   legacy-migration.md
    ├── decisions/       README.md + ADR 0001–0021
    └── diagrams/        architecture-overview.drawio.svg
```

**Target:** see [README.md](README.md#project-structure).

## 5. Tool versions

Versions are chosen and pinned in each stage after checking the official documentation.

| Tool | Version | Status / constraint |
|---|---|---|
| Python | 3.12 | Pinned via `.python-version`; `requires-python >=3.12,<3.13` |
| uv | 0.13.9 (machine 1) | `required-version >=0.13` |
| PostgreSQL image | `postgres:18.7` | Debian trixie based |
| Faker · psycopg[binary] | 40.63.0 · 3.3.9 | Group `generator`, locked in `uv.lock` |
| pytest · ruff · sqlfluff | 9.2.0 · 0.17.6 · 4.5.0 | Group `dev`, locked in `uv.lock` |
| GitHub Actions | checkout v7 · setup-uv v10.4.0 · build-push v7 · login v4 · metadata v6 · upload-artifact v7 · pages v5 | `ubuntu-latest` runners (Ubuntu 26.04) |
| Airbyte `abctl` · platform (chart) | v0.30.4 · 2.6.0 | Local kind cluster; ingress-nginx 4.15.1 |
| Airbyte connectors | source-postgres 3.8.13 · destination-snowflake 5.2.3 | Pinned in the Terraform data sources; destination ≥ 5.x requires key pair or PAT |
| Terraform · provider `airbytehq/airbyte` | 1.17.2 (Docker image `hashicorp/terraform`) · 1.3.3 | Provider locked in `.terraform.lock.hcl` |
| Snowflake | Enterprise trial, AWS US East (N. Virginia) | Account created 2026-11-27 |
| dbt Core · dbt-snowflake · dbt_utils | 1.12.7 · 1.12.5 · 1.4.1 | Group `dbt` in `uv.lock`; package in `dbt/package-lock.yml`. dbt v2 not used (ADR-0017) |
| Apache Airflow (image) | 3.4.0, Python 3.12 · providers airbyte 6.2.0, postgres 7.1.1, snowflake 6.20.0, standard 1.21.0 | Image `sales-analytics-airflow`, ~3.9 GB; metadata DB `postgres:18.7` |
| Power BI Desktop | November 2026 release (PBIP, TMDL, PBIR default) | Snowflake connector 2.0 (ADBC), key pair; compatibility level 1606 |

**Documentation tooling used in Stage 1** (not part of the runtime):

| Tool | Version | Use |
|---|---|---|
| `minlag/mermaid-cli` (Docker) | 12.0.1 | Validate Mermaid diagrams |
| `rlespinasse/drawio-desktop-headless` (Docker) | v1.78.0 | Export `.drawio.svg` (run with `--shm-size=1g`) |
| Simple Icons | 16.38.1 | Technology logos |

**Development machine (machine 1):** Windows + WSL2 Ubuntu 24.04, 16 GB RAM (WSL limited to 12 GB by `.wslconfig`, ~11.7 GiB visible; 7.6 GiB by default), 12 CPUs, Docker Engine 29.4.2 (native in WSL), Docker Compose v5.1.3, Git 2.43.0, GNU Make 4.3, Python 3.12.3 (system). **Machine 2:** Windows + WSL2, 24 GB RAM.

## 6. Implementation status

| Stage | Status | Version |
|---|---|---|
| 1. Business, modeling, architecture | ✅ Done | `v0.1.0` |
| 2. Data generation | ✅ Done | `v0.2.0` |
| 3. Snowflake + Airbyte | ✅ Done | `v0.3.0` |
| 4. dbt | ✅ Done | `v0.4.0` |
| 5. Governance | ✅ Done | `v0.5.0` |
| 6. Airflow | ✅ Done | `v0.6.0` |
| 7. CI/CD | ✅ Done | `v0.7.0`, `v0.7.1` |
| 8. Power BI + final validation | ✅ Done (clean-clone test pending) | `v0.8.0` |

## 7. Commits

Commits are executed by the project owner. This table records them after confirmation.

| Date | Commit | Stage | Description |
|---|---|---|---|
| 2026-11-22 | `93cb341` | 1 | `docs: define project scope, data model and architecture` (tag `v0.1.0`) |
| 2026-11-23 | `e966cd2` | 1 | `docs: add MIT license (#1)` |
| 2026-11-23 | `e0ce9c8` | 2 | `build: local infrastructure for source systems (#2)` (PR A, squash) |
| 2026-11-24 | `6d47bee` | 2 | `feat: synthetic data generator for source systems (#3)` (PR B, squash: reference data, orders, quality issues, tests) |
| 2026-11-25 | `8d2c900` | 2 | `feat: source activity simulation and stage 2 docs (#4)` (tag `v0.2.0`) |
| 2026-11-27 | `91103f3` | 2 | `docs: add installation steps, tested versions and quick start (#5)` |
| 2026-11-27 | `8c98085` | 3 | `feat: snowflake setup and airbyte ingestion (stage 3) (#6)` (tag `v0.3.0`) |
| 2026-11-28 | `116ade4` | 4 | `feat: dbt foundation (stage 4) (#7)`: grants, developer access, project skeleton |
| 2026-11-28 | `91b70ef` | 4 | `feat: dbt silver layer (stage 4) (#8)`: staging, snapshot, intermediate, unit tests |
| 2026-11-28 | `dce9dda` | 4 | `feat: dbt gold layer and data quality tests (stage 4) (#9)` (tag `v0.4.0`) |
| 2026-11-28 | `3365825` | 5 | `feat: governance and security (stage 5) (#10)` (tag `v0.5.0`) |
| 2026-11-28 | `cb55eb0` | 6 | `feat: airflow orchestration (stage 6) (#11)` (tag `v0.6.0`) |
| 2026-11-29 | `603969b` | 7 | `ci: ci/cd with github actions (stage 7) (#12)` |
| 2026-11-29 | PR #13 | 7 | Test PR (alias + Slim CI), closed without merge |
| 2026-11-29 | `d1b64a6` | 7 | `ci: dbt docs on github pages and stage 7 docs (#14)` (tag `v0.7.1`). Tag `v0.7.0` points to `603969b`: it was pushed before #14 was merged and was kept (published tags are not moved) |
| 2026-11-29 | PR #15 | 8 | Stage 7 closing records, `ANALYST_DEMO`, Power BI project (TMDL model, PBIR report), stage 8 docs (tag `v0.8.0`) |

## 8. Tests and validations executed

| Date | Check | Result |
|---|---|---|
| 2026-11-22 | All 11 Mermaid diagrams rendered with mermaid-cli 12.0.1 | ✅ 11/11 OK |
| 2026-11-22 | Relative links in `docs/` resolve to existing files | ✅ (after Stage 1 files completed) |
| 2026-11-22 | Architecture diagram exported and visually reviewed | ✅ |
| 2026-11-24 | Full seed on a throwaway instance: time and memory | ✅ ~70–86 s, peak ~220 MB |
| 2026-11-24 | Reproducibility: re-seed with the same seed, md5 of every table | ✅ identical |
| 2026-11-24 | Order integrity: payment = items net + tax + shipping; returns only on delivered orders; returned ≤ sold; nothing after the anchor | ✅ 0 violations |
| 2026-11-24 | Business patterns: growth (Dec 2024 23.9k → Dec 2025 26.8k orders), Black Friday spike, top 10% customers = 46% of orders, 5% guests, AOV ~$312 | ✅ |
| 2026-11-24 | Quality issue rates vs plan (Q1 15.0%, Q2 30.0%, Q4 40.1%, Q5 2.99%, Q6 0.1%, Q7 0.5%, Q10 8/3/5%, Q11 459 rows, Q12 0.98%) | ✅ within plan |
| 2026-11-24 | `make test`: 26 tests | ✅ all pass (~5 s) |
| 2026-11-25 | `make simulate` × 9 after a seed: integrity checks above + no paid order without captured payment + one open cost row per product + valid cross-system references | ✅ 0 violations; 2–4 s per run |
| 2026-11-27 | Snowflake setup: scripts 01–05 + `setup_check.sql` | ✅ grants match the access matrix; `AIRBYTE_SVC` is `SERVICE` with key pair, no password |
| 2026-11-27 | Airbyte install (`abctl`, chart 2.6.0) and memory | ✅ ~20 min; ~4.7 GB RAM; `sources-postgres:5432` reachable from the cluster |
| 2026-11-27 | Test connection `erp` in the web UI: *Append* vs *Append + Deduped* | ✅ Append duplicates on cursor ties (2,011 rows / 2,000 keys); Deduped keeps rows = keys after simulate and after an empty sync |
| 2026-11-27 | `make airbyte-apply` then `make airbyte-plan` | ✅ 7 resources created; "No changes" |
| 2026-11-27 | Full load, 3 connections: counts `RAW` vs PostgreSQL (11 tables); money columns not `FLOAT`; SKUs with spaces kept | ✅ identical counts; 0 `FLOAT`; 14,916 SKUs with spaces (Q5 preserved) |
| 2026-11-27 | `make simulate` + incremental sync of the 3 connections (`row_counts.sql` vs `make stats`) | ✅ identical counts, `TOTAL_ROWS = DISTINCT_KEYS` on all 11 tables |
| 2026-11-27 | Stage 3 cost (Snowsight, Cost Management) | ✅ `INGEST_WH` 0.59 credits for the whole stage (setup, test connection, full loads, incremental syncs) |
| 2026-11-28 | `make dbt-debug` with the developer key pair | ✅ after using the login name (K-15) |
| 2026-11-28 | Staging: effect of each cleaning rule | ✅ Q5 30,028 SKUs normalized; 962 orphan items (Q6); Q12 3,620 states fixed, 380 invalid; Q7 2,214 duplicate payments removed |
| 2026-11-28 | Coupon allocation in SQL vs Python generator: refunds recomputed from the dbt allocation | ✅ 38,039 / 38,039 identical to the cent; DQ-01 0 mismatches in 400,400 orders |
| 2026-11-28 | Survivorship and identity resolution | ✅ 943 CRM duplicates collapsed (Q3); 70% matched by reference, 15% by email, 14.9% unmatched (< 35%) |
| 2026-11-28 | Full `make dbt-build` | ✅ 148 pass + 2 expected warnings (962 orphan SKUs), ~40 s |
| 2026-11-28 | Independent reconciliation: Gold vs SQL on PostgreSQL | ✅ identical: 934,182 recognized items, gross $120,973,871.18, item discounts $2,254,049.70, coupons $2,369,208.07, refunds $4,240,229.92 |
| 2026-11-28 | Incremental idempotency (no new data) and incremental vs full refresh after `make simulate` + Airbyte sync, lookback 0 | ✅ identical `hash_agg(*)` of both facts |
| 2026-11-28 | Singular tests DQ-01…DQ-08 + integrity; DQ-05 on raw payments | ✅ all pass; without Q7 deduplication 1,883 orders (0.5%) would fail |
| 2026-11-28 | Cost after Stage 4 (Snowsight) | ✅ total ~$2.20: `INGEST_WH` 0.70, `TRANSFORM_WH` 0.53, `COMPUTE_WH` 0.16 credits (K-16) |
| 2026-11-28 | First production build (`make dbt-build-prod`, `DBT_PROD_SVC`) | ✅ all models and tests; 2 expected warnings |
| 2026-11-28 | Governance tests T-G1…T-G7 (`make governance-test`) | ✅ 7/7 pass ([evidence](docs/governance/evidence/stage-5-governance-tests.md)); masking kept after a production rebuild of the marts |
| 2026-11-28 | Dev build with contracts and PII tags | ✅ 159 pass + 2 expected warnings |
| 2026-11-28 | Airflow → Airbyte API through the `kind` network | ✅ HTTP 200 |
| 2026-11-28 | `make airflow-test` (DAG integrity) | ✅ 2 DAGs, 0 errors |
| 2026-11-28 | Memory with Airflow + Airbyte + PostgreSQL | ✅ Airflow ~1.1 GB, Airbyte ~4.5 GB, PostgreSQL ~50 MB (WSL 12 GB) |
| 2026-11-28 | `simulate_source_activity` run | ✅ success, ~15 s |
| 2026-11-28 | `sales_pipeline` with new data (scheduled run created on unpause, `catchup=False`) | ✅ check 22 s → syncs 2–3 min in parallel → freshness 15 s → `dbt build` prod 49 s |
| 2026-11-28 | `sales_pipeline` without new data | ✅ run success, all downstream tasks `skipped` |
| 2026-11-28 | `sales_pipeline` with source PostgreSQL stopped | ✅ check failed after retries, downstream `upstream_failed`, dbt not run |
| 2026-11-28 | `make governance-test` after the Airflow production build | ✅ 7/7 |
| 2026-11-29 | First CI run (PR #12): after pinning `setup-uv` and tolerating a missing manifest | ✅ 4/4; dbt full build in CI 159 pass + 2 warnings (46 s); image build ~1–3 min |
| 2026-11-29 | Post-merge: `manifest.yml` and `pr-cleanup.yml` | ✅ artifact `prod-manifest` (134 KB); `CI_PR_12_*` schemas dropped |
| 2026-11-29 | Test PR #13 (alias in a staging model) | ✅ `sql-lint` failed (AL07) and merge BLOCKED; Slim CI built 3 models (18 nodes instead of 161) in 26 s |
| 2026-11-29 | Docs generation without credentials (`--empty-catalog --no-compile` after `parse`) | ✅ index, manifest, catalog |
| 2026-11-29 | Releases `v0.7.0` and `v0.7.1` | ✅ images in GHCR (public: tags listed without login); docs site online on GitHub Pages |
| 2026-11-29 | `make deploy VERSION=v0.7.1` | ✅ Airflow containers run `ghcr.io/ednaldom/sales-analytics-airflow:v0.7.1` |
| 2026-11-29 | Power BI: model loaded with `ANALYST_DEMO` (key pair pasted from the clipboard) | ✅ `fct_sales` 1,009,235 rows = Snowflake |
| 2026-11-29 | CC-10: Net Revenue in Power BI vs SQL on `ANALYTICS.MARTS` | ✅ $112,484,970.87 in both |
| 2026-11-29 | T-G8: email and phone in Power BI as `ANALYST` | ✅ masked |
| 2026-11-29 | `simulate_source_activity` + `sales_pipeline` on the released image, right after an Airbyte restart | ⚠️ trigger timeouts while Airbyte warmed up: 2 syncs passed on retry, `crm` failed 3 times → dbt not run (correct). Re-run: ✅ all tasks, `dbt_build` 51 s |

## 9. Known issues and observations

| # | Observation | Impact | Action |
|---|---|---|---|
| K-01 | Machine 1 has Docker images from previous projects (Airbyte 2.1.0, several Airflow images, `postgres:14`) | Possible port conflicts (8000, 8080, 5432) or an existing `abctl` installation | Check at Stages 2–3 before starting services |
| K-02 | WSL on machine 1 raised from 10 to 12 GB at Stage 3 | Airbyte uses ~4.7 GB; with Airflow (Stage 6) it may be tight | Stop Airbyte when not in use; measure again at Stage 6 |
| K-03 | Global Git identity on machine 1 is not the personal one | Wrong author on commits if the local config is missing | Repository-local `user.email` configured; repeat after every clone |
| K-04 | draw.io SVG export is ~1 MB (PNG fallbacks for HTML labels) | Larger file in Git | Accepted |
| K-05 | dbt and Power BI logos are not in Simple Icons | Diagram uses brand-colored labels | Accepted |
| K-06 | `make seed` after Airbyte syncs rewrites history with older `updated_at` values and reuses ids | Incremental syncs miss the change; `RAW` would mix two histories | After a re-seed: full refresh of the Airbyte connections and `RAW` (documented in getting-started) |
| K-07 | Default anchor date (2026-11-22) is in the past | No activity between the anchor and the first `make simulate` | Accepted: a realistic gap; or seed with `ANCHOR=<yesterday>` |
| K-08 | Simplifications in the synthetic data: state sales tax rates are approximate base rates; city names come from Faker and do not match the state | None for the analysis (region uses the state only) | Accepted, documented |
| K-09 | `make simulate` is not reproducible (clock and current data) | Results differ between runs and machines | By design; `--seed` fixes only the random choices |
| K-10 | Airbyte re-reads rows equal to the last cursor value; one simulate transaction gives many rows the same `updated_at` | A few rows (and all 40 categories) are re-sent on every sync | Harmless with Append + Deduped; dbt merges them again (ADR-0016) |
| K-11 | Terraform provider `airbytehq/airbyte` 1.3.3 on a self-managed Airbyte: the default token path returns the web UI (HTML); `cron_time_zone` is unknown after apply when not set | `failed to decode token response`; connections marked tainted | Workarounds in `infrastructure/airbyte/versions.tf` (`token_url`) and `main.tf` (`cron_time_zone = "UTC"`). Re-check when upgrading the provider |
| K-12 | Airbyte login email is `[not set]` after `abctl local install` | Confusing first login | `abctl local credentials --email <email>` |
| K-13 | Airbyte makes the machine slow (CPU at start-up, ~4.7 GB RAM) | Slower Windows while it runs | `make airbyte-down`; `wsl --shutdown` returns memory to Windows (getting-started, troubleshooting) |
| K-14 | The shell of machine 1 exports `DBT_DEFER`, `DBT_DEFER_STATE` and a git credential for another project (`~/.bashrc`, `~/.zshrc`) | dbt here tried to defer to another project's state | `make dbt*` unsets them (D-59); owner may move them to that project (direnv) |
| K-15 | Trial user: NAME (lowercase at sign-up) differs from LOGIN_NAME (email); key-pair sign-in matches the login name | `JWT token is invalid`; unquoted lowercase names are read as uppercase | `DBT_SNOWFLAKE_USER` = login name; user renamed to uppercase; scripts quote `"<your_user>"` |
| K-16 | `COMPUTE_WH` is created with every Snowflake account and used by worksheets | Small extra cost outside the project warehouses | `01_resource_monitor.sql` sets its auto-suspend to 60 s; covered by the resource monitor |
| K-17 | Snowflake connector prints `FutureWarning` / `Unknown parameter` warnings in dbt output | Noise only | Accepted |
| K-18 | `dbt show --inline` wraps the query in a `limit`: an inner `limit` is a syntax error | Ad-hoc queries fail | Use `--limit n` instead |
| K-19 | Secondary roles: with `DEFAULT_SECONDARY_ROLES = ('ALL')`, a user holding `TRANSFORMER` sees clear PII even under `USE ROLE ANALYST` | Wrong conclusion in manual masking checks | Test with `USE SECONDARY ROLES NONE` (done in `governance_tests.py`) |
| K-20 | When dbt recreates `dim_customer`, its PII columns are untagged until the post-hook runs (seconds) | Brief window with clear values for analysts | Accepted (ADR-0018); options: blue/green schema swap |
| K-21 | Snowflake `RLIKE` matches the whole value (implicit anchors) | A partial pattern never matches | Write full patterns (`^\*{5}@.+$`) |
| K-22 | `to_money('a * b')` cast only `b` (operator precedence) | `gross_amount` typed `NUMBER(38,11)` (values were correct) | Macro wraps the expression in parentheses; found by the Gold contracts |
| K-23 | Airbyte's ingress is published on `0.0.0.0:8000` by abctl | The Airbyte UI could be reachable from the local network, depending on WSL networking | Accepted locally (login required); restrict with a firewall if needed |
| K-24 | Airflow 3.4 API differences from 2.x: `DagBag(include_examples=...)` removed, `airflow.sdk.DAG`, providers `standard` for Bash/Python operators | Old examples fail | Follow the 3.4 docs; examples disabled by `AIRFLOW__CORE__LOAD_EXAMPLES` |
| K-25 | The schedule fires only while the machine is on | Missed days are not backfilled | By design (`catchup=False`): the latest interval runs once after start-up; manual trigger available |
| K-26 | After `wsl --shutdown`, Docker restarted the Airbyte (kind) container by itself and the cluster came back broken | ~5 GB RAM used, UI not answering | `make airbyte-up/down` set the restart policy to `no` (D-87) |
| K-27 | `astral-sh/setup-uv` publishes only full version tags (no `v10`) | `unable to find version v10` | Pin full versions |
| K-28 | First CI pull request: `gh run list --workflow manifest.yml` errors when the workflow is not on `main` yet | dbt CI job failed | Tolerate the error; full build without manifest |
| K-29 | SQLFluff AL07 is disabled for every dialect unless `force_enable = True` | Aliases were not reported | Forced in `dbt/.sqlfluff` |
| K-30 | `dbt docs generate` compiles models and opens a connection, even with `--empty-catalog` | Fails without credentials | `dbt parse` + `docs generate --empty-catalog --no-compile` (no compiled SQL in the site) |
| K-31 | After an abrupt stop and an automatic restart, the Airbyte (kind) node had no cgroup controllers (`cpu.weight: no such file or directory`); `docker restart` did not fix it; `make airbyte-upgrade` failed reading `PG_VERSION` (owned by the container's postgres user, mode 700) | Airbyte down | Fixed by `make stop-all`, `wsl --shutdown` and a clean `make airbyte-up`. Last resort: `abctl local uninstall --persisted` + reinstall + `make airbyte-apply` (configuration is in Terraform) |
| K-32 | Right after Airbyte starts, its API can time out for a few minutes | Sync triggers fail; retries usually pass | Wait ~5 min after `make airbyte-up` before triggering `sales_pipeline`; re-run if a sync failed |
| K-34 | TMDL: a `///` line before an object is its description; relationships have none | Desktop refused to load the project | Comments removed from `relationships.tmdl` |
| K-35 | Power BI's Snowflake connector returns NUMBER columns as floating point | Ids summed, money as `double` | Explicit `Table.TransformColumnTypes` (`Int64`, `Currency`) in each partition |
| K-36 | PBIR: the `active` flag on a table column projection broke the table; two measures with different scales in one chart hide the smaller one | Reconciliation page empty; AOV invisible | Flag removed; one measure scale per chart |
| K-37 | Windows Explorer hangs on `\\wsl.localhost` paths on machine 1 | Key file not selectable | Key pasted from the clipboard (`clip.exe`); Desktop itself opens the project from `\\wsl.localhost` |
| K-33 | Docker Compose's progress display floods narrow terminals (VS Code panel); `swap limit` warning on WSL | Unreadable output, harmless warning | `--progress plain` for the Airflow commands; the warning only means memory limits apply without swap limits |

## 10. Next activities

**Final validation (`v1.0.0`).** Clean-clone acceptance test CC-01…CC-11 on machine 2 (getting-started section 8): full installation, own key pairs (`RSA_PUBLIC_KEY_2`), seed, Airbyte with a full refresh of the connections (machine 2 becomes the data owner; never run Airbyte or Airflow on both machines), `make dbt-build-prod`, `make governance-test`, `make deploy VERSION=v0.8.0`, Power BI refresh. Record the results here and tag `v1.0.0`.

**Snowflake trial:** created 2026-11-27, 30 days or until the credits run out. Before it ends: convert to on-demand with the resource monitor cap, or rebuild a new account from `infrastructure/snowflake/` (D-16).

**Backlog (post-v1.0.0):** Snowflake configuration in Terraform (ADR-0007); continuous deployment of the Airflow image; manifest from the real production run; blue/green build of Gold to close the masking window (K-20); scheduled Power BI refresh (Power BI Service).

## 11. How to resume in a new session

1. Read this file first, then [README.md](README.md) and the [ADR index](docs/decisions/README.md).
2. Check sections 3 (pending decisions), 9 (known issues) and 10 (next activities).
3. Working agreement:
   - every stage starts with a plan (objective, decisions, official documentation, alternatives, risks, deliverables, commit sequence) and **waits for approval**;
   - commits are executed by the project owner;
   - conversation in Portuguese, repository content in English.
