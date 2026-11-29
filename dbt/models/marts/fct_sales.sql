-- Sales fact: one row per ORDER ITEM, all order statuses (data-model.md, section 4.1).
-- Revenue rules live in int_order_items__enriched; this model adds the dimension keys.
--
-- Incremental (merge on order_item_id): each run reprocesses the items whose
-- item OR order was loaded by Airbyte after the current watermark minus the
-- lookback window. A cancellation changes the order, not the item, so both load
-- times are checked (late-arriving changes, Q9). Rows re-read by Airbyte on cursor
-- ties are merged again with the same result (ADR-0016).
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='order_item_id',
        on_schema_change='append_new_columns'
    )
}}

with order_items_enriched as (
    select * from {{ ref('int_order_items__enriched') }}
),

dim_customer as (
    select * from {{ ref('dim_customer') }}
),

order_items as (
    select
        *,
        greatest(item_loaded_at, order_loaded_at) as _loaded_at
    from order_items_enriched
    {% if is_incremental() %}
    where greatest(item_loaded_at, order_loaded_at) > (
            select dateadd(day, -{{ var('incremental_lookback_days') }}, max(_loaded_at))
            from {{ this }}
        )
    {% endif %}
),

final as (
    select
        order_items.order_item_id,
        order_items.order_id,
        order_items.order_number,
        to_number(to_char(order_items.order_date, 'YYYYMMDD')) as order_date_key,
        coalesce(dim_customer.customer_key, '-1') as customer_key,
        iff(
            order_items.product_id is null,
            '-1',
            {{ dbt_utils.generate_surrogate_key(['order_items.product_id']) }}
        ) as product_key,
        iff(
            order_items.ship_state_code is null,
            '-1',
            {{ dbt_utils.generate_surrogate_key(['order_items.ship_state_code']) }}
        ) as geography_key,
        order_items.order_status,
        order_items.is_recognized_sale,
        order_items.quantity,
        order_items.unit_price,
        order_items.gross_amount,
        order_items.item_discount_amount,
        order_items.allocated_order_discount_amount,
        order_items.discount_amount,
        order_items.net_sales_amount,
        order_items.tax_amount,
        order_items.unit_cost,
        order_items.cost_amount,
        order_items.order_ts_local,
        order_items._loaded_at
    from order_items
    -- Point-in-time join: the customer version valid when the order was placed
    left join dim_customer
        on order_items.customer_id = dim_customer.customer_id
            and order_items.order_ts_local >= dim_customer.valid_from
            and order_items.order_ts_local < dim_customer.valid_to
)

select * from final
