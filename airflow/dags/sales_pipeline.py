"""sales_pipeline: daily ingestion and transformation (docs/architecture/data-flow.md, section 3).

check_new_source_data ─► airbyte sync ×3 (trigger + deferrable sensor)
        │                 ─► dbt source freshness ─► dbt build
        │
        └─ nothing new: every downstream task is skipped and the run ends as success (ADR-0015)

Connections (environment variables in airflow/compose.yaml, values from .env):
  airbyte_default   Airbyte public API (client credentials)
  sources_postgres  source PostgreSQL, read-only role airbyte_reader
  snowflake_prod    Snowflake as DBT_PROD_SVC (key pair mounted read-only)
Airflow variable airbyte_connection_ids: {"ecommerce": "<uuid>", "crm": "<uuid>", "erp": "<uuid>"}
"""

from __future__ import annotations

import logging

import pendulum
from airflow.providers.airbyte.operators.airbyte import AirbyteTriggerSyncOperator
from airflow.providers.airbyte.sensors.airbyte import AirbyteJobSensor
from airflow.providers.postgres.hooks.postgres import PostgresHook
from airflow.providers.snowflake.hooks.snowflake import SnowflakeHook
from airflow.providers.standard.operators.bash import BashOperator
from airflow.providers.standard.operators.python import ShortCircuitOperator
from airflow.sdk import DAG

log = logging.getLogger(__name__)

SOURCE_TABLES = {
    "ecommerce": ["customers", "orders", "order_items", "payments", "returns", "return_items"],
    "crm": ["customers", "customer_contacts"],
    "erp": ["product_categories", "products", "product_cost_history"],
}
DBT = "cd /opt/project/dbt && /opt/dbt-venv/bin/dbt"


def has_new_source_data() -> bool:
    """True when a source table changed after its copy in RAW, or RAW is ahead of Gold.

    1. MAX(updated_at) per table in PostgreSQL vs the same column in RAW (Airbyte keeps
       the source value): newer in the source = rows not synced yet.
    2. Latest Airbyte load of the order tables vs the watermark of fct_sales: RAW newer
       than Gold = a previous run synced but dbt did not finish.
    Reads the data itself, so it keeps no state in Airflow and stays correct after
    manual syncs or failed runs.
    """
    snowflake = SnowflakeHook(snowflake_conn_id="snowflake_prod")
    for database, tables in SOURCE_TABLES.items():
        postgres = PostgresHook(postgres_conn_id="sources_postgres", database=database)
        for table in tables:
            source_max = postgres.get_first(f"select max(updated_at) from {table}")[0]
            raw_max = snowflake.get_first(f"select max(updated_at) from raw.{database}.{table}")[0]
            if source_max is not None and (raw_max is None or source_max > raw_max):
                log.info("New data in %s.%s: %s > RAW %s", database, table, source_max, raw_max)
                return True

    raw_loaded, gold_loaded = snowflake.get_first(
        """select
               greatest(
                   (select max(_airbyte_extracted_at) from raw.ecommerce.orders),
                   (select max(_airbyte_extracted_at) from raw.ecommerce.order_items)
               ),
               (select max(_loaded_at) from analytics.marts.fct_sales)"""
    )
    if gold_loaded is None or raw_loaded > gold_loaded:
        log.info("RAW loaded at %s, Gold processed up to %s: run dbt", raw_loaded, gold_loaded)
        return True

    log.info("No new source data: downstream tasks are skipped")
    return False


with DAG(
    dag_id="sales_pipeline",
    description="Airbyte syncs and dbt build (production) when the sources have new data",
    schedule="0 6 * * *",  # 06:00 America/New_York (AIRFLOW__CORE__DEFAULT_TIMEZONE)
    start_date=pendulum.datetime(2026, 11, 1, tz="America/New_York"),
    catchup=False,  # after downtime, run once for the latest interval only
    max_active_runs=1,
    default_args={"retries": 2, "retry_delay": pendulum.duration(minutes=2)},
    tags=["pipeline", "airbyte", "dbt"],
) as dag:
    check_new_source_data = ShortCircuitOperator(
        task_id="check_new_source_data",
        python_callable=has_new_source_data,
    )

    dbt_source_freshness = BashOperator(
        task_id="dbt_source_freshness",
        bash_command=f"{DBT} source freshness --target prod",
    )

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"{DBT} build --target prod",
        retries=0,  # a failing test must be looked at, not retried
    )

    for source in SOURCE_TABLES:
        trigger = AirbyteTriggerSyncOperator(
            task_id=f"airbyte_sync_{source}",
            airbyte_conn_id="airbyte_default",
            connection_id=f"{{{{ var.json.airbyte_connection_ids.{source} }}}}",
            asynchronous=True,  # returns the job id at once; the sensor waits
        )
        wait = AirbyteJobSensor(
            task_id=f"wait_sync_{source}",
            airbyte_conn_id="airbyte_default",
            airbyte_job_id=trigger.output,
            deferrable=True,  # waits in the triggerer, without holding a task slot
            timeout=60 * 60,
        )
        check_new_source_data >> trigger >> wait >> dbt_source_freshness

    dbt_source_freshness >> dbt_build
