# ADR-0018: Access grants and tag-based PII masking

- **Status:** Accepted
- **Date:** 2026-11-28
- **Related:** [data-governance.md](../governance/data-governance.md) · [07_governance.sql](../../infrastructure/snowflake/setup/07_governance.sql) · [evidence](../governance/evidence/stage-5-governance-tests.md)

## Context

Analysts must read only the Gold layer, with email and phone masked; the data team sees clear values. dbt drops and recreates tables on every build, so anything attached to a table (grants, column policies, tags) is lost unless it is re-applied. P-06 left two choices open: how grants are given, and column-level vs tag-based masking.

## Decision

| # | Decision |
|---|---|
| P-06a | **Grants as SQL owned by governance**, not dbt `grants` config: schema-level **future grants** in `07_governance.sql`. Production schemas are pre-created there (owner `TRANSFORMER_PROD`) so the future grants exist before the first build. `ANALYST` reads `ANALYTICS.MARTS` only; `TRANSFORMER` reads all of `ANALYTICS` (comparisons, `--defer` in Stage 7) |
| P-06b | **Tag-based masking.** Tag `GOVERNANCE.TAGS.PII` (`email`, `phone`) with one masking policy `PII_STRING_MASK`: clear for `TRANSFORMER` / `TRANSFORMER_PROD` (`IS_ROLE_IN_SESSION`), partial mask for everyone else, by tag value (`SYSTEM$GET_TAG_ON_CURRENT_COLUMN`) |
| D-61 | dbt only **classifies**: column `meta: {pii: email | phone}` in the model YAML; the post-hook `apply_pii_tags` tags those columns after every build |
| D-62 | Governance objects live in a separate database `GOVERNANCE` (schemas `TAGS`, `POLICIES`), owned by `ACCOUNTADMIN`; dbt roles get `APPLY` on the tag only |
| D-63 | `DBT_PROD_SVC` and the first production build moved from Stage 6 to Stage 5 (`make dbt-build-prod`); `ANALYST_DEMO` moved to Stage 8 (Power BI). Tests assume the role with `USE SECONDARY ROLES NONE` |
| D-64 | Contracts enforced on the six Gold models |

## Alternatives considered

| Alternative | Pros | Cons | Why not chosen |
|---|---|---|---|
| dbt `grants` config | Grants versioned next to the model | Any model change can grant access: no separation of duties | Access belongs to governance |
| Column-level masking policy | Simplest syntax | Lost when dbt recreates the table; must be re-attached per column | A tagged column needs only the tag; the policy follows the tag |
| Secure views without PII columns | Hides columns entirely | Analysts lose the email domain and last digits; one more layer | Partial masking keeps analytical value |
| Policies in the `ANALYTICS` database | One database less | Owned by dbt's production role; a `dbt` full rebuild could drop them | Separate ownership and lifecycle |

## Consequences

- Positive: a new PII column is protected by adding `meta: {pii: ...}` to the YAML: documentation and control in one place.
- Positive: controls live in Snowflake, so they apply to every client (Power BI, SQL, notebooks).
- Negative: when dbt recreates `dim_customer`, its PII columns are untagged until the post-hook runs (seconds). An analyst querying in that window would see clear values. Accepted for this project; production-grade options are building into a separate schema and swapping it in (blue/green), or a schema-level tag with a policy that exempts non-PII columns.
- Negative: a user who holds `TRANSFORMER` as a secondary role sees clear values even under `USE ROLE ANALYST`. Documented; tests use `USE SECONDARY ROLES NONE`.
