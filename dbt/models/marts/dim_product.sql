-- Product dimension (Type 1): one row per ERP product, current attributes, plus the
-- unknown member (-1) for SKUs that do not exist in the ERP (Q6).
with products_with_categories as (
    select * from {{ ref('int_products__with_categories') }}
),

products as (
    select
        {{ dbt_utils.generate_surrogate_key(['product_id']) }} as product_key,
        product_id,
        sku,
        product_name,
        coalesce(brand, 'Unknown') as brand,
        category_name,
        parent_category_name,
        list_price,
        is_active
    from products_with_categories
),

unknown_member as (
    select
        '-1' as product_key,
        null as product_id,
        null as sku,
        'Unknown product' as product_name,
        'Unknown' as brand,
        'Unknown' as category_name,
        'Unknown' as parent_category_name,
        null as list_price,
        null as is_active
),

final as (
    select * from products
    union all
    select * from unknown_member
)

select * from final
