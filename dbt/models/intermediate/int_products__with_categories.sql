-- Products with their category flattened into two levels (top category and subcategory).
-- One row per ERP product.
with products as (
    select * from {{ ref('stg_erp__products') }}
),

product_categories as (
    select * from {{ ref('stg_erp__product_categories') }}
),

parent_categories as (
    select * from {{ ref('stg_erp__product_categories') }}
),

final as (
    select
        products.product_id,
        products.sku,
        products.product_name,
        products.brand,
        products.list_price,
        products.is_active,
        products.category_id,
        product_categories.category_name as subcategory_name,
        coalesce(parent_categories.category_name, product_categories.category_name) as category_name
    from products
    left join product_categories
        on products.category_id = product_categories.category_id
    left join parent_categories
        on product_categories.parent_category_id = parent_categories.category_id
)

select * from final
