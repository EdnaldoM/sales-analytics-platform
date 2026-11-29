# ADR-0021: Power BI semantic model and report

- **Status:** Accepted
- **Date:** 2026-11-29
- **Related:** [metrics-definition.md](../business/metrics-definition.md) · [analytical-requirements.md](../business/analytical-requirements.md) · [ADR-0018](0018-access-and-pii-masking.md) · [powerbi/](../../powerbi/README.md)

## Context

Stage 8 delivers the consumption layer: business metrics in a BI tool connected directly to the Gold models, with PII masked for analysts. Open questions were how Power BI authenticates to Snowflake after the MFA enforcement for person users, how a report is versioned, and how the metric rules are kept identical to the SQL definitions.

## Decision

| # | Decision |
|---|---|
| D-88 | User `ANALYST_DEMO`: `TYPE = PERSON`, role `ANALYST`, warehouse `REPORTING_WH`, secondary roles off, **key pair only** (no password). Power BI Desktop supports key-pair authentication with the Snowflake connector 2.0 (ADBC) |
| D-89 | One key per machine (`RSA_PUBLIC_KEY`, `RSA_PUBLIC_KEY_2`), generated where Power BI runs; private keys are never copied between machines |
| D-90 | **Import mode** over `ANALYTICS.MARTS`; `REPORTING_WH` runs only during a refresh |
| D-91 | Connection parameters in the model (server, warehouse, role, database); the account server is kept out of commits (`git update-index --skip-worktree`) |
| D-92 | **PBIP** (GA): semantic model in **TMDL**, report in **PBIR** (default since September 2026). The model is written as code (tables, typed Power Query, relationships, measures); report pages are generated as PBIR and polished in Desktop |
| D-93 | Model: 6 Gold tables, single-direction relationships, `dim_date` marked as date table, returns with an active refund-date and an inactive order-date relationship (`USERELATIONSHIP` for the cohort view), technical columns hidden, implicit measures discouraged |
| D-94 | 20 DAX measures in display folders, each with a description, mirroring metrics-definition.md: facts aggregated separately and combined through shared dimensions (no fan-out); growth and margin return blank when there is no data or no cost |
| D-95 | Types set explicitly in Power Query: ids and keys `Int64`, money `Currency` (fixed decimal). The connector returns Snowflake numbers as floating point |
| D-96 | 6 pages: Overview, Products, Customers, Geography, Returns and cancellations, Reconciliation. Dark high-contrast theme. Visual polish is done in Desktop |

## Alternatives considered

| Alternative | Why not chosen |
|---|---|
| Username/password (+ MFA) | Password-only sign-in is no longer allowed for person users; the connector marks it as being deprecated |
| Microsoft Entra ID SSO | Needs an Entra tenant and a Snowflake External OAuth integration; DirectQuery only |
| DirectQuery | Every interaction queries Snowflake (warehouse always on, slower visuals); ~1M rows fit comfortably in Import |
| `.pbix` file | Binary: no reviewable diffs |
| Measures in a separate "measure table" | Common convention; a dedicated table adds an artificial object. Measures live in the fact they aggregate, organised by folders |
| Map visuals | Depend on Bing/Azure Maps settings; bar charts by state and region answer BQ-06 |

## Consequences

- Positive: the metric definitions exist once in SQL (dbt) and once in DAX, both reviewed in Git, and reconciled to the cent (Net Revenue $112,484,970.87 in both).
- Positive: governance holds at the BI layer without BI logic: the analyst role receives masked values from Snowflake (T-G8).
- Negative: the report needs a manual refresh in Desktop; scheduled refresh needs the Power BI Service and a license (out of scope).
- Negative: the dashboard reflects Gold at refresh time, not continuously.
