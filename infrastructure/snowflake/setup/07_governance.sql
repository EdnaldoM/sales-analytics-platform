-- =============================================================================
-- 07 · Governance: production schemas, analyst access, PII masking
-- Run as: the roles named in each part (USE ROLE); your user needs ACCOUNTADMIN.
-- Idempotent: safe to run again.
-- Design: docs/governance/data-governance.md (sections 3 and 4) · ADR-0018
-- Docs: https://docs.snowflake.com/en/user-guide/tag-based-masking-policies
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Part 1 · Production schemas (SYSADMIN)
-- Created here, not by dbt, so that schema-level FUTURE grants exist before the
-- first production build. Owner: TRANSFORMER_PROD, the only role that builds prod.
-- -----------------------------------------------------------------------------
USE ROLE SYSADMIN;

CREATE SCHEMA IF NOT EXISTS ANALYTICS.STAGING      COMMENT = 'Silver: staging views and seeds (dbt prod)';
CREATE SCHEMA IF NOT EXISTS ANALYTICS.INTERMEDIATE COMMENT = 'Silver: business logic shared by marts (dbt prod)';
CREATE SCHEMA IF NOT EXISTS ANALYTICS.SNAPSHOTS    COMMENT = 'Silver: source history, SCD2 (dbt prod)';
CREATE SCHEMA IF NOT EXISTS ANALYTICS.MARTS        COMMENT = 'Gold: star schema for analysts and Power BI (dbt prod)';

GRANT OWNERSHIP ON SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER_PROD COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER_PROD COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA ANALYTICS.SNAPSHOTS    TO ROLE TRANSFORMER_PROD COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER_PROD COPY CURRENT GRANTS;

-- -----------------------------------------------------------------------------
-- Part 2 · Read access to production (SECURITYADMIN: FUTURE grants need MANAGE GRANTS)
-- Access is governed here, not in dbt: editing a model cannot grant access (ADR-0018).
-- dbt recreates tables on every build; FUTURE grants apply to every new object.
-- -----------------------------------------------------------------------------
USE ROLE SECURITYADMIN;

-- ANALYST: Gold only (ANALYTICS.MARTS). No grant on RAW, STAGING, INTERMEDIATE, SNAPSHOTS.
GRANT USAGE ON DATABASE ANALYTICS TO ROLE ANALYST;
GRANT USAGE ON SCHEMA ANALYTICS.MARTS TO ROLE ANALYST;
GRANT SELECT ON ALL TABLES    IN SCHEMA ANALYTICS.MARTS TO ROLE ANALYST;
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS.MARTS TO ROLE ANALYST;
GRANT SELECT ON ALL VIEWS     IN SCHEMA ANALYTICS.MARTS TO ROLE ANALYST;
GRANT SELECT ON FUTURE VIEWS  IN SCHEMA ANALYTICS.MARTS TO ROLE ANALYST;

-- TRANSFORMER (developers, CI): reads production, for comparisons and dbt --defer (Stage 7).
GRANT USAGE ON DATABASE ANALYTICS TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA ANALYTICS.SNAPSHOTS    TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER;
GRANT SELECT ON ALL VIEWS     IN SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE VIEWS  IN SCHEMA ANALYTICS.STAGING      TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER;
GRANT SELECT ON ALL VIEWS     IN SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE VIEWS  IN SCHEMA ANALYTICS.INTERMEDIATE TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA ANALYTICS.SNAPSHOTS    TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS.SNAPSHOTS    TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER;
GRANT SELECT ON ALL VIEWS     IN SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE VIEWS  IN SCHEMA ANALYTICS.MARTS        TO ROLE TRANSFORMER;

-- -----------------------------------------------------------------------------
-- Part 3 · PII masking, tag-based (ACCOUNTADMIN: APPLY MASKING POLICY on the account)
--   tag GOVERNANCE.TAGS.PII ('email' | 'phone')  ──►  policy PII_STRING_MASK
-- dbt only TAGS the PII columns (column meta `pii` in the model YAML); the
-- policy attached to the tag masks every tagged column at query time.
-- -----------------------------------------------------------------------------
USE ROLE ACCOUNTADMIN;

CREATE DATABASE IF NOT EXISTS GOVERNANCE COMMENT = 'Data governance objects: tags and policies';
CREATE SCHEMA IF NOT EXISTS GOVERNANCE.TAGS     COMMENT = 'Classification tags';
CREATE SCHEMA IF NOT EXISTS GOVERNANCE.POLICIES COMMENT = 'Masking policies';

CREATE TAG IF NOT EXISTS GOVERNANCE.TAGS.PII
    ALLOWED_VALUES 'email', 'phone'
    COMMENT = 'Personal data (data-governance.md, section 4). Masked for analysts.';

-- Created once, then its body is (re)applied with ALTER, so the policy can stay
-- attached to the tag while it changes (a policy attached to a tag cannot be dropped).
CREATE MASKING POLICY IF NOT EXISTS GOVERNANCE.POLICIES.PII_STRING_MASK
    AS (val STRING) RETURNS STRING -> val
    COMMENT = 'Partial masking of PII for everyone outside the data team';

-- IS_ROLE_IN_SESSION respects the role hierarchy and the secondary roles of the
-- session (a user who also holds TRANSFORMER sees clear values: test with
-- USE SECONDARY ROLES NONE).
ALTER MASKING POLICY GOVERNANCE.POLICIES.PII_STRING_MASK SET BODY ->
    CASE
        WHEN IS_ROLE_IN_SESSION('TRANSFORMER') OR IS_ROLE_IN_SESSION('TRANSFORMER_PROD')
            THEN val                                                          -- data team: clear
        WHEN SYSTEM$GET_TAG_ON_CURRENT_COLUMN('GOVERNANCE.TAGS.PII') = 'email'
            THEN REGEXP_REPLACE(val, '^[^@]+', '*****')                       -- *****@example.com
        WHEN SYSTEM$GET_TAG_ON_CURRENT_COLUMN('GOVERNANCE.TAGS.PII') = 'phone'
            THEN '***-***-' || RIGHT(val, 4)                                  -- ***-***-0100
        ELSE '*****'                                                          -- unknown PII type
    END;

-- FORCE: replaces a policy already set on the tag in one statement (safe to rerun).
ALTER TAG GOVERNANCE.TAGS.PII SET MASKING POLICY GOVERNANCE.POLICIES.PII_STRING_MASK FORCE;

-- dbt roles tag the columns of the tables they own (APPLY on the tag).
GRANT USAGE ON DATABASE GOVERNANCE TO ROLE TRANSFORMER;
GRANT USAGE ON DATABASE GOVERNANCE TO ROLE TRANSFORMER_PROD;
GRANT USAGE ON SCHEMA GOVERNANCE.TAGS TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA GOVERNANCE.TAGS TO ROLE TRANSFORMER_PROD;
GRANT APPLY ON TAG GOVERNANCE.TAGS.PII TO ROLE TRANSFORMER;
GRANT APPLY ON TAG GOVERNANCE.TAGS.PII TO ROLE TRANSFORMER_PROD;

SHOW GRANTS TO ROLE ANALYST;
