-- DQ-01: the coupon shares of an order add up exactly to the order coupon (to the cent).
-- Returns the orders where they do not.
with order_items_enriched as (
    select * from {{ ref('int_order_items__enriched') }}
),

orders as (
    select * from {{ ref('stg_ecommerce__orders') }}
),

allocated as (
    select
        order_id,
        sum(allocated_order_discount_amount) as allocated_amount
    from order_items_enriched
    group by order_id
)

select
    orders.order_id,
    orders.order_discount_amount,
    allocated.allocated_amount
from orders
inner join allocated
    on orders.order_id = allocated.order_id
where orders.order_discount_amount <> allocated.allocated_amount
