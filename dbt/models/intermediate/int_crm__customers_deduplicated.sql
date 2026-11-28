-- CRM survivorship (Q3, Q11): one row per CRM record, mapped to its survivor.
-- Records that share the same normalized primary email are the same person.
-- Survivor = active and not deleted first, then the most recent update, then
-- the lowest id (deterministic tie-break). Records without a primary email are
-- their own survivor.
with crm_customers as (
    select * from {{ ref('stg_crm__customers') }}
),

crm_customer_contacts as (
    select * from {{ ref('stg_crm__customer_contacts') }}
),

primary_emails as (
    select
        crm_customer_id,
        contact_value as primary_email
    from crm_customer_contacts
    where contact_type = 'email'
        and is_primary
),

customers_with_email as (
    select
        crm_customers.*,
        primary_emails.primary_email,
        coalesce(primary_emails.primary_email, crm_customers.crm_customer_id) as person_key
    from crm_customers
    left join primary_emails
        on crm_customers.crm_customer_id = primary_emails.crm_customer_id
),

ranked as (
    select
        *,
        first_value(crm_customer_id) over (
            partition by person_key
            order by
                (crm_status = 'active' and not is_deleted) desc,
                updated_at_utc desc,
                crm_customer_id
        ) as survivor_crm_customer_id,
        count(*) over (partition by person_key) as records_per_person
    from customers_with_email
),

final as (
    select
        crm_customer_id,
        survivor_crm_customer_id,
        crm_customer_id = survivor_crm_customer_id as is_survivor,
        records_per_person > 1 as is_duplicated,
        primary_email,
        full_name,
        customer_segment,
        crm_status,
        is_deleted,
        updated_at_utc
    from ranked
)

select * from final
