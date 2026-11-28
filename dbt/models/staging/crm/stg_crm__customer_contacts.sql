-- CRM contacts: one row per email or phone of a CRM customer.
-- Q1 emails normalized · Q4 phones to E.164, in one column per contact type.
with source as (
    select * from {{ source('crm', 'customer_contacts') }}
),

renamed as (
    select
        contact_id::number as contact_id,
        crm_customer_id,
        contact_type,
        case contact_type
            when 'email' then {{ normalize_email('contact_value') }}
            when 'phone' then {{ normalize_phone('contact_value') }}
        end as contact_value,
        is_primary,
        created_at as created_at_local,
        updated_at as updated_at_local,
        {{ local_to_utc('updated_at') }} as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
