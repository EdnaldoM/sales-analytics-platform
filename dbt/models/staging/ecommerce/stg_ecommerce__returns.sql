-- Return requests: one row per return, all statuses.
-- Refund date in business local time: returns reduce revenue on this date (ADR-0004).
with source as (
    select * from {{ source('ecommerce', 'returns') }}
),

renamed as (
    select
        return_id::number as return_id,
        order_id::number as order_id,
        return_status,
        reason_code,
        convert_timezone('UTC', requested_at)::timestamp_ntz as requested_at_utc,
        convert_timezone('UTC', refunded_at)::timestamp_ntz as refunded_at_utc,
        {{ utc_to_local('refunded_at') }}::date as refund_date,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
