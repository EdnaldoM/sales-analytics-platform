-- E-commerce customer accounts: one row per account.
-- Q1 email normalized · Q4 phone to E.164 · Q2 empty CRM reference kept as null.
with source as (
    select * from {{ source('ecommerce', 'customers') }}
),

renamed as (
    select
        customer_id::number as customer_id,
        {{ normalize_email('email') }} as email,
        trim(first_name) as first_name,
        trim(last_name) as last_name,
        {{ normalize_phone('phone') }} as phone_e164,
        nullif(trim(crm_customer_ref), '') as crm_customer_ref,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
