-- Order headers: one row per order, all statuses.
-- Q8 UTC -> business local time · Q12 ship_state mapped to a state code (null if invalid).
with source as (
    select * from {{ source('ecommerce', 'orders') }}
),

us_states as (
    select * from {{ ref('us_states') }}
),

renamed as (
    select
        order_id::number as order_id,
        order_number,
        customer_id::number as customer_id,
        {{ normalize_email('guest_email') }} as guest_email,
        customer_id is null as is_guest_order,
        order_status,
        convert_timezone('UTC', order_ts)::timestamp_ntz as order_ts_utc,
        {{ utc_to_local('order_ts') }} as order_ts_local,
        {{ utc_to_local('order_ts') }}::date as order_date,
        nullif(trim(coupon_code), '') as coupon_code,
        {{ to_money('order_discount_amount') }} as order_discount_amount,
        {{ to_money('shipping_amount') }} as shipping_amount,
        ship_city,
        ship_state as ship_state_raw,
        upper(trim(ship_state)) as ship_state_upper,
        nullif(trim(ship_postal_code), '') as ship_postal_code,
        convert_timezone('UTC', cancelled_at)::timestamp_ntz as cancelled_at_utc,
        convert_timezone('UTC', created_at)::timestamp_ntz as created_at_utc,
        convert_timezone('UTC', updated_at)::timestamp_ntz as updated_at_utc,
        _airbyte_extracted_at as _loaded_at
    from source
),

-- Q12: the state arrives as a code ('CA', 'Ca', 'ca') or a name ('California',
-- 'california'). Both are matched against the reference seed; anything else
-- ('XX', 'N/A', 'Unknown', '--') stays null and becomes the unknown region.
final as (
    select
        renamed.* exclude (ship_state_upper),
        us_states.state_code as ship_state_code
    from renamed
    left join us_states
        on renamed.ship_state_upper in (us_states.state_code, upper(us_states.state_name))
)

select * from final
