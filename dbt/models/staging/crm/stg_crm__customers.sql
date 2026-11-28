-- CRM customers: one row per CRM record, including duplicates (Q3, resolved in
-- int_crm__customers_deduplicated) and soft-deleted records (Q11, flagged here).
-- Q8: the CRM stores local time without zone; UTC is derived for comparisons.
with source as (
    select * from {{ source('crm', 'customers') }}
),

renamed as (
    select
        crm_customer_id,
        trim(full_name) as full_name,
        segment as customer_segment,
        status as crm_status,
        is_deleted,
        created_at as created_at_local,
        {{ local_to_utc('created_at') }} as created_at_utc,
        updated_at as updated_at_local,
        {{ local_to_utc('updated_at') }} as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
