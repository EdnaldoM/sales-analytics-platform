# DataOps Strategy

> **Status:** Approved design (Stage 1). CI/CD implemented in Stage 7 · **Last updated:** 2026-11-22
>
> Related: [architecture-overview.md](../architecture/architecture-overview.md) · [data-governance.md](../governance/data-governance.md) · [getting-started.md](../getting-started.md) · [ADR-0010](../decisions/0010-container-image-deployment-model.md) · [ADR-0011](../decisions/0011-github-flow-and-semantic-versioning.md)

## 1. Scope of responsibilities

| Concern | Tool | Not responsible for |
|---|---|---|
| Version control | Git + GitHub | — |
| Validation of changes (CI) | GitHub Actions | Running the daily pipeline |
| Publication of versions (CD) | GitHub Actions | Scheduling |
| Pipeline execution and scheduling | Apache Airflow | Testing code changes |

GitHub Actions answers *"is this code correct, and is this version published?"*. Airflow answers *"did today's data run correctly?"*.

## 2. Branching strategy: GitHub Flow

```mermaid
gitGraph
    commit id: "v0.1.0 docs"
    branch feat/data-generator
    checkout feat/data-generator
    commit id: "feat: customers"
    commit id: "feat: orders"
    checkout main
    merge feat/data-generator id: "squash: PR #1"
    branch feat/dbt-staging
    checkout feat/dbt-staging
    commit id: "feat: stg models"
    checkout main
    merge feat/dbt-staging id: "squash: PR #2" tag: "v0.4.0"
```

| Rule | Detail |
|---|---|
| `main` is always deployable | Protected: no direct pushes after the first commit; PR with green CI required |
| Short-lived branches | One branch per logical change, merged within days |
| Branch naming | `<type>/<short-description>`: `feat/dbt-staging`, `fix/fct-sales-lookback`, `docs/governance`, `ci/dbt-slim-ci`, `chore/pin-versions` |
| Merge method | **Squash merge**: one commit per PR on `main`, titled with the PR title |
| Exception | The first commit (Stage 1 documentation) goes directly to `main` |

**Why not GitFlow?** GitFlow (`develop`, `release/*`, `hotfix/*`) supports parallel release lines and large teams. For one developer with continuous delivery it only adds merges and long-lived branches.

## 3. Commit convention: Conventional Commits

Format: `<type>(<scope>): <description>`

| Type | Use | Example |
|---|---|---|
| `feat` | New functionality | `feat(dbt): add fct_sales incremental model` |
| `fix` | Bug fix | `fix(dbt): include order updates in fct_sales change detection` |
| `docs` | Documentation only | `docs: define net revenue rules` |
| `test` | Tests only | `test(dbt): add coupon allocation unit test` |
| `refactor` | Code change without behavior change | `refactor(airflow): extract snowflake check to helper` |
| `ci` | CI/CD workflows | `ci: add dbt slim ci workflow` |
| `chore` | Maintenance, dependencies | `chore: pin dbt-snowflake 1.10.x` |
| `build` | Docker images, build system | `build(airflow): add dbt virtualenv to image` |

Scopes: `data-generator`, `postgres`, `airbyte`, `snowflake`, `dbt`, `airflow`, `powerbi`, `ci`.

Commits are written in English, in the imperative mood, without a trailing period.

## 4. Versioning

**Semantic Versioning** (`MAJOR.MINOR.PATCH`) with Git tags and GitHub Releases.

| Version | Milestone |
|---|---|
| `v0.1.0` | Stage 1: documentation and planning |
| `v0.2.0` | Stage 2: data generation (PostgreSQL) |
| `v0.3.0` | Stage 3: Snowflake + Airbyte ingestion |
| `v0.4.0` | Stage 4: dbt transformations |
| `v0.5.0` | Stage 5: governance and security |
| `v0.6.0` | Stage 6: Airflow orchestration |
| `v0.7.0` | Stage 7: CI/CD |
| `v1.0.0` | Stage 8: dashboard, final validation, clean-clone test passed |

After `v1.0.0`: `PATCH` for fixes, `MINOR` for backward-compatible features, `MAJOR` for breaking changes to Gold models (columns removed or renamed, which affects Power BI).

The Airflow image is tagged with the same version (`ghcr.io/<owner>/sales-airflow:v0.6.0`), so the running code can always be traced to a release.

## 5. Environments

| | Development | CI | Production |
|---|---|---|---|
| Purpose | Build and test changes | Validate pull requests automatically | Serve the business |
| Runs on | Developer terminal (WSL) | GitHub-hosted runner | Airflow (local Docker Compose, released image) + GitHub Actions deploy |
| dbt target | `dev` | `ci` | `prod` |
| Snowflake database | `ANALYTICS_DEV` | `ANALYTICS_DEV` | `ANALYTICS` |
| Schemas | `DBT_<developer>_*` | `CI_PR_<number>_*` (dropped when the PR closes) | `STAGING`, `INTERMEDIATE`, `SNAPSHOTS`, `MARTS` |
| User / role | Developer / `TRANSFORMER` | `DBT_CI_SVC` / `TRANSFORMER` | `DBT_PROD_SVC` / `TRANSFORMER_PROD` |
| Credentials | `.env` + local private key | GitHub Secrets | `.env` on the host + GitHub Secrets |
| Reads source data from | `RAW` | `RAW` | `RAW` |

**`profiles.yml` is versioned** and contains **no secrets**: every credential comes from `env_var()`. The same file works on any machine and in CI.

## 6. Continuous Integration

### 6.1. Workflows

Implemented in Stage 7 ([ADR-0020](../decisions/0020-ci-cd-with-github-actions.md)). The four `ci.yml` jobs are required checks on `main`.

| Workflow · job | Trigger | Steps |
|---|---|---|
| `ci.yml` · `python` | Pull request | `uv sync` → ruff (lint + format check) → pytest |
| `ci.yml` · `sql-lint` | Pull request | SQLFluff on `dbt/models` and `dbt/tests` (jinja templater, no credentials) |
| `ci.yml` · `airflow-image` | Pull request | Build the Airflow image (not pushed) → DAG integrity check inside it |
| `ci.yml` · `dbt` | Pull request | Private key from a secret → download the production manifest → `dbt build --select state:modified+ --defer --state prod-manifest --target ci` in `CI_PR_<n>_*` (full build if no manifest yet) |
| `pr-cleanup.yml` | Pull request closed | `dbt run-operation drop_ci_schemas`: drops `CI_PR_<n>_*` |

### 6.2. Slim CI explained

| Concept | Meaning |
|---|---|
| `manifest.json` | File produced by dbt that describes every model and its compiled code: the "state" of a project version |
| `state:modified+` | Select only models whose code changed compared with the production manifest, **plus everything downstream** (`+`) |
| `--defer` | For unchanged upstream models, read the **production** tables instead of rebuilding them in the CI schema |
| Result | A PR that changes one model builds and tests a handful of models instead of the whole project: faster CI and fewer warehouse credits |

The production manifest is produced by `manifest.yml` on every push to `main` (`dbt parse --target prod`) and stored as a GitHub Actions artifact for 90 days (P-07, ADR-0020).

### 6.3. Code quality

| Tool | Scope | Purpose |
|---|---|---|
| SQLFluff | dbt SQL | Owner's conventions (no table aliases, no alignment) + core rules; `jinja` templater (P-08). `make lint-sql` |
| Ruff | Python (generator, DAGs) | Lint and formatting |
| pytest | Python | Unit tests for generator logic and DAG helpers |
| dbt `parse` / `compile` | dbt | Project compiles; references valid |
| pre-commit | — | Not adopted (P-08): the CI gate blocks non-compliant code |

## 7. Continuous Delivery

| Workflow / command | Trigger | Steps |
|---|---|---|
| `manifest.yml` | Push to `main` | `dbt parse --target prod` → store `manifest.json` (artifact `prod-manifest`) |
| `docs.yml` | Push to `main` | `dbt docs generate` → publish on GitHub Pages |
| `release.yml` | Git tag `v*` | Build the Airflow image (Airflow + DAGs + dbt project + dbt virtualenv) from the tagged commit → push `ghcr.io/<owner>/sales-analytics-airflow:vX.Y.Z` and `:latest` |
| `make deploy VERSION=vX.Y.Z` | Manual, on the host | Pull the released image → restart Airflow with it |

**No `cd-dbt.yml`** (ADR-0020): production dbt runs only inside Airflow, from the deployed image. A merge changes production when its release is deployed, never before.

### 7.1. Release flow end to end

```mermaid
sequenceDiagram
    actor Dev as Developer
    participant GH as GitHub
    participant GA as GitHub Actions
    participant SF as Snowflake
    participant REG as GHCR (registry)
    participant HOST as Local host (prod)

    Dev->>GH: push branch + open PR
    GH->>GA: ci.yml (python, sql-lint, airflow-image, dbt)
    GA->>SF: build modified models in CI_PR schemas (defer to prod)
    GA-->>GH: checks green (required to merge)
    Dev->>GH: squash merge to main
    GH->>GA: manifest.yml, docs.yml, pr-cleanup.yml
    GA->>SF: drop CI_PR schemas
    Dev->>GH: create tag v0.7.0
    GH->>GA: release.yml
    GA->>REG: push image sales-analytics-airflow:v0.7.0
    Dev->>HOST: make deploy VERSION=v0.7.0
    HOST->>REG: pull image v0.7.0
    HOST->>HOST: restart Airflow with the new image
    HOST->>SF: daily sales_pipeline: dbt build --target prod
```

**Why is the last step manual?** The production "server" is a local machine that GitHub's runners cannot reach. In a cloud deployment the same image would be rolled out automatically (Kubernetes, managed Airflow). See [ADR-0010](../decisions/0010-container-image-deployment-model.md).

### 7.2. Post-deploy checks

1. `release` run green; the image tag exists in GHCR.
2. Airflow UI shows the new image version (exposed as an environment variable).
3. Trigger `sales_pipeline` manually once, or wait for the next scheduled run, and confirm success.
4. Spot-check Net Revenue for the last complete month against the previous value.

### 7.3. Full refresh procedure

Needed when a logic change affects historical rows of an incremental model, or periodically for `fct_sales` / `fct_returns` ([data-model.md](../architecture/data-model.md#52-customer-history-scd-type-2)).

1. Create a rollback point: `CREATE TABLE ... CLONE` of the affected tables (zero-copy, instant, no extra storage until data changes).
2. Run `dbt build --full-refresh --select <model>+ --target prod`.
3. Run reconciliation tests and compare key metrics with the clone.
4. Drop the clone after validation.

## 8. Rollback

| What failed | Rollback |
|---|---|
| dbt code (bad logic deployed) | `make deploy VERSION=<previous tag>` (immediate), then `git revert` the merge commit → PR → CI → merge → new tag and deploy |
| Data in production tables | Snowflake **Time Travel** (`AT(OFFSET => ...)` / `UNDROP`) or the clone created before a full refresh |
| Airflow image | `make deploy VERSION=<previous tag>`: the previous image is still in the registry |
| Snowflake configuration (roles, grants) | Re-apply the previous version of the SQL scripts from Git |

## 9. Monitoring and observability

| What | Where |
|---|---|
| Pipeline runs, task status, retries, logs | Airflow UI |
| Sync jobs, rows loaded, errors | Airbyte UI / API |
| Model and test results | dbt `run_results.json`, Airflow task logs |
| Data freshness | `dbt source freshness` |
| Credit consumption | Snowflake resource monitor (alerts at 75% / 90% / 100%) and `WAREHOUSE_METERING_HISTORY` |
| Query performance | Snowflake `QUERY_HISTORY`, query profile |

## 10. Configuration as code

| Component | How it is versioned | Stage |
|---|---|---|
| PostgreSQL | `docker-compose.yml` + init SQL scripts | 2 |
| Snowflake (warehouses, databases, roles, users, grants, policies) | Ordered, idempotent SQL scripts (`CREATE ... IF NOT EXISTS`, `CREATE OR ALTER`) | 3, 5 |
| Airbyte (sources, destination, connections) | Airbyte Terraform provider, run from the Terraform Docker image ([ADR-0016](../decisions/0016-airbyte-ingestion-configuration.md)) | 3 |
| dbt | dbt project | 4 |
| Airflow | `Dockerfile` + `docker-compose.yml` + DAGs | 6 |
| CI/CD | `.github/workflows/*.yml` | 7 |
| Power BI | PBIP project format (text-based, diff-friendly) | 8 |

**Planned improvement (post-v1.0.0):** migrate the Snowflake SQL scripts to Terraform as a scalability and drift-detection improvement ([ADR-0007](../decisions/0007-snowflake-configuration-as-versioned-sql.md)).

## 11. Evidence

Each stage stores execution evidence (command outputs, screenshots, dbt artifacts summaries) under `docs/evidence/<stage>/`, referenced from [PROJECT_CONTEXT.md](../../PROJECT_CONTEXT.md).
