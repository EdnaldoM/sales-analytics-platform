-- Calendar dimension: one row per day between the calendar_start and calendar_end vars.
-- Readable integer key (20260115), the usual convention for date dimensions.
with date_spine as (
    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="'" ~ var('calendar_start') ~ "'::date",
        end_date="dateadd(day, 1, '" ~ var('calendar_end') ~ "'::date)"
    ) }}
),

final as (
    select
        to_number(to_char(date_day, 'YYYYMMDD')) as date_key,
        date_day::date as date,
        year(date_day) as year,
        quarter(date_day) as quarter,
        month(date_day) as month,
        to_char(date_day, 'MMMM') as month_name,
        to_char(date_day, 'YYYY-MM') as year_month,
        weekiso(date_day) as iso_week,
        dayofweekiso(date_day) as day_of_week,
        dayname(date_day) as day_name,
        dayofweekiso(date_day) in (6, 7) as is_weekend
    from date_spine
)

select * from final
