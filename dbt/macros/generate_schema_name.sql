{#
    Schema for each model, seed and snapshot (overrides dbt's default).

    | Target   | Folder schema (+schema) | Result                      |
    |----------|-------------------------|-----------------------------|
    | prod     | staging                 | STAGING                     |
    | dev / ci | staging                 | DBT_<DEVELOPER>_STAGING / CI_PR_<n>_STAGING |
    | any      | none                    | the target schema           |

    In production the schemas have clean names that analysts and Power BI use.
    Everywhere else the target schema is a prefix, so every developer and every
    pull request builds in its own isolated schemas.
    Docs: https://docs.getdbt.com/docs/build/custom-schemas
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- elif target.name == 'prod' -%}
        {{ custom_schema_name | trim | upper }}
    {%- else -%}
        {{ target.schema }}_{{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
