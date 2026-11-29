{#
    Drops the schemas a pull request created in CI (CI_PR_<n>, CI_PR_<n>_STAGING, ...).
    Called by .github/workflows/pr-cleanup.yml when the pull request is closed:
      dbt run-operation drop_ci_schemas --args '{pr_number: 12}' --target ci
#}
{% macro drop_ci_schemas(pr_number) %}
    {% set prefix = 'CI_PR_' ~ pr_number %}
    {% set schemas = run_query(
        "select schema_name from " ~ target.database ~ ".information_schema.schemata"
        ~ " where schema_name = '" ~ prefix ~ "' or startswith(schema_name, '" ~ prefix ~ "_')"
    ).columns[0].values() %}
    {% for schema in schemas %}
        {% do run_query("drop schema if exists " ~ target.database ~ "." ~ schema ~ " cascade") %}
        {{ log("Dropped " ~ target.database ~ "." ~ schema, info=True) }}
    {% endfor %}
    {% if not schemas %}{{ log("No schemas to drop for " ~ prefix, info=True) }}{% endif %}
{% endmacro %}
