"""DAG integrity check: every DAG file imports without errors and has the expected tasks.

Runs inside the Airflow image (`make airflow-test`), where Airflow and the providers
are installed; in CI (Stage 7) it runs against the image built for the pull request.
"""

import sys

from airflow.models.dagbag import DagBag

EXPECTED = {
    "sales_pipeline": {
        "check_new_source_data",
        "airbyte_sync_ecommerce",
        "wait_sync_ecommerce",
        "airbyte_sync_crm",
        "wait_sync_crm",
        "airbyte_sync_erp",
        "wait_sync_erp",
        "dbt_source_freshness",
        "dbt_build",
    },
    "simulate_source_activity": {"simulate"},
}

bag = DagBag(dag_folder="/opt/airflow/dags")  # examples off: AIRFLOW__CORE__LOAD_EXAMPLES
errors = dict(bag.import_errors)
for dag_id, tasks in EXPECTED.items():
    dag = bag.dags.get(dag_id)
    if dag is None:
        errors[dag_id] = "DAG not found"
    elif set(dag.task_ids) != tasks:
        errors[dag_id] = f"tasks {sorted(dag.task_ids)} != {sorted(tasks)}"

for name, error in errors.items():
    print(f"FAIL {name}: {error}")
print(f"{len(bag.dags)} DAGs, {len(errors)} errors")
sys.exit(1 if errors else 0)
