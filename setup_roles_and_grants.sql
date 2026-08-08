-- Programmatic role and grant setup for Organization Hub Analytics based on deployment tier
--
-- =============================================================================
-- SETUP ROLES AND GRANTS — DEPLOYMENT TIER SELECTOR
-- =============================================================================
-- Description:
--   Creates all required roles and grants based on the selected deployment tier.
--   Uncomment ONE tier section below based on your account type, then run.
--
-- Tiers:
--   TIER 1 — Standard Edition (ORGADMIN-enabled account)
--   TIER 2 — Enterprise / Business Critical (ORGADMIN-enabled account)
--   TIER 3 — Organization Account (full premium view access)
--
-- Instructions:
--   1. Uncomment the SET statement for your tier (line ~30)
--   2. Replace placeholder usernames with actual users
--   3. Run the entire script
-- =============================================================================


-- =============================================================================
-- CONFIGURATION: Set your deployment tier
-- =============================================================================
-- Uncomment exactly ONE of the following lines:

-- SET deployment_tier = 'STANDARD';         -- Standard Edition
-- SET deployment_tier = 'ENTERPRISE';       -- Enterprise / Business Critical
SET deployment_tier = 'ORGANIZATION';        -- Organization Account (full access)

-- Set your team member usernames (replace these)
SET finops_user_1 = 'FINANCE_ANALYST';
SET finops_user_2 = 'COST_MANAGER';
SET platform_user_1 = 'PLATFORM_LEAD';
SET platform_user_2 = 'DATA_ENGINEER';
SET security_user_1 = 'SECURITY_ANALYST';
SET security_user_2 = 'COMPLIANCE_OFFICER';
SET governance_user_1 = 'GOVERNANCE_LEAD';
SET governance_user_2 = 'DATA_STEWARD';


-- =============================================================================
-- TIER 1: STANDARD EDITION
-- =============================================================================
-- Available from any ORGADMIN-enabled account.
-- Grants access to: 03_billing_and_cost/ (5 files)
-- Views: METERING_DAILY_HISTORY, WAREHOUSE_METERING_HISTORY,
--        DATABASE_STORAGE_USAGE_HISTORY, STAGE_STORAGE_USAGE_HISTORY
-- =============================================================================

-- Step 1: Ensure ORGADMIN can access the SNOWFLAKE database
USE ROLE ACCOUNTADMIN;

GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE ORGADMIN;

-- Step 2: Create team roles for cost analytics
CREATE ROLE IF NOT EXISTS ORG_COST_ANALYST
  COMMENT = 'Access to ORGANIZATION_USAGE billing and metering views for cost analysis';

CREATE ROLE IF NOT EXISTS ORG_STORAGE_ANALYST
  COMMENT = 'Access to ORGANIZATION_USAGE storage views for capacity planning';

-- Step 3: Grant SNOWFLAKE database roles
GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE ORG_COST_ANALYST;
GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_BILLING_VIEWER TO ROLE ORG_COST_ANALYST;
GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE ORG_STORAGE_ANALYST;

-- Step 4: Grant a warehouse for execution
GRANT USAGE ON WAREHOUSE COMPUTE_WH TO ROLE ORG_COST_ANALYST;
GRANT USAGE ON WAREHOUSE COMPUTE_WH TO ROLE ORG_STORAGE_ANALYST;

-- Step 5: Assign users
GRANT ROLE ORG_COST_ANALYST TO USER IDENTIFIER($finops_user_1);
GRANT ROLE ORG_COST_ANALYST TO USER IDENTIFIER($finops_user_2);
GRANT ROLE ORG_STORAGE_ANALYST TO USER IDENTIFIER($platform_user_1);

-- Step 6: Verify
SHOW GRANTS TO ROLE ORG_COST_ANALYST;
SHOW GRANTS TO ROLE ORG_STORAGE_ANALYST;


-- =============================================================================
-- TIER 2: ENTERPRISE / BUSINESS CRITICAL (extends TIER 1)
-- =============================================================================
-- Same as Tier 1 but adds the ORGANIZATION_ACCOUNTS_VIEWER for account inventory.
-- Still no premium views — those require the organization account.
-- To proceed to Tier 3, create an organization account (see below).
-- =============================================================================

-- Execute only if deployment_tier IN ('ENTERPRISE', 'ORGANIZATION')
EXECUTE IMMEDIATE
$$
DECLARE
  tier VARCHAR;
BEGIN
  tier := (SELECT $deployment_tier);
  IF (tier IN ('ENTERPRISE', 'ORGANIZATION')) THEN
    -- Additional role for account inventory
    EXECUTE IMMEDIATE 'CREATE ROLE IF NOT EXISTS ORG_ACCOUNT_VIEWER COMMENT = ''View all accounts in the organization''';
    EXECUTE IMMEDIATE 'GRANT DATABASE ROLE SNOWFLAKE.ORGANIZATION_ACCOUNTS_VIEWER TO ROLE ORG_ACCOUNT_VIEWER';
    EXECUTE IMMEDIATE 'GRANT USAGE ON WAREHOUSE COMPUTE_WH TO ROLE ORG_ACCOUNT_VIEWER';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_ACCOUNT_VIEWER TO USER IDENTIFIER($platform_user_1)';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_ACCOUNT_VIEWER TO USER IDENTIFIER($platform_user_2)';
  END IF;
END;
$$;


-- =============================================================================
-- TIER 3: ORGANIZATION ACCOUNT (full access — extends TIER 1 + TIER 2)
-- =============================================================================
-- Requires: Organization account with GLOBALORGADMIN role.
-- Grants access to ALL 18 SQL files across all 5 folders.
-- Creates specialized team roles mapped to application roles.
-- =============================================================================

EXECUTE IMMEDIATE
$$
DECLARE
  tier VARCHAR;
BEGIN
  tier := (SELECT $deployment_tier);
  IF (tier = 'ORGANIZATION') THEN

    -- Switch to GLOBALORGADMIN for application role grants
    EXECUTE IMMEDIATE 'USE ROLE GLOBALORGADMIN';

    -- =========================================================================
    -- Create team roles
    -- =========================================================================

    EXECUTE IMMEDIATE '
      CREATE ROLE IF NOT EXISTS ORG_PLATFORM_TEAM
        COMMENT = ''Full governance access: QUERY_HISTORY, QUERY_INSIGHTS, ACCESS_HISTORY, policies''
    ';

    EXECUTE IMMEDIATE '
      CREATE ROLE IF NOT EXISTS ORG_SECURITY_TEAM
        COMMENT = ''Security access: LOGIN_HISTORY, USERS, ROLES, SESSIONS, TRUST_CENTER''
    ';

    EXECUTE IMMEDIATE '
      CREATE ROLE IF NOT EXISTS ORG_FINOPS_TEAM
        COMMENT = ''Financial access: metering, billing, contracts, usage in currency''
    ';

    EXECUTE IMMEDIATE '
      CREATE ROLE IF NOT EXISTS ORG_GOVERNANCE_TEAM
        COMMENT = ''Governance access: queries, policies, access history, tags''
    ';

    EXECUTE IMMEDIATE '
      CREATE ROLE IF NOT EXISTS ORG_FULL_ADMIN
        COMMENT = ''Full access to all ORGANIZATION_USAGE views''
    ';

    -- =========================================================================
    -- Grant application roles to team roles
    -- =========================================================================

    -- Platform team: governance + usage (02_query_health + 05_optimization)
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER TO ROLE ORG_PLATFORM_TEAM';
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE ORG_PLATFORM_TEAM';

    -- Security team: security views (04_security_and_users)
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER TO ROLE ORG_SECURITY_TEAM';

    -- FinOps team: billing + usage (03_billing_and_cost)
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE ORG_FINOPS_TEAM';
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_BILLING_VIEWER TO ROLE ORG_FINOPS_TEAM';

    -- Governance team: governance + security (cross-cutting)
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER TO ROLE ORG_GOVERNANCE_TEAM';
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER TO ROLE ORG_GOVERNANCE_TEAM';
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_OBJECT_VIEWER TO ROLE ORG_GOVERNANCE_TEAM';

    -- Full admin: everything
    EXECUTE IMMEDIATE 'GRANT APPLICATION ROLE SNOWFLAKE.ORG_USAGE_ADMIN TO ROLE ORG_FULL_ADMIN';

    -- =========================================================================
    -- Assign users to team roles
    -- =========================================================================

    -- Platform team
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_PLATFORM_TEAM TO USER IDENTIFIER($platform_user_1)';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_PLATFORM_TEAM TO USER IDENTIFIER($platform_user_2)';

    -- Security team
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_SECURITY_TEAM TO USER IDENTIFIER($security_user_1)';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_SECURITY_TEAM TO USER IDENTIFIER($security_user_2)';

    -- FinOps team
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_FINOPS_TEAM TO USER IDENTIFIER($finops_user_1)';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_FINOPS_TEAM TO USER IDENTIFIER($finops_user_2)';

    -- Governance team
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_GOVERNANCE_TEAM TO USER IDENTIFIER($governance_user_1)';
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_GOVERNANCE_TEAM TO USER IDENTIFIER($governance_user_2)';

    -- Full admin (grant to platform lead)
    EXECUTE IMMEDIATE 'GRANT ROLE ORG_FULL_ADMIN TO USER IDENTIFIER($platform_user_1)';

  END IF;
END;
$$;


-- =============================================================================
-- VERIFICATION: Show all grants for created roles
-- =============================================================================

SHOW GRANTS TO ROLE ORG_COST_ANALYST;
SHOW GRANTS TO ROLE ORG_STORAGE_ANALYST;

EXECUTE IMMEDIATE
$$
DECLARE
  tier VARCHAR;
BEGIN
  tier := (SELECT $deployment_tier);
  IF (tier IN ('ENTERPRISE', 'ORGANIZATION')) THEN
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_ACCOUNT_VIEWER';
  END IF;
  IF (tier = 'ORGANIZATION') THEN
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_PLATFORM_TEAM';
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_SECURITY_TEAM';
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_FINOPS_TEAM';
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_GOVERNANCE_TEAM';
    EXECUTE IMMEDIATE 'SHOW GRANTS TO ROLE ORG_FULL_ADMIN';
  END IF;
END;
$$;


-- =============================================================================
-- ROLE-TO-FILE MAPPING REFERENCE
-- =============================================================================
-- This shows which roles can execute which repository files.
-- =============================================================================

SELECT * FROM (VALUES
    ('ORG_COST_ANALYST',    'STANDARD',     '03_billing_and_cost/cost_drivers_by_service.sql'),
    ('ORG_COST_ANALYST',    'STANDARD',     '03_billing_and_cost/cost_allocation.sql'),
    ('ORG_COST_ANALYST',    'STANDARD',     '03_billing_and_cost/cost_anomaly_detection.sql'),
    ('ORG_COST_ANALYST',    'STANDARD',     '03_billing_and_cost/month_over_month_comparison.sql'),
    ('ORG_STORAGE_ANALYST', 'STANDARD',     '03_billing_and_cost/storage_benchmark.sql'),
    ('ORG_ACCOUNT_VIEWER',  'ENTERPRISE',   'SNOWFLAKE.ORGANIZATION_USAGE.ACCOUNTS'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/top_performance_issues.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/warehouse_queuing_hotspots.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/warehouse_queuing_correlation.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/warehouse_cost_benchmark.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/top_slow_queries.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '02_query_health/sql_anti_patterns.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '05_optimization_roadmap/credit_efficiency_outliers.sql'),
    ('ORG_PLATFORM_TEAM',   'ORGANIZATION', '05_optimization_roadmap/prioritized_remediation_roadmap.sql'),
    ('ORG_SECURITY_TEAM',   'ORGANIZATION', '04_security_and_users/dormant_users.sql'),
    ('ORG_SECURITY_TEAM',   'ORGANIZATION', '04_security_and_users/inactive_accounts.sql'),
    ('ORG_SECURITY_TEAM',   'ORGANIZATION', '04_security_and_users/churn_risk_model.sql'),
    ('ORG_GOVERNANCE_TEAM', 'ORGANIZATION', '04_security_and_users/dormant_users.sql'),
    ('ORG_GOVERNANCE_TEAM', 'ORGANIZATION', '05_optimization_roadmap/technical_debt_predictor.sql'),
    ('ORG_GOVERNANCE_TEAM', 'ORGANIZATION', '05_optimization_roadmap/churn_cost_drivers.sql'),
    ('ORG_FINOPS_TEAM',     'ORGANIZATION', '03_billing_and_cost/cost_drivers_by_service.sql'),
    ('ORG_FINOPS_TEAM',     'ORGANIZATION', '03_billing_and_cost/cost_allocation.sql'),
    ('ORG_FINOPS_TEAM',     'ORGANIZATION', '03_billing_and_cost/cost_anomaly_detection.sql'),
    ('ORG_FINOPS_TEAM',     'ORGANIZATION', '03_billing_and_cost/month_over_month_comparison.sql'),
    ('ORG_FINOPS_TEAM',     'ORGANIZATION', '03_billing_and_cost/storage_benchmark.sql'),
    ('ORG_FULL_ADMIN',      'ORGANIZATION', 'ALL FILES')
) AS t(role_name, minimum_tier, file_path)
ORDER BY
    CASE minimum_tier
        WHEN 'STANDARD' THEN 1
        WHEN 'ENTERPRISE' THEN 2
        WHEN 'ORGANIZATION' THEN 3
    END,
    role_name, file_path;


-- =============================================================================
-- CLEANUP (if needed — uncomment to remove all created roles)
-- =============================================================================
/*
USE ROLE ACCOUNTADMIN;
DROP ROLE IF EXISTS ORG_COST_ANALYST;
DROP ROLE IF EXISTS ORG_STORAGE_ANALYST;
DROP ROLE IF EXISTS ORG_ACCOUNT_VIEWER;

-- Organization account only:
USE ROLE GLOBALORGADMIN;
DROP ROLE IF EXISTS ORG_PLATFORM_TEAM;
DROP ROLE IF EXISTS ORG_SECURITY_TEAM;
DROP ROLE IF EXISTS ORG_FINOPS_TEAM;
DROP ROLE IF EXISTS ORG_GOVERNANCE_TEAM;
DROP ROLE IF EXISTS ORG_FULL_ADMIN;
*/
