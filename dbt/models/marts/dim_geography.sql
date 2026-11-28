-- Geography dimension: one row per US state (+ DC), plus the unknown member (-1)
-- for orders whose shipping state is missing or invalid (Q12).
with us_states as (
    select * from {{ ref('us_states') }}
),

states as (
    select
        {{ dbt_utils.generate_surrogate_key(['state_code']) }} as geography_key,
        state_code,
        state_name,
        census_division,
        census_region
    from us_states
),

unknown_member as (
    select
        '-1' as geography_key,
        null as state_code,
        'Unknown' as state_name,
        'Unknown' as census_division,
        'Unknown' as census_region
),

final as (
    select * from states
    union all
    select * from unknown_member
)

select * from final
