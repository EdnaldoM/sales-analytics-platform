"""simulate_source_activity: one "tick" of activity in the source systems (manual only).

Same as `make simulate`: new orders, status changes, returns, CRM and ERP updates
with real timestamps. Kept out of sales_pipeline on purpose (ADR-0015): a data
platform does not control its source systems.
"""

from __future__ import annotations

import pendulum
from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG

with DAG(
    dag_id="simulate_source_activity",
    description="Add one run of new activity to the source PostgreSQL databases",
    schedule=None,  # trigger manually from the UI
    start_date=pendulum.datetime(2026, 11, 1, tz="America/New_York"),
    catchup=False,
    tags=["sources", "demo"],
) as dag:
    BashOperator(
        task_id="simulate",
        bash_command="cd /opt/project && /opt/generator-venv/bin/python -m data_generator simulate",
    )
