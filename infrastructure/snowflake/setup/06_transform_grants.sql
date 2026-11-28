-- =============================================================================
-- 06 · Grants for dbt: read RAW, build in ANALYTICS_DEV (dev, CI) and ANALYTICS (prod)
-- Run as: SECURITYADMIN (MANAGE GRANTS: needed for FUTURE grants)
-- Idempotent: safe to run again.
-- Design: docs/governance/data-governance.md (section 3, access matrix)
-- Docs: https://docs.snowflake.com/en/sql-reference/sql/grant-privilege
--
-- Read access to ANALYTICS for TRANSFORMER (dbt --defer in CI) is added in
-- Stage 7; ANALYST grants and masking policies in Stage 5.
-- =============================================================================

USE ROLE SECURITYADMIN;

-- -----------------------------------------------------------------------------
-- Read RAW (both dbt roles). Only the three source schemas: AIRBYTE_INTERNAL
-- stays private to LOADER.
-- "ON ALL TABLES" covers the tables that exist now. "ON FUTURE TABLES" covers
-- tables created later, including tables Airbyte recreates on a refresh.
-- -----------------------------------------------------------------------------
GRANT USAGE ON DATABASE RAW TO ROLE TRANSFORMER;
GRANT USAGE ON DATABASE RAW TO ROLE TRANSFORMER_PROD;

GRANT USAGE ON SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA RAW.CRM       TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA RAW.ERP       TO ROLE TRANSFORMER;
GRANT USAGE ON SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER_PROD;
GRANT USAGE ON SCHEMA RAW.CRM       TO ROLE TRANSFORMER_PROD;
GRANT USAGE ON SCHEMA RAW.ERP       TO ROLE TRANSFORMER_PROD;

GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.CRM       TO ROLE TRANSFORMER;
GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.ERP       TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.CRM       TO ROLE TRANSFORMER;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.ERP       TO ROLE TRANSFORMER;

GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER_PROD;
GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.CRM       TO ROLE TRANSFORMER_PROD;
GRANT SELECT ON ALL TABLES    IN SCHEMA RAW.ERP       TO ROLE TRANSFORMER_PROD;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.ECOMMERCE TO ROLE TRANSFORMER_PROD;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.CRM       TO ROLE TRANSFORMER_PROD;
GRANT SELECT ON FUTURE TABLES IN SCHEMA RAW.ERP       TO ROLE TRANSFORMER_PROD;

-- -----------------------------------------------------------------------------
-- Build targets. CREATE SCHEMA: dbt creates its schemas on the first run and
-- the role that creates a schema owns it (and everything dbt builds inside).
-- -----------------------------------------------------------------------------
GRANT USAGE, CREATE SCHEMA ON DATABASE ANALYTICS_DEV TO ROLE TRANSFORMER;      -- dev and CI
GRANT USAGE, CREATE SCHEMA ON DATABASE ANALYTICS     TO ROLE TRANSFORMER_PROD; -- production only

SHOW GRANTS TO ROLE TRANSFORMER;

-- -----------------------------------------------------------------------------
-- Developer access: done once per developer, NOT part of the script run.
-- Steps in infrastructure/snowflake/README.md ("Developer access for dbt").
-- Replace <your_user> with the exact result of SELECT CURRENT_USER(); and keep
-- the double quotes: users created at sign-up may have a lowercase name, and an
-- unquoted name is read as uppercase ("user does not exist").
-- Do not save your user name or key in this file.
-- -----------------------------------------------------------------------------
-- USE ROLE SECURITYADMIN;
-- GRANT ROLE TRANSFORMER TO USER "<your_user>";
-- USE ROLE ACCOUNTADMIN;
-- ALTER USER "<your_user>" SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';
