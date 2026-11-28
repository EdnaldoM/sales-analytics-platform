-- DQ-06: Gross Revenue in Gold equals the source order items total for recognized
-- orders, computed directly from staging (no shared logic with the Gold models).
-- Returns one row if they differ.
with fct_sales as (
    select * from {{ ref('fct_sales') }}
),

order_items as (
    select * from {{ ref('stg_ecommerce__order_items') }}
),

orders as (
    select * from {{ ref('stg_ecommerce__orders') }}
),

gold as (
    select sum(gross_amount) as gross_revenue
    from fct_sales
    where is_recognized_sale
),

source as (
    select sum(order_items.unit_price * order_items.quantity) as gross_revenue
    from order_items
    inner join orders
        on order_items.order_id = orders.order_id
    where orders.order_status in ('paid', 'shipped', 'delivered')
)

select
    gold.gross_revenue as gold_gross_revenue,
    source.gross_revenue as source_gross_revenue
from gold
cross join source
where gold.gross_revenue <> source.gross_revenue
