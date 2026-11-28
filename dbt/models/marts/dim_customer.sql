-- Customer dimension: one row per VERSION of an e-commerce account (data-model.md, section 5).
--   Type 2 on customer_segment: a new version when the CRM segment of the matched
--   (survivor) CRM customer changes, taken from the snapshot snap_crm__customers.
--   Type 1 on everything else (name, email, phone, match method): current values.
--   valid_from / valid_to are local business time, like order_ts_local in the facts:
--   a sale belongs to the version where valid_from <= order_ts_local < valid_to.
--   The first version starts in 1900 (no history before the first snapshot run) and
--   the current version ends in 9999. Guests use the unknown member (-1) in the facts.
with ecommerce_customers as (
    select * from {{ ref('stg_ecommerce__customers') }}
),

identity_resolved as (
    select * from {{ ref('int_customers__identity_resolved') }}
),

crm_snapshot as (
    select * from {{ ref('snap_crm__customers') }}
),

-- Snapshot versions of every CRM customer. Several versions can have the same
-- segment (another column changed): consecutive versions with the same segment
-- are merged, so a new dimension version means a new segment.
segment_versions as (
    select
        crm_customer_id,
        segment as customer_segment,
        dbt_valid_from,
        dbt_valid_to,
        iff(
            segment = lag(segment) over (partition by crm_customer_id order by dbt_valid_from),
            0,
            1
        ) as is_segment_change
    from crm_snapshot
),

segment_islands as (
    select
        *,
        sum(is_segment_change) over (
            partition by crm_customer_id
            order by dbt_valid_from
            rows between unbounded preceding and current row
        ) as segment_version
    from segment_versions
),

segment_history as (
    select
        crm_customer_id,
        customer_segment,
        segment_version,
        min(dbt_valid_from) as valid_from,
        max(dbt_valid_to) as valid_to
    from segment_islands
    group by crm_customer_id, customer_segment, segment_version
),

matched_versions as (
    select
        identity_resolved.customer_id,
        identity_resolved.crm_customer_id,
        identity_resolved.crm_match_method,
        segment_history.customer_segment,
        iff(
            segment_history.segment_version = 1,
            '1900-01-01'::timestamp_ntz,
            segment_history.valid_from
        ) as valid_from,
        segment_history.valid_to
    from identity_resolved
    inner join segment_history
        on identity_resolved.crm_customer_id = segment_history.crm_customer_id
),

unmatched_versions as (
    select
        customer_id,
        crm_customer_id,
        crm_match_method,
        'unknown' as customer_segment,
        '1900-01-01'::timestamp_ntz as valid_from,
        '9999-12-31'::timestamp_ntz as valid_to
    from identity_resolved
    where crm_customer_id is null
),

versions as (
    select * from matched_versions
    union all
    select * from unmatched_versions
),

final as (
    select
        {{ dbt_utils.generate_surrogate_key(['versions.customer_id', 'versions.valid_from']) }} as customer_key,
        versions.customer_id,
        versions.crm_customer_id,
        ecommerce_customers.first_name,
        ecommerce_customers.last_name,
        ecommerce_customers.email,
        ecommerce_customers.phone_e164 as phone,
        versions.customer_segment,
        versions.crm_match_method,
        versions.valid_from,
        versions.valid_to,
        versions.valid_to = '9999-12-31'::timestamp_ntz as is_current
    from versions
    inner join ecommerce_customers
        on versions.customer_id = ecommerce_customers.customer_id

    union all

    -- Unknown member: guest checkout (orders without an account)
    select
        '-1' as customer_key,
        null as customer_id,
        null as crm_customer_id,
        'Guest' as first_name,
        'Guest' as last_name,
        null as email,
        null as phone,
        'guest' as customer_segment,
        'guest' as crm_match_method,
        '1900-01-01'::timestamp_ntz as valid_from,
        '9999-12-31'::timestamp_ntz as valid_to,
        true as is_current
)

select * from final
