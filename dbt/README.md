# dbt project: `sales_analytics`

Transforms `RAW` (Bronze, loaded by Airbyte) into Silver and Gold in Snowflake. Design: [data-model.md](../docs/architecture/data-model.md) · Metrics: [metrics-definition.md](../docs/business/metrics-definition.md) · How to run: [getting-started.md](../docs/getting-started.md#73-dbt-stage-4).

## Layout

| Folder | Content | Schema (dev / prod) | Materialization |
|---|---|---|---|
| `models/staging/<system>/` | `stg_<system>__<table>`: one model per source table, same grain; renaming, typing, cleaning of quality issues | `DBT_<DEVELOPER>_STAGING` / `STAGING` | view |
| `models/intermediate/` | `int_<entity>__<verb>`: business logic shared by marts | `..._INTERMEDIATE` / `INTERMEDIATE` | view (table when heavy and reused) |
| `models/marts/` | `fct_*`, `dim_*`: Gold star schema | `..._MARTS` / `MARTS` | table / incremental |
| `snapshots/` | `snap_<system>__<table>`: history of source tables (SCD2) | `..._SNAPSHOTS` / `SNAPSHOTS` | snapshot |
| `seeds/` | Reference data (CSV) | `..._STAGING` / `STAGING` | seed |
| `macros/` | Reusable SQL expressions (one macro per cleaning rule) | — | — |
| `tests/` | Singular tests (data quality and reconciliation rules) | — | — |

## Conventions

**Files**
- Every model has its **own YAML file next to it**, with the same name: `stg_ecommerce__orders.sql` + `stg_ecommerce__orders.yml` (description, column docs, tests). Whoever edits the SQL sees the YAML right below it.
- Sources are declared once per system: `models/staging/<system>/_<system>__sources.yml`.
- Generic tests use the `arguments:` property (dbt 1.10+ syntax).

**SQL**
- **Import CTEs first**: one CTE per upstream relation, named after it (`select * from {{ ref(...) }}` or `{{ source(...) }}`). `ref()` and `source()` appear **only** in import CTEs, never in joins.
- **No table aliases** (`a`, `b`, `o`): joins and columns use the CTE name (`orders.order_id`).
- Then logical CTEs with descriptive names (`renamed`, `deduplicated`, `joined`), and a final `select * from final` (or the last CTE).
- Lowercase keywords and functions; one column per line; trailing commas.
- **No vertical alignment** of `as`: write `cost_id::number as cost_id`, with a single space.
- A comment at the top of each model states its grain and the quality issues it handles (Q1–Q12).

**Governance**
- PII columns are declared in the model YAML: `config: meta: {pii: email}` (or `phone`). The marts post-hook `apply_pii_tags` tags them with `GOVERNANCE.TAGS.PII`, whose masking policy hides them from analysts ([ADR-0018](../docs/decisions/0018-access-and-pii-masking.md)).
- Gold models have enforced contracts: every column has a `data_type`.

These rules are enforced by SQLFluff (`make lint-sql`, and in CI on every pull request): `aliasing.forbid` (AL07, no table aliases) and `layout.spacing` (LT01, no extra spaces), plus the core rules. Configuration: [.sqlfluff](.sqlfluff).
