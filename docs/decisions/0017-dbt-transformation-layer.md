# ADR-0017: dbt transformation layer

- **Status:** Accepted
- **Date:** 2026-11-28
- **Related:** [ADR-0002](0002-medallion-architecture-with-dimensional-gold.md) · [ADR-0009](0009-run-dbt-with-bashoperator-in-isolated-venv.md) · [data-model.md](../architecture/data-model.md) · [dbt/README.md](../../dbt/README.md)

## Context

Stage 4 implements the Silver and Gold layers designed in Stage 1. Several choices were left for implementation: the dbt version, how developers connect, schema naming, `on_schema_change` for incremental facts (P-04) and intermediate materializations (P-05). During the stage, dbt Labs made **dbt v2** (a Rust rewrite, formerly "Fusion") the default for new installations.

## Decision

| # | Decision |
|---|---|
| D-52 | **dbt Core 1.12** (`dbt-core` 1.12.7, `dbt-snowflake` 1.12.5, `dbt_utils` 1.4.1) in a `dbt` dependency group of the uv project; project in `dbt/`; commands through `make dbt-*` |
| D-53 | Developers connect with a **key pair on their own Snowflake user** (`PERSON`), role `TRANSFORMER`. The profile uses the user's **login name**, which can differ from the user name |
| D-54 | `06_transform_grants.sql`: dbt roles read the three `RAW` source schemas (current and **future** tables) and create schemas in `ANALYTICS_DEV` / `ANALYTICS` |
| D-55 | `generate_schema_name`: `DBT_<DEVELOPER>_<FOLDER>` in dev, `CI_PR_<n>_<FOLDER>` in CI, `<FOLDER>` in prod |
| D-56 | `profiles.yml` versioned without secrets (`env_var()`), targets `dev`, `ci`, `prod` |
| P-04 | Incremental facts: `merge` on the grain key, `on_schema_change = append_new_columns`; watermark `_loaded_at` = latest Airbyte load of the item **or** its header; lookback var `incremental_lookback_days` (3) |
| P-05 | Staging and intermediate are views, except `int_customers__identity_resolved` (table: heavy and reused). Dimensions are tables |
| D-57 | Tests: generic tests per model, singular tests DQ-01…DQ-08 plus integrity tests, **unit tests** for the money and matching rules, source freshness on `_airbyte_extracted_at` |
| D-58 | Conventions (project owner's standard, [dbt/README.md](../../dbt/README.md)): one YAML file next to each model; import CTEs, `ref()`/`source()` only there; no table aliases; no vertical alignment. Enforced by SQLFluff in Stage 7 |
| D-59 | `make` runs dbt without `DBT_*` variables exported by the shell for other projects (`env -u DBT_DEFER ...`): the project always runs with its own configuration |

## Alternatives considered

| Alternative | Pros | Cons | Why not chosen |
|---|---|---|---|
| **dbt v2** (D-52) | New engine, faster, where new features land | Not confirmed as GA (`dbt-core` 2.0 still a release candidate on PyPI); default distribution under a proprietary license (open-source build: `dbt-oss`); drivers downloaded at first run (complicates the Airflow image); less learning material | The project requires dbt Core; dbt Core 1.x remains fully supported. No migration planned |
| `externalbrowser` sign-in for developers (D-53) | No key file | A browser prompt for MFA on every session | Key pair is strong authentication and works unattended |
| `on_schema_change = fail` (P-04) | Every schema change is deliberate | Adding a column needs a manual full refresh | New columns are additive and common; removed or retyped columns still need a full refresh |
| Ephemeral intermediate models (P-05) | No objects in the warehouse | SQL hidden inside the consumers; harder to inspect and test | Views are cheap and inspectable |
| One YAML per folder (D-58) | dbt Labs style guide; fewer files | YAML far from the SQL it documents | Owner's preference: the YAML next to the model is edited together with it |

## Consequences

- Positive: Gold reconciles to the cent with PostgreSQL; an incremental run gives the same result as a full refresh; unit tests prove the money rules with fixed inputs.
- Positive: the same project runs in dev, CI and prod with environment variables only.
- Negative: a full `dbt build` scans ~1M order items (~40 s on X-Small). Acceptable at this volume.
- Negative: facts keep the customer version resolved at load time; a customer matched to the CRM later is corrected by a periodic full refresh (data-model.md, section 5.2).
- Negative: snapshot history starts at the first snapshot run; earlier segment changes in the generated history are unknown (first version from 1900-01-01).

## References

- [dbt incremental models](https://docs.getdbt.com/docs/build/incremental-models) · [snapshots](https://docs.getdbt.com/docs/build/snapshots) · [unit tests](https://docs.getdbt.com/docs/build/unit-tests) · [custom schemas](https://docs.getdbt.com/docs/build/custom-schemas)
- [dbt Snowflake setup (key pair)](https://docs.getdbt.com/docs/core/connect-data-platform/snowflake-setup)
- [Upgrading to dbt v2](https://docs.getdbt.com/docs/dbt-versions/dbt-upgrade/upgrading-to-v2)
