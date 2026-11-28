-- ERP products: one row per product. The ERP SKU is the canonical format.
-- Q10: brand may be missing (kept null here; the dimension shows 'Unknown').
with source as (
    select * from {{ source('erp', 'products') }}
),

renamed as (
    select
        product_id::number as product_id,
        upper(trim(sku)) as sku,
        product_name,
        category_id::number as category_id,
        nullif(trim(brand), '') as brand,
        list_price::number(10, 2) as list_price,
        is_active,
        created_at as created_at_local,
        updated_at as updated_at_local,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
