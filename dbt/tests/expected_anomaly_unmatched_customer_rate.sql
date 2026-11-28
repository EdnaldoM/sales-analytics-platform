-- Expected anomaly (warn): e-commerce accounts without a CRM match stay below 35%.
-- A higher rate means identity resolution or the CRM reference (Q2) degraded.
with identity_resolved as (
    select * from {{ ref('int_customers__identity_resolved') }}
),

rate as (
    select count_if(crm_match_method = 'unmatched') / count(*) as unmatched_rate
    from identity_resolved
)

select *
from rate
where unmatched_rate >= 0.35
