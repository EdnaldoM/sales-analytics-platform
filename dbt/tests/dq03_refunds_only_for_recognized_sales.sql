-- DQ-03: refunds exist only for items of recognized sales.
-- A cancelled (or unpaid) order can never be refunded as a return.
with fct_returns as (
    select * from {{ ref('fct_returns') }}
),

fct_sales as (
    select * from {{ ref('fct_sales') }}
)

select
    fct_returns.return_item_id,
    fct_sales.order_item_id,
    fct_sales.order_status
from fct_returns
inner join fct_sales
    on fct_returns.order_item_id = fct_sales.order_item_id
where not fct_sales.is_recognized_sale
