-- =============================================================================
-- 05 · Service users
-- Run as: USERADMIN
-- Idempotent: safe to run again.
-- Design: docs/governance/data-governance.md (section 2.1)
-- Docs: https://docs.snowflake.com/en/user-guide/key-pair-auth
--
-- TYPE = SERVICE: a user for programs. It cannot log in with a password or use
-- the web interface; it authenticates with a key pair. The private key stays on
-- the machine that runs the program; Snowflake stores only the public key.
--
-- DBT_PROD_SVC: Stage 5 (first production build). DBT_CI_SVC: Stage 7 (GitHub Actions).
-- ANALYST_DEMO: Stage 8 (Power BI Desktop, PERSON with key pair).
-- =============================================================================

USE ROLE USERADMIN;

CREATE USER IF NOT EXISTS AIRBYTE_SVC TYPE = SERVICE;

ALTER USER AIRBYTE_SVC SET
    TYPE = SERVICE
    DEFAULT_ROLE = LOADER
    DEFAULT_WAREHOUSE = INGEST_WH
    COMMENT = 'Airbyte Snowflake destination';

GRANT ROLE LOADER TO USER AIRBYTE_SVC;

CREATE USER IF NOT EXISTS DBT_PROD_SVC TYPE = SERVICE;

ALTER USER DBT_PROD_SVC SET
    TYPE = SERVICE
    DEFAULT_ROLE = TRANSFORMER_PROD
    DEFAULT_WAREHOUSE = TRANSFORM_WH
    COMMENT = 'dbt production builds (manual in Stage 5, Airflow from Stage 6)';

GRANT ROLE TRANSFORMER_PROD TO USER DBT_PROD_SVC;

CREATE USER IF NOT EXISTS DBT_CI_SVC TYPE = SERVICE;

ALTER USER DBT_CI_SVC SET
    TYPE = SERVICE
    DEFAULT_ROLE = TRANSFORMER
    DEFAULT_WAREHOUSE = TRANSFORM_WH
    COMMENT = 'dbt in GitHub Actions: pull request builds in ANALYTICS_DEV.CI_PR_<n>_*';

GRANT ROLE TRANSFORMER TO USER DBT_CI_SVC;

-- ANALYST_DEMO: a PERSON (a human analyst), used by Power BI Desktop. Since Snowflake's
-- MFA enforcement a person cannot sign in with a password alone; Power BI Desktop
-- supports key pairs, so this user has no password at all. One key per machine:
-- RSA_PUBLIC_KEY (machine 1) and RSA_PUBLIC_KEY_2 (machine 2).
CREATE USER IF NOT EXISTS ANALYST_DEMO TYPE = PERSON;

ALTER USER ANALYST_DEMO SET
    TYPE = PERSON
    DEFAULT_ROLE = ANALYST
    DEFAULT_WAREHOUSE = REPORTING_WH
    DEFAULT_SECONDARY_ROLES = () -- only ANALYST is active: masked PII, Gold only
    COMMENT = 'Demonstration analyst: Power BI Desktop (key pair), masked PII';

GRANT ROLE ANALYST TO USER ANALYST_DEMO;

-- -----------------------------------------------------------------------------
-- Public key: done once per key, NOT part of the script run.
-- 1. Generate the key pair (infrastructure/snowflake/README.md, step 2).
-- 2. In the worksheet, uncomment the statement below and paste the content of
--    airbyte_svc.pub between the quotes: one line, without the
--    "-----BEGIN PUBLIC KEY-----" and "-----END PUBLIC KEY-----" lines.
-- 3. Run only that statement. Do not save the key in this file.
-- -----------------------------------------------------------------------------
-- ALTER USER AIRBYTE_SVC SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';
-- ALTER USER DBT_PROD_SVC SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';   (key: dbt_prod_svc.pub)
-- ALTER USER DBT_CI_SVC SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';     (key: dbt_ci_svc.pub)
-- ALTER USER ANALYST_DEMO SET RSA_PUBLIC_KEY = 'MIIBIjANBgkqh...';   (machine 1: analyst_demo.pub)
-- ALTER USER ANALYST_DEMO SET RSA_PUBLIC_KEY_2 = 'MIIBIjANBgkqh...'; (machine 2: its own key)

-- has_rsa_public_key = true once a key is set.
SHOW USERS LIKE '%_SVC';
SHOW USERS LIKE 'ANALYST_DEMO';
