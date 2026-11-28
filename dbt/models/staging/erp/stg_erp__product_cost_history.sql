-- ERP unit cost history: one row per product and validity period.
-- A cost applies from valid_from (inclusive) to valid_to (exclusive);
-- valid_to null = current cost.
with source as (
    select * from {{ source('erp', 'product_cost_history') }}
),

renamed as (
    select
        cost_id::number as cost_id,
        product_id::number as product_id,
        unit_cost::number(10, 2) as unit_cost,
        valid_from,
        valid_to,
        valid_to is null as is_current,
        updated_at as updated_at_local,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
