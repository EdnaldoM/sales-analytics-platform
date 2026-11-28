-- Order lines: one row per product line of an order.
-- Q5 SKU normalized to the ERP format; the original value is kept for auditing.
with source as (
    select * from {{ source('ecommerce', 'order_items') }}
),

renamed as (
    select
        order_item_id::number as order_item_id,
        order_id::number as order_id,
        line_number::number as line_number,
        sku as sku_raw,
        {{ normalize_sku('sku') }} as sku,
        quantity::number as quantity,
        {{ to_money('unit_price') }} as unit_price,
        {{ to_money('unit_price * quantity') }} as gross_amount,
        {{ to_money('item_discount_amount') }} as item_discount_amount,
        {{ to_money('tax_amount') }} as tax_amount,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
