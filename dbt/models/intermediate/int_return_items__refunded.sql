-- Refunded return items with the keys of the original sale (data-model.md, section 4.2).
-- One row per return item whose return is refunded. Returns in progress or
-- rejected do not affect any metric and stay out.
--   refund_amount : as refunded by the e-commerce platform, net of tax
--   returned_cost : quantity returned x unit cost of the original sale
with return_items as (
    select * from {{ ref('stg_ecommerce__return_items') }}
),

returns as (
    select * from {{ ref('stg_ecommerce__returns') }}
),

order_items_enriched as (
    select * from {{ ref('int_order_items__enriched') }}
),

final as (
    select
        return_items.return_item_id,
        return_items.return_id,
        return_items.order_item_id,
        returns.order_id,
        returns.reason_code,
        returns.refunded_at_utc,
        returns.refund_date,
        return_items.quantity_returned,
        return_items.refund_amount,
        order_items_enriched.unit_cost,
        (return_items.quantity_returned * order_items_enriched.unit_cost)::number(12, 2) as returned_cost_amount,
        order_items_enriched.order_date,
        order_items_enriched.order_ts_local,
        order_items_enriched.customer_id,
        order_items_enriched.product_id,
        order_items_enriched.sku,
        order_items_enriched.ship_state_code,
        order_items_enriched.is_recognized_sale,
        order_items_enriched.quantity as quantity_sold,
        order_items_enriched.net_sales_amount as sold_net_sales_amount,
        return_items._loaded_at as return_item_loaded_at,
        returns._loaded_at as return_loaded_at
    from return_items
    inner join returns
        on return_items.return_id = returns.return_id
    inner join order_items_enriched
        on return_items.order_item_id = order_items_enriched.order_item_id
    where returns.return_status = 'refunded'
)

select * from final
