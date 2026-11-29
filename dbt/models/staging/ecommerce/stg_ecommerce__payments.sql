-- Payments: one row per payment attempt (provider transaction).
-- Q7 webhook retries: the provider sends the same transaction again within
-- seconds, creating a second row with a new payment_id. Only the first row of
-- each provider_transaction_id is kept.
with source as (
    select * from {{ source('ecommerce', 'payments') }}
),

renamed as (
    select
        payment_id::number as payment_id,
        order_id::number as order_id,
        attempt_number::number as attempt_number,
        payment_method,
        payment_status,
        {{ to_money('amount') }} as amount,
        provider_transaction_id,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
            partition by provider_transaction_id
            order by created_at_utc, payment_id
        ) = 1
)

select * from deduplicated
