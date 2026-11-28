-- Returned products: one row per order item in a return.
-- refund_amount is net of tax (docs/business/metrics-definition.md, section 3.4).
with source as (
    select * from {{ source('ecommerce', 'return_items') }}
),

renamed as (
    select
        return_item_id::number as return_item_id,
        return_id::number as return_id,
        order_item_id::number as order_item_id,
        quantity_returned::number as quantity_returned,
        {{ to_money('refund_amount') }} as refund_amount,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
