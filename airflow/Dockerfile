# Airflow image for the Sales Analytics Platform (ADR-0008, ADR-0009, ADR-0010).
# Build from the repository root (the Makefile wraps this):
#   docker build -f airflow/Dockerfile -t sales-analytics-airflow:dev .
#
# One image contains everything one pipeline version needs:
#   Airflow + providers   the orchestrator (Airflow's own Python environment)
#   /opt/dbt-venv         dbt Core, isolated: Airflow and dbt need different library versions
#   /opt/generator-venv   data generator for the simulate DAG, isolated for the same reason
#   /opt/project          dbt project and generator code, DAGs in /opt/airflow/dags
# Secrets are never copied: the Snowflake key is mounted at runtime.
FROM apache/airflow:3.4.0-python3.12

ARG AIRFLOW_VERSION=3.4.0
ARG PYTHON_VERSION=3.12

# Providers, constrained to the versions tested with this Airflow release
COPY airflow/requirements-airflow.txt /tmp/requirements-airflow.txt
RUN pip install --no-cache-dir -r /tmp/requirements-airflow.txt \
    --constraint "https://raw.githubusercontent.com/apache/airflow/constraints-${AIRFLOW_VERSION}/constraints-${PYTHON_VERSION}.txt"

# The image runs as the "airflow" user, which cannot write to /opt: create the folders as root
USER root
RUN mkdir -p /opt/dbt-venv /opt/generator-venv /opt/project /opt/keys \
    && chown airflow:root /opt/dbt-venv /opt/generator-venv /opt/project /opt/keys
USER airflow

# dbt and the generator in their own virtual environments (exported from uv.lock)
COPY airflow/requirements-dbt.txt airflow/requirements-generator.txt /tmp/
RUN python -m venv /opt/dbt-venv \
    && /opt/dbt-venv/bin/pip install --no-cache-dir -r /tmp/requirements-dbt.txt \
    && python -m venv /opt/generator-venv \
    && /opt/generator-venv/bin/pip install --no-cache-dir -r /tmp/requirements-generator.txt

# Project code. The dbt packages are installed at build time, so runs need no internet.
COPY --chown=airflow:root dbt /opt/project/dbt
COPY --chown=airflow:root data_generator /opt/project/data_generator
RUN cd /opt/project/dbt \
    && DBT_PROFILES_DIR=. SNOWFLAKE_ACCOUNT=build DBT_PRIVATE_KEY_PATH=/dev/null \
       /opt/dbt-venv/bin/dbt deps

# DAGs last: changing a DAG rebuilds only this layer
COPY --chown=airflow:root airflow/dags /opt/airflow/dags
