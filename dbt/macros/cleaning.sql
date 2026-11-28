{#
    Cleaning rules shared by the staging models, one macro per planned
    quality issue (docs/architecture/source-systems.md, section "Planned data
    quality issues"). Each macro returns a SQL expression.
#}

{# Q1: 'John.Doe@Mail.com ' -> 'john.doe@mail.com'. Empty text becomes null. #}
{% macro normalize_email(column) -%}
    nullif(lower(trim({{ column }})), '')
{%- endmacro %}


{#
    Q4: any US phone format -> E.164 ('+12125550100').
    Keeps the digits; 10 digits get the +1 country code, 11 digits starting with
    1 already have it. Anything else is not a valid US number and becomes null.
#}
{% macro normalize_phone(column) -%}
    case
        when length(regexp_replace({{ column }}, '[^0-9]', '')) = 10
            then '+1' || regexp_replace({{ column }}, '[^0-9]', '')
        when length(regexp_replace({{ column }}, '[^0-9]', '')) = 11
            and left(regexp_replace({{ column }}, '[^0-9]', ''), 1) = '1'
            then '+' || regexp_replace({{ column }}, '[^0-9]', '')
    end
{%- endmacro %}


{#
    Q5: 'ck-1001', ' CK-1001', 'CK1001', 'CK-1001 ' -> 'CK-1001' (ERP format).
    Upper case, no spaces, hyphen between the prefix letters and the number.
#}
{% macro normalize_sku(column) -%}
    regexp_replace(upper(trim({{ column }})), '^([A-Z]+)-?([0-9]+)$', '\\1-\\2')
{%- endmacro %}


{#
    Q8: e-commerce timestamps are TIMESTAMP_TZ (UTC). Returns the local
    wall-clock time in the business time zone, without zone (TIMESTAMP_NTZ).
#}
{% macro utc_to_local(column) -%}
    convert_timezone('{{ var("business_timezone") }}', {{ column }})::timestamp_ntz
{%- endmacro %}


{#
    Q8: CRM and ERP timestamps are local wall-clock times without zone.
    Returns the same moment in UTC (TIMESTAMP_NTZ), so all systems can be compared.
    Daylight saving time is handled by Snowflake's time zone database.
#}
{% macro local_to_utc(column) -%}
    convert_timezone('{{ var("business_timezone") }}', 'UTC', {{ column }})
{%- endmacro %}


{# Money: the destination stores NUMBER(38,9); amounts in the sources have 2 decimals.
   The parentheses make the cast apply to the whole expression ('unit_price * quantity'). #}
{% macro to_money(expression) -%}
    ({{ expression }})::number(12, 2)
{%- endmacro %}
