-- DQ-02: the total quantity returned per order item, across all its returns
-- (rejected returns excluded), never exceeds the quantity sold.
with return_items as (
    select * from {{ ref('stg_ecommerce__return_items') }}
),

returns as (
    select * from {{ ref('stg_ecommerce__returns') }}
),

order_items as (
    select * from {{ ref('stg_ecommerce__order_items') }}
),

returned as (
    select
        return_items.order_item_id,
        sum(return_items.quantity_returned) as quantity_returned
    from return_items
    inner join returns
        on return_items.return_id = returns.return_id
    where returns.return_status <> 'rejected'
    group by return_items.order_item_id
)

select
    order_items.order_item_id,
    order_items.quantity,
    returned.quantity_returned
from returned
inner join order_items
    on returned.order_item_id = order_items.order_item_id
where returned.quantity_returned > order_items.quantity
