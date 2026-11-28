-- fct_sales: the unknown customer (-1) is used exactly for guest checkout.
-- An account order with -1 would mean the point-in-time join found no version.
with fct_sales as (
    select * from {{ ref('fct_sales') }}
),

orders as (
    select * from {{ ref('stg_ecommerce__orders') }}
)

select
    fct_sales.order_item_id,
    fct_sales.customer_key,
    orders.is_guest_order
from fct_sales
inner join orders
    on fct_sales.order_id = orders.order_id
where (fct_sales.customer_key = '-1') <> orders.is_guest_order
