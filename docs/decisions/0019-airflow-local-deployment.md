# ADR-0019: Airflow image, local deployment and pipeline DAG

- **Status:** Accepted
- **Date:** 2026-11-28
- **Related:** [ADR-0008](0008-airflow-with-docker-compose.md) · [ADR-0009](0009-run-dbt-with-bashoperator-in-isolated-venv.md) · [ADR-0010](0010-container-image-deployment-model.md) · [ADR-0015](0015-skip-pipeline-when-no-new-data.md) · [airflow/](../../airflow/)

## Context

Stage 6 automates the pipeline: Airbyte syncs and the production dbt build, once a day, skipping runs without new data. Earlier ADRs fixed the direction (Docker Compose, dbt from `BashOperator` in an isolated virtualenv, a versioned image as the deployment unit). This ADR records the implementation choices.

## Decision

| # | Decision |
|---|---|
| D-68 | `apache/airflow:3.4.0-python3.12`; providers airbyte 6.2.0, postgres 7.1.1, snowflake 6.20.0, standard 1.21.0, pinned to the official constraints file |
| D-69 | One image (`airflow/Dockerfile`): Airflow + providers, `/opt/dbt-venv` (dbt), `/opt/generator-venv` (data generator), the dbt project with its packages, the DAGs. Requirements exported from `uv.lock` (`make airflow-requirements`). No secrets in the image |
| D-70 | Compose trimmed from the official file: LocalExecutor; `airflow-db`, `airflow-init`, `airflow-apiserver` (127.0.0.1:8080), `airflow-scheduler`, `airflow-dag-processor`, `airflow-triggerer`, with memory limits. SimpleAuthManager, user `admin`, password from `.env` |
| D-71 | Containers join the Docker network `kind`: PostgreSQL as `sources-postgres`, Airbyte as `http://airbyte-abctl-control-plane/api/public/v1/` |
| D-72 | Connections as `AIRFLOW_CONN_*` environment variables built from `.env`; Airflow variable `airbyte_connection_ids` from `AIRBYTE_CONNECTION_IDS`; the `DBT_PROD_SVC` key mounted read-only |
| D-73 | `check_new_source_data` (`ShortCircuitOperator`): runs when a source table is newer than RAW **or** RAW is newer than Gold (`fct_sales._loaded_at`). The second condition, added to ADR-0015, re-runs dbt after a run that synced but failed in dbt |
| D-74 | `AirbyteTriggerSyncOperator` (asynchronous) + `AirbyteJobSensor` (deferrable) per connection, in parallel |
| D-75 | `dbt source freshness` then `dbt build --target prod` (`BashOperator`, `dbt_build` without retries); dbt artifacts in `/tmp/dbt` |
| D-76 | `simulate_source_activity`: manual DAG running the generator |
| D-77 | `sales_pipeline` daily at 06:00 America/New_York, `catchup=False`, `max_active_runs=1`, 2 retries |
| D-78 | DAG integrity check inside the image (`make airflow-test`), used by CI in Stage 7 |

## Alternatives considered

| Alternative | Why not chosen |
|---|---|
| Official compose with CeleryExecutor | Redis, workers and Flower add memory and moving parts for a single host |
| Mount DAGs and the dbt project into the containers | Faster edits, but the image would not be the complete, versioned artifact required by ADR-0010 |
| Airbyte operator in synchronous mode | Holds a task slot while the sync runs; the deferrable sensor waits in the triggerer |
| Connections in the web UI | Not reproducible; lost with the metadata database |
| Source-vs-RAW check only (ADR-0015 as written) | A run that synced but failed in dbt would be skipped until new source data arrived |

## Consequences

- Positive: one command (`make airflow-up`) runs the whole platform; a run without new data costs almost no warehouse time.
- Positive: the image runs unchanged in Stage 7 (CI builds it, GHCR stores it).
- Negative: the image is ~3.9 GB; a DAG change needs a rebuild (~30 s with the layer cache).
- Negative: tasks run inside the scheduler container (LocalExecutor): a heavy dbt build shares its 2 GB limit.
- The schedule only fires while the machine is on; after downtime, `catchup=False` runs the latest interval once.
