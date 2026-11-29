# Power BI project: `SalesAnalytics`

Power BI Desktop report on the Gold layer (`ANALYTICS.MARTS`), saved as a **Power BI Project (PBIP)**: the semantic model and the report are text files (TMDL and PBIR) reviewed in Git like any other code. Design: [ADR-0021](../docs/decisions/0021-power-bi-semantic-model-and-report.md) · Metrics: [metrics-definition.md](../docs/business/metrics-definition.md).

## Layout

| Path | Format | Content |
|---|---|---|
| `SalesAnalytics.pbip` | JSON | Entry point: open this file in Power BI Desktop |
| `SalesAnalytics.SemanticModel/definition/expressions.tmdl` | TMDL | Connection parameters: `SnowflakeServer`, `SnowflakeWarehouse` (`REPORTING_WH`), `SnowflakeRole` (`ANALYST`), `SnowflakeDatabase` (`ANALYTICS`) |
| `SalesAnalytics.SemanticModel/definition/tables/*.tmdl` | TMDL + Power Query (M) | One file per Gold table: Snowflake source, typed columns, and the **DAX measures** (in `fct_sales` and `fct_returns`, by display folder) |
| `SalesAnalytics.SemanticModel/definition/relationships.tmdl` | TMDL | Facts → dimensions, single direction; returns: refund date (active) and order date (inactive, cohort view) |
| `SalesAnalytics.Report/definition/pages/<page>/visuals/<visual>/visual.json` | PBIR (JSON) | One file per visual: type, position, fields |
| `SalesAnalytics.Report/StaticResources/RegisteredResources/SalesAnalyticsDark.json` | Theme | Dark, high-contrast theme |

Not versioned (`.gitignore`): `.pbi/localSettings.json`, `.pbi/cache.abf` (local cache with data). Credentials are never in these files: Power BI Desktop keeps them in the user's data source settings.

## Pages

| Page | Questions (analytical-requirements.md) |
|---|---|
| Overview | KPIs, Net Revenue trend, Gross → Net bridge, growth MoM / YoY, AOV (BQ-01, 02, 03, 09) |
| Products | Net Revenue and margin by category, margin by subcategory, product table (BQ-04, 07, 10) |
| Customers | Net Revenue, orders and AOV by segment **at purchase time** (SCD2); customer table with masked email (BQ-05, 09, 12) |
| Geography | Net Revenue and cancelled value by census region, AOV by division, states (BQ-06, 08) |
| Returns and cancellations | Returns by refund date vs cohort (order date), return rate by category, reasons, cancelled value (BQ-07, 08, 11) |
| Reconciliation | Monthly Gross, Discounts, Returns and Net Revenue, to compare with the SQL in metrics-definition.md (CC-10) |

## Open the project on a machine

1. Install **Power BI Desktop** (free, Microsoft Store; Windows only) and Git. Connector: the default Snowflake implementation 2.0 (do not enable "Use legacy Snowflake connector implementation").
2. Clone the repository. Keep your server name out of commits:
   ```bash
   git update-index --skip-worktree powerbi/SalesAnalytics.SemanticModel/definition/expressions.tmdl
   ```
3. Key pair for `ANALYST_DEMO`, generated **on this machine** (Git Bash or WSL):
   ```bash
   mkdir -p ~/.snowflake/keys && cd ~/.snowflake/keys
   openssl genrsa 2048 | openssl pkcs8 -topk8 -inform PEM -out analyst_demo.p8 -nocrypt
   openssl rsa -in analyst_demo.p8 -pubout -out analyst_demo.pub
   grep -v "PUBLIC KEY" analyst_demo.pub | tr -d '\n'; echo
   ```
   In Snowsight, as `USERADMIN`: `ALTER USER ANALYST_DEMO SET RSA_PUBLIC_KEY = '...'` (first machine) or `RSA_PUBLIC_KEY_2` (second machine).
4. Open `SalesAnalytics.pbip` → **Transform data → Edit parameters** → `SnowflakeServer` = `<orgname>-<accountname>.snowflakecomputing.com`.
5. Credentials: **Key pair**, user `ANALYST_DEMO`, private key pasted from the clipboard (`cat ~/.snowflake/keys/analyst_demo.p8 | clip.exe` in WSL, `| clip` in Git Bash). Clear the clipboard afterwards.
6. **Refresh** (Import mode, ~1M rows, 1–3 minutes; `REPORTING_WH` suspends 60 s after).

Email and phone arrive **masked** (`*****@domain`, `***-***-0100`): the `ANALYST` role is subject to the tag-based masking policy (T-G8).

## Editing

- Visual changes in Desktop (drag, resize, format) rewrite the PBIR files: commit them like code. "Detect and reload external PBIP changes" (Options → Preview features) reloads the project when the files change on disk.
- Measures, columns and relationships can be edited in Desktop or directly in the TMDL files (also in Desktop's **TMDL view**). A change in TMDL needs a refresh when it changes the Power Query or types.
- Gotchas found while building it (PROJECT_CONTEXT K-34…K-37): relationships take no `///` description; Snowflake numbers arrive as floating point (typed explicitly in Power Query); one measure scale per chart; the `active` flag on a table column breaks the table.
