-- ERP product categories: two-level hierarchy (parent_category_id null = top level).
with source as (
    select * from {{ source('erp', 'product_categories') }}
),

renamed as (
    select
        src.category_id::number as category_id,
        src.category_code,
        src.category_name,
        src.parent_category_id::number as parent_category_id,
        src.updated_at as updated_at_local,
        src._airbyte_extracted_at as _loaded_at
    from source as src
)

select * from renamed
