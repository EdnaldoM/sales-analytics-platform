-- E-commerce account -> CRM customer (data-model.md, section 5.1). One row per account.
-- 1. crm_ref: the account's CRM reference exists (mapped to its survivor, Q3)
-- 2. email: otherwise, the normalized login email equals a CRM primary email (Q1, Q2)
-- 3. unmatched: no CRM customer
-- Type 1: when an account is matched later, the current mapping applies.
with ecommerce_customers as (
    select * from {{ ref('stg_ecommerce__customers') }}
),

crm_customers_deduplicated as (
    select * from {{ ref('int_crm__customers_deduplicated') }}
),

survivor_emails as (
    select
        primary_email,
        survivor_crm_customer_id
    from crm_customers_deduplicated
    where is_survivor
        and primary_email is not null
),

matched as (
    select
        ecommerce_customers.customer_id,
        ecommerce_customers.crm_customer_ref,
        crm_customers_deduplicated.survivor_crm_customer_id as crm_id_by_ref,
        survivor_emails.survivor_crm_customer_id as crm_id_by_email
    from ecommerce_customers
    left join crm_customers_deduplicated
        on ecommerce_customers.crm_customer_ref = crm_customers_deduplicated.crm_customer_id
    left join survivor_emails
        on ecommerce_customers.email = survivor_emails.primary_email
),

final as (
    select
        customer_id,
        crm_customer_ref,
        coalesce(crm_id_by_ref, crm_id_by_email) as crm_customer_id,
        case
            when crm_id_by_ref is not null then 'crm_ref'
            when crm_id_by_email is not null then 'email'
            else 'unmatched'
        end as crm_match_method
    from matched
)

select * from final
