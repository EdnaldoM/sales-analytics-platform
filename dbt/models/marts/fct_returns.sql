-- Returns fact: one row per return item of a REFUNDED return (data-model.md, section 4.2).
-- Returns reduce Net Revenue on the refund date (active date key); the order date key
-- allows the cohort view. Customer, product and region are those of the original sale,
-- so a return always lands on the same slice as the sale it reverses.
--
-- Incremental (merge on return_item_id): reprocesses rows whose return item OR return
-- was loaded after the watermark minus the lookback window. A return that becomes
-- refunded changes the return, not the item.
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='return_item_id',
        on_schema_change='append_new_columns'
    )
}}

with return_items_refunded as (
    select * from {{ ref('int_return_items__refunded') }}
),

dim_customer as (
    select * from {{ ref('dim_customer') }}
),

return_items as (
    select
        *,
        greatest(return_item_loaded_at, return_loaded_at) as _loaded_at
    from return_items_refunded
    {% if is_incremental() %}
    where greatest(return_item_loaded_at, return_loaded_at) > (
            select dateadd(day, -{{ var('incremental_lookback_days') }}, max(_loaded_at))
            from {{ this }}
        )
    {% endif %}
),

final as (
    select
        return_items.return_item_id,
        return_items.return_id,
        return_items.order_item_id,
        to_number(to_char(return_items.refund_date, 'YYYYMMDD')) as refund_date_key,
        to_number(to_char(return_items.order_date, 'YYYYMMDD')) as order_date_key,
        coalesce(dim_customer.customer_key, '-1') as customer_key,
        iff(
            return_items.product_id is null,
            '-1',
            {{ dbt_utils.generate_surrogate_key(['return_items.product_id']) }}
        ) as product_key,
        iff(
            return_items.ship_state_code is null,
            '-1',
            {{ dbt_utils.generate_surrogate_key(['return_items.ship_state_code']) }}
        ) as geography_key,
        return_items.reason_code,
        return_items.quantity_returned,
        return_items.refund_amount,
        return_items.returned_cost_amount,
        return_items._loaded_at
    from return_items
    left join dim_customer
        on return_items.customer_id = dim_customer.customer_id
            and return_items.order_ts_local >= dim_customer.valid_from
            and return_items.order_ts_local < dim_customer.valid_to
)

select * from final
