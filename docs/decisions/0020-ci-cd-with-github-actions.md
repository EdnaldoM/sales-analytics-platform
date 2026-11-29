# ADR-0020: CI/CD with GitHub Actions

- **Status:** Accepted
- **Date:** 2026-11-29
- **Related:** [ADR-0010](0010-container-image-deployment-model.md) · [ADR-0011](0011-github-flow-and-semantic-versioning.md) · [dataops-strategy.md](../dataops/dataops-strategy.md) · [.github/workflows/](../../.github/workflows/)

## Context

Stage 7 automates quality gates and delivery. Three questions were open: the SQLFluff templater and pre-commit (P-08), where the production `manifest.json` lives for Slim CI (P-07), and the branch protection rules of a public repository on GitHub Free (P-09). The original design also planned a `cd-dbt.yml` that would build production from GitHub Actions on every merge.

## Decision

| # | Decision |
|---|---|
| D-79 | **CI** (`ci.yml`, every pull request): `python` (ruff + pytest), `sql-lint` (SQLFluff), `airflow-image` (build without push + DAG integrity check), `dbt` (Slim CI). All four are required checks |
| P-08 | SQLFluff 4.5 with the **`jinja` templater** (dbt builtins, project macros, Python stand-ins for `dbt_utils`): no warehouse connection or credentials. Core rules + **AL07 forced** (no table aliases) + implicit indents; line length 120. **No pre-commit**: `make lint` / `make lint-sql` locally, CI as the gate |
| D-80 | **Slim CI**: `dbt build --select state:modified+ --defer --state prod-manifest --target ci` as `DBT_CI_SVC` (role `TRANSFORMER`), in `ANALYTICS_DEV.CI_PR_<n>_*`; full build when no production manifest exists yet |
| P-07 | Production manifest: `manifest.yml` runs `dbt parse --target prod` on every push to `main` and stores `manifest.json` as a **GitHub Actions artifact** (`prod-manifest`, 90 days). CI downloads the latest one with `gh run download` |
| D-81 | `pr-cleanup.yml`: when a pull request closes, `dbt run-operation drop_ci_schemas` drops its `CI_PR_<n>` schemas |
| D-82 | **CD (delivery)**: `release.yml` on tags `v*` builds the Airflow image from the tagged commit and pushes `ghcr.io/<owner>/sales-analytics-airflow:vX.Y.Z` and `:latest` with the workflow token |
| D-83 | **Deployment stays manual**: `make deploy VERSION=vX.Y.Z` pulls the released image and restarts Airflow; rollback = deploy the previous tag |
| D-84 | **No `cd-dbt.yml`**: production dbt runs only inside Airflow, from the deployed image. One writer for production, and production code always equals the deployed version |
| P-09 | `main` protected: the four CI checks required (strict: branch up to date), applied to admins too; no required reviews (single maintainer). Available on GitHub Free for public repositories; Actions minutes are free on public repositories with standard runners |
| D-85 | Documentation site on GitHub Pages (`docs.yml`, push to `main`): by default `--empty-catalog --no-compile` (no credentials); with repository variable `DOCS_CATALOG=true`, a full catalog read from production with the CI user (`DBT_PROD_USER` / `DBT_PROD_ROLE` overrides in `profiles.yml`) |
| D-86 | Actions pinned to release tags (`actions/checkout@v7`, `astral-sh/setup-uv@v10.4.0`, ...); secrets passed through environment variables, never interpolated into scripts |

## Alternatives considered

| Alternative | Why not chosen |
|---|---|
| `dbt` templater for SQLFluff | Needs a profile and a Snowflake connection in the lint job; slower |
| pre-commit hooks | One more tool; the CI gate already blocks non-compliant code |
| Manifest in S3 / Snowflake stage / release asset | More infrastructure or credentials; the artifact store is free and needs only the workflow token. S3 is the common choice in companies |
| Manifest from the real production run (Airflow) | More accurate, but needs Airflow to upload to an external store; `dbt parse` on `main` is equivalent while `main` is deployed after each merge |
| `cd-dbt.yml` (build production from GitHub Actions) | Two writers (Actions and Airflow) and production code ahead of the deployed image |
| Continuous deployment (automatic `make deploy`) | GitHub runners cannot reach the local host; possible later with a polling agent (e.g. Watchtower) |
| Hosted dbt docs behind SSO | No private hosting needed for a public portfolio project; same generation step |

## Consequences

- Positive: no change reaches `main` without lint, tests, an image that builds and a dbt build of the affected models; a pull request that changes one model builds ~18 nodes instead of ~160.
- Positive: every version is an immutable image in GHCR; deploy and rollback are one command.
- Negative: the manifest describes `main`, not what Airflow last ran; they differ only between a merge and its deployment.
- Negative: artifacts expire after 90 days without a push to `main`; CI then falls back to a full build.
- Negative: the docs site without catalog lacks warehouse statistics and compiled SQL.
