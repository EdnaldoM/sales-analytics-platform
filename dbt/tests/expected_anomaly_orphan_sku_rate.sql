-- Expected anomaly (warn): order items whose SKU does not exist in the ERP (Q6)
-- stay below 0.5%. They are handled by design (unknown product), but a higher
-- rate means a catalog or integration problem.
with fct_sales as (
    select * from {{ ref('fct_sales') }}
),

rate as (
    select count_if(product_key = '-1') / count(*) as orphan_sku_rate
    from fct_sales
)

select *
from rate
where orphan_sku_rate >= 0.005
