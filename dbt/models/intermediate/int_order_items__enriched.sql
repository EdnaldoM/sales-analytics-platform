-- Order items with every value fct_sales needs (metrics-definition.md, sections 2, 3 and 5).
-- One row per order item, all order statuses.
--   coupon allocation  : order coupon split by item base value, rounded to cents,
--                        residual to the largest base (first by line number on ties)
--   recognition        : paid, shipped, delivered
--   product and cost   : ERP product by normalized SKU (null for orphan SKUs, Q6) and
--                        the unit cost valid at the local order date
with order_items as (
    select * from {{ ref('stg_ecommerce__order_items') }}
),

orders as (
    select * from {{ ref('stg_ecommerce__orders') }}
),

products as (
    select * from {{ ref('stg_erp__products') }}
),

product_cost_history as (
    select * from {{ ref('stg_erp__product_cost_history') }}
),

items_with_orders as (
    select
        order_items.order_item_id,
        order_items.order_id,
        order_items.line_number,
        order_items.sku,
        order_items.quantity,
        order_items.unit_price,
        order_items.gross_amount,
        order_items.item_discount_amount,
        order_items.tax_amount,
        order_items.gross_amount - order_items.item_discount_amount as item_base_amount,
        orders.order_number,
        orders.order_status,
        orders.order_ts_local,
        orders.order_date,
        orders.customer_id,
        orders.ship_state_code,
        orders.order_discount_amount,
        order_items._loaded_at as item_loaded_at,
        orders._loaded_at as order_loaded_at
    from order_items
    inner join orders
        on order_items.order_id = orders.order_id
),

-- Proportional shares, rounded half up to cents (Snowflake round() rounds half away
-- from zero, the same as half up for positive amounts). The ratio is computed
-- with 12 decimals before rounding, so no precision is lost in the division.
coupon_shares as (
    select
        *,
        sum(item_base_amount) over (partition by order_id) as order_base_amount,
        iff(
            order_discount_amount = 0 or order_base_amount = 0,
            0,
            round(
                order_discount_amount::number(38, 12) * item_base_amount
                / order_base_amount,
                2
            )
        ) as rounded_share_amount,
        row_number() over (
            partition by order_id
            order by item_base_amount desc, line_number
        ) = 1 as is_largest_base
    from items_with_orders
),

coupon_allocation as (
    select
        *,
        rounded_share_amount + iff(
            is_largest_base,
            order_discount_amount - sum(rounded_share_amount) over (partition by order_id),
            0
        ) as allocated_order_discount_amount
    from coupon_shares
),

final as (
    select
        coupon_allocation.order_item_id,
        coupon_allocation.order_id,
        coupon_allocation.order_number,
        coupon_allocation.line_number,
        coupon_allocation.customer_id,
        coupon_allocation.order_status,
        coupon_allocation.order_status in ('paid', 'shipped', 'delivered') as is_recognized_sale,
        coupon_allocation.order_ts_local,
        coupon_allocation.order_date,
        coupon_allocation.ship_state_code,
        coupon_allocation.sku,
        products.product_id,
        coupon_allocation.quantity,
        coupon_allocation.unit_price,
        coupon_allocation.gross_amount,
        coupon_allocation.item_discount_amount,
        coupon_allocation.allocated_order_discount_amount::number(12, 2) as allocated_order_discount_amount,
        (coupon_allocation.item_discount_amount + coupon_allocation.allocated_order_discount_amount)::number(12, 2)
            as discount_amount,
        (
            coupon_allocation.gross_amount
            - coupon_allocation.item_discount_amount
            - coupon_allocation.allocated_order_discount_amount
        )::number(12, 2) as net_sales_amount,
        coupon_allocation.tax_amount,
        product_cost_history.unit_cost,
        (coupon_allocation.quantity * product_cost_history.unit_cost)::number(12, 2) as cost_amount,
        coupon_allocation.item_loaded_at,
        coupon_allocation.order_loaded_at
    from coupon_allocation
    left join products
        on coupon_allocation.sku = products.sku
    left join product_cost_history
        on products.product_id = product_cost_history.product_id
            and coupon_allocation.order_date >= product_cost_history.valid_from
            and (
                coupon_allocation.order_date < product_cost_history.valid_to
                or product_cost_history.valid_to is null
            )
)

select * from final
