-- ERP product categories: two-level hierarchy (parent_category_id null = top level).
with source as (
    select * from {{ source('erp', 'product_categories') }}
),

renamed as (
    select
        category_id::number as category_id,
        category_code,
        category_name,
        parent_category_id::number as parent_category_id,
        updated_at as updated_at_local,
        _airbyte_extracted_at as _loaded_at
    from source
)

select * from renamed
