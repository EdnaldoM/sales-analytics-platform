-- DQ-05: for recognized orders, the captured payments equal net sales + tax + shipping
-- (tolerance: 1 cent). Webhook duplicates (Q7) are already removed in staging;
-- without that, ~0.5% of the orders would be charged twice here.
with orders as (
    select * from {{ ref('stg_ecommerce__orders') }}
),

order_items_enriched as (
    select * from {{ ref('int_order_items__enriched') }}
),

payments as (
    select * from {{ ref('stg_ecommerce__payments') }}
),

amount_due as (
    select
        order_id,
        sum(net_sales_amount + tax_amount) as items_amount
    from order_items_enriched
    where is_recognized_sale
    group by order_id
),

amount_captured as (
    select
        order_id,
        sum(amount) as captured_amount
    from payments
    where payment_status = 'captured'
    group by order_id
)

select
    orders.order_id,
    amount_due.items_amount + orders.shipping_amount as due_amount,
    amount_captured.captured_amount
from amount_due
inner join orders
    on amount_due.order_id = orders.order_id
left join amount_captured
    on amount_due.order_id = amount_captured.order_id
where abs(coalesce(amount_captured.captured_amount, 0) - (amount_due.items_amount + orders.shipping_amount)) > 0.01
