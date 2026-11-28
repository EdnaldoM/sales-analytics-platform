{#
    Post-hook: tags the PII columns of a model with GOVERNANCE.TAGS.PII.
    A column is PII when its YAML has `config: meta: {pii: email | phone}`.
    The masking policy attached to the tag (infrastructure/snowflake/setup/
    07_governance.sql) masks those columns for everyone outside the data team.

    Why a post-hook: dbt recreates tables on every build, and tags set on the
    columns of the old table are lost. The hook tags them again after each build.
#}
{% macro apply_pii_tags() -%}
    {%- set assignments = [] -%}
    {%- for column in model.columns.values() -%}
        {%- set pii = column.config.get('meta', {}).get('pii') or column.meta.get('pii') -%}
        {%- if pii -%}
            {%- do assignments.append(column.name ~ " set tag " ~ var('pii_tag') ~ " = '" ~ pii ~ "'") -%}
        {%- endif -%}
    {%- endfor -%}
    {%- if assignments -%}
        alter {{ 'view' if model.config.materialized == 'view' else 'table' }} {{ this }}
        modify column {{ assignments | join(', ') }}
    {%- else -%}
        select 1 /* no PII columns in {{ this.identifier }} */
    {%- endif -%}
{%- endmacro %}
