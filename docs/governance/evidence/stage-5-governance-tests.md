# Stage 5 · Governance acceptance tests

- **Date:** 2026-11-28 · **Environment:** production (`ANALYTICS`), after `make dbt-build-prod`
- **How:** `make governance-test` ([governance_tests.py](../../../infrastructure/snowflake/checks/governance_tests.py)). Each test switches to one role with `USE SECONDARY ROLES NONE`, so only that role's privileges apply. Masking is verified with patterns and counts: no personal data is printed or stored.

| ID | Role | Check | Result | Detail |
|---|---|---|---|---|
| T-G1 | `ANALYST` | read RAW.CRM.CUSTOMER_CONTACTS | ✅ pass | denied (2003) |
| T-G2 | `ANALYST` | read ANALYTICS.STAGING | ✅ pass | denied (2003) |
| T-G3 | `ANALYST` | email and phone in DIM_CUSTOMER are masked | ✅ pass | 50150 rows · masked emails 50150 · masked phones 46162/46162 |
| T-G4 | `TRANSFORMER` | email and phone in DIM_CUSTOMER are clear | ✅ pass | 50150 rows · masked emails 0 · masked phones 0/46162 |
| T-G5 | `TRANSFORMER` | create a table in ANALYTICS.MARTS | ✅ pass | denied (3001) |
| T-G6 | `LOADER` | read ANALYTICS.MARTS | ✅ pass | denied (2003) |
| T-G7 | `USERADMIN` | service users have no password (key pair only) | ✅ pass | AIRBYTE_SVC: SERVICE, password false, DBT_PROD_SVC: SERVICE, password false |

**Persistence after a rebuild:** the marts were rebuilt in production (dbt recreates the tables) and T-G3 / T-G4 were run again with the same results. The post-hook tags the PII columns after every build; the grants are future grants.

**Masked formats seen by `ANALYST`:** email `*****@<domain>`, phone `***-***-<last 4 digits>`.

**T-G8** (Stage 8, 2026-11-29): Power BI Desktop connected as `ANALYST_DEMO` / `ANALYST` imports `dim_customer` with email `*****@<domain>` and phone `***-***-<last 4>`: ✅ masked.
