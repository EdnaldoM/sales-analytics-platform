-- dim_customer: the versions of an account cover time without overlaps or gaps,
-- so a sale always finds exactly one version. Returns versions that do not
-- start where the previous one ended.
with dim_customer as (
    select * from {{ ref('dim_customer') }}
),

ordered_versions as (
    select
        customer_id,
        valid_from,
        valid_to,
        lag(valid_to) over (partition by customer_id order by valid_from) as previous_valid_to
    from dim_customer
    where customer_key <> '-1'
)

select *
from ordered_versions
where previous_valid_to is not null
    and previous_valid_to <> valid_from
