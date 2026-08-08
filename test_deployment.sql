-- Pre-deployment validation: test role grants and view accessibility before running production queries
--
-- =============================================================================
-- TEST DEPLOYMENT — ROLE & VIEW ACCESSIBILITY VALIDATOR
-- =============================================================================
-- Description:
--   Validates that roles, grants, and views are correctly configured before
--   running production analytics queries. Run this AFTER setup_roles_and_grants.sql
--   and BEFORE executing any analytics files.
--
-- Output:
--   A results table with PASS/FAIL for each check, organized by tier.
--   All checks must PASS for the corresponding tier's SQL files to work.
--
-- Instructions:
--   1. Set deployment_tier to match your setup_roles_and_grants.sql configuration
--   2. Run the entire script
--   3. Review the final summary — all checks should show PASS
-- =============================================================================


-- =============================================================================
-- CONFIGURATION
-- =============================================================================

-- Match this to your setup_roles_and_grants.sql setting
SET deployment_tier = 'ORGANIZATION';  -- STANDARD, ENTERPRISE, or ORGANIZATION


-- =============================================================================
-- TEST HARNESS: Create temporary results table
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _deployment_test_results (
    test_id         INT,
    tier            VARCHAR(20),
    category        VARCHAR(30),
    test_name       VARCHAR(100),
    status          VARCHAR(10),
    detail          VARCHAR(500),
    tested_at       TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);


-- =============================================================================
-- TIER 1 TESTS: STANDARD EDITION (always run)
-- =============================================================================

-- Test 1.1: SNOWFLAKE database accessible
BEGIN
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 1, 'STANDARD', 'DATABASE', 'SNOWFLAKE database accessible',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'SNOWFLAKE database is accessible'
             ELSE 'Run: GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE ORGADMIN' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE'
    LIMIT 1;
EXCEPTION
    WHEN OTHER THEN
        INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
        VALUES (1, 'STANDARD', 'DATABASE', 'SNOWFLAKE database accessible', 'FAIL',
                'Cannot access SNOWFLAKE.INFORMATION_SCHEMA — check privileges');
END;

-- Test 1.2: METERING_DAILY_HISTORY view exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 2, 'STANDARD', 'VIEW', 'METERING_DAILY_HISTORY exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'View available'
         ELSE 'View not found in ORGANIZATION_USAGE' END
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'METERING_DAILY_HISTORY';

-- Test 1.3: WAREHOUSE_METERING_HISTORY view exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 3, 'STANDARD', 'VIEW', 'WAREHOUSE_METERING_HISTORY exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'View available'
         ELSE 'View not found in ORGANIZATION_USAGE' END
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'WAREHOUSE_METERING_HISTORY';

-- Test 1.4: DATABASE_STORAGE_USAGE_HISTORY view exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 4, 'STANDARD', 'VIEW', 'DATABASE_STORAGE_USAGE_HISTORY exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'View available'
         ELSE 'View not found in ORGANIZATION_USAGE' END
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'DATABASE_STORAGE_USAGE_HISTORY';

-- Test 1.5: STAGE_STORAGE_USAGE_HISTORY view exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 5, 'STANDARD', 'VIEW', 'STAGE_STORAGE_USAGE_HISTORY exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'View available'
         ELSE 'View not found in ORGANIZATION_USAGE' END
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'STAGE_STORAGE_USAGE_HISTORY';

-- Test 1.6: METERING_DAILY_HISTORY returns data
BEGIN
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 6, 'STANDARD', 'DATA', 'METERING_DAILY_HISTORY has data',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN COUNT(*) || ' rows in last 30 days'
             ELSE 'No data — view may not be populated yet (latency: up to 2 hours)' END
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(day, -30, CURRENT_DATE())
      AND usage_date < CURRENT_DATE();
EXCEPTION
    WHEN OTHER THEN
        INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
        VALUES (6, 'STANDARD', 'DATA', 'METERING_DAILY_HISTORY has data', 'FAIL',
                'Query failed — insufficient privileges or view not accessible');
END;

-- Test 1.7: WAREHOUSE_METERING_HISTORY returns data
BEGIN
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 7, 'STANDARD', 'DATA', 'WAREHOUSE_METERING_HISTORY has data',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN COUNT(*) || ' rows in last 30 days'
             ELSE 'No data — no warehouse activity or latency pending' END
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP();
EXCEPTION
    WHEN OTHER THEN
        INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
        VALUES (7, 'STANDARD', 'DATA', 'WAREHOUSE_METERING_HISTORY has data', 'FAIL',
                'Query failed — insufficient privileges or view not accessible');
END;

-- Test 1.8: ORG_COST_ANALYST role exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 8, 'STANDARD', 'ROLE', 'ORG_COST_ANALYST role exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
         ELSE 'Role not found — run setup_roles_and_grants.sql first' END
FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
WHERE name = 'ORG_COST_ANALYST' AND deleted_on IS NULL;

-- Test 1.9: ORG_STORAGE_ANALYST role exists
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 9, 'STANDARD', 'ROLE', 'ORG_STORAGE_ANALYST role exists',
    CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
    CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
         ELSE 'Role not found — run setup_roles_and_grants.sql first' END
FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
WHERE name = 'ORG_STORAGE_ANALYST' AND deleted_on IS NULL;

-- Test 1.10: Required columns exist in METERING_DAILY_HISTORY
INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
SELECT 10, 'STANDARD', 'SCHEMA', 'METERING_DAILY_HISTORY has required columns',
    CASE WHEN COUNT(*) >= 4 THEN 'PASS' ELSE 'FAIL' END,
    COUNT(*) || ' of 4 required columns found (credits_used, credits_billed, service_type, usage_date)'
FROM SNOWFLAKE.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'ORGANIZATION_USAGE'
  AND table_name = 'METERING_DAILY_HISTORY'
  AND column_name IN ('CREDITS_USED', 'CREDITS_BILLED', 'SERVICE_TYPE', 'USAGE_DATE');


-- =============================================================================
-- TIER 2 TESTS: ENTERPRISE / BUSINESS CRITICAL (conditional)
-- =============================================================================

EXECUTE IMMEDIATE
$$
DECLARE
  tier VARCHAR;
BEGIN
  tier := (SELECT $deployment_tier);
  IF (tier IN ('ENTERPRISE', 'ORGANIZATION')) THEN

    -- Test 2.1: ACCOUNTS view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 21, 'ENTERPRISE', 'VIEW', 'ACCOUNTS view exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'View available'
             ELSE 'View not found' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'ACCOUNTS';

    -- Test 2.2: ORG_ACCOUNT_VIEWER role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 22, 'ENTERPRISE', 'ROLE', 'ORG_ACCOUNT_VIEWER role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ENTERPRISE or ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_ACCOUNT_VIEWER' AND deleted_on IS NULL;

  END IF;
END;
$$;


-- =============================================================================
-- TIER 3 TESTS: ORGANIZATION ACCOUNT (conditional)
-- =============================================================================

EXECUTE IMMEDIATE
$$
DECLARE
  tier VARCHAR;
BEGIN
  tier := (SELECT $deployment_tier);
  IF (tier = 'ORGANIZATION') THEN

    -- Test 3.1: QUERY_HISTORY premium view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 31, 'ORGANIZATION', 'VIEW', 'QUERY_HISTORY (premium) exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Premium view available'
             ELSE 'Not found — this account may not be the organization account' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'QUERY_HISTORY';

    -- Test 3.2: QUERY_INSIGHTS premium view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 32, 'ORGANIZATION', 'VIEW', 'QUERY_INSIGHTS (premium) exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Premium view available'
             ELSE 'Not found — premium views may not be populated yet (up to 2 weeks)' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'QUERY_INSIGHTS';

    -- Test 3.3: WAREHOUSE_LOAD_HISTORY premium view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 33, 'ORGANIZATION', 'VIEW', 'WAREHOUSE_LOAD_HISTORY (premium) exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Premium view available'
             ELSE 'Not found — premium views may not be populated yet' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'WAREHOUSE_LOAD_HISTORY';

    -- Test 3.4: LOGIN_HISTORY premium view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 34, 'ORGANIZATION', 'VIEW', 'LOGIN_HISTORY (premium) exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Premium view available'
             ELSE 'Not found — premium views may not be populated yet' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'LOGIN_HISTORY';

    -- Test 3.5: USERS premium view exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 35, 'ORGANIZATION', 'VIEW', 'USERS (premium) exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Premium view available'
             ELSE 'Not found — premium views may not be populated yet' END
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE' AND table_name = 'USERS';

    -- Test 3.6: Total premium view count (expect 50+)
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 36, 'ORGANIZATION', 'VIEW', 'Premium view count (expect 50+)',
        CASE WHEN COUNT(*) >= 50 THEN 'PASS'
             WHEN COUNT(*) >= 25 THEN 'FAIL'
             ELSE 'FAIL' END,
        COUNT(*) || ' views found in ORGANIZATION_USAGE (expect 80+ for full premium access)'
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE';

    -- Test 3.7: ORG_PLATFORM_TEAM role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 37, 'ORGANIZATION', 'ROLE', 'ORG_PLATFORM_TEAM role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_PLATFORM_TEAM' AND deleted_on IS NULL;

    -- Test 3.8: ORG_SECURITY_TEAM role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 38, 'ORGANIZATION', 'ROLE', 'ORG_SECURITY_TEAM role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_SECURITY_TEAM' AND deleted_on IS NULL;

    -- Test 3.9: ORG_FINOPS_TEAM role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 39, 'ORGANIZATION', 'ROLE', 'ORG_FINOPS_TEAM role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_FINOPS_TEAM' AND deleted_on IS NULL;

    -- Test 3.10: ORG_GOVERNANCE_TEAM role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 40, 'ORGANIZATION', 'ROLE', 'ORG_GOVERNANCE_TEAM role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_GOVERNANCE_TEAM' AND deleted_on IS NULL;

    -- Test 3.11: ORG_FULL_ADMIN role exists
    INSERT INTO _deployment_test_results (test_id, tier, category, test_name, status, detail)
    SELECT 41, 'ORGANIZATION', 'ROLE', 'ORG_FULL_ADMIN role exists',
        CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END,
        CASE WHEN COUNT(*) > 0 THEN 'Role created successfully'
             ELSE 'Role not found — run setup_roles_and_grants.sql with ORGANIZATION tier' END
    FROM SNOWFLAKE.ACCOUNT_USAGE.ROLES
    WHERE name = 'ORG_FULL_ADMIN' AND deleted_on IS NULL;

  END IF;
END;
$$;


-- =============================================================================
-- TEST RESULTS: Summary report
-- =============================================================================

-- Detailed results
SELECT
    test_id,
    tier,
    category,
    test_name,
    status,
    detail
FROM _deployment_test_results
ORDER BY test_id;

-- Summary by tier
SELECT
    tier,
    COUNT(*)                                                          AS total_tests,
    COUNT(CASE WHEN status = 'PASS' THEN 1 END)                      AS passed,
    COUNT(CASE WHEN status = 'FAIL' THEN 1 END)                      AS failed,
    ROUND(COUNT(CASE WHEN status = 'PASS' THEN 1 END) * 100.0
          / NULLIF(COUNT(*), 0), 1)                                  AS pass_rate_pct,
    CASE
        WHEN COUNT(CASE WHEN status = 'FAIL' THEN 1 END) = 0 THEN 'READY'
        ELSE 'NOT READY — fix failures above'
    END                                                              AS deployment_status
FROM _deployment_test_results
GROUP BY tier
ORDER BY
    CASE tier
        WHEN 'STANDARD' THEN 1
        WHEN 'ENTERPRISE' THEN 2
        WHEN 'ORGANIZATION' THEN 3
    END;

-- Overall verdict
SELECT
    CASE
        WHEN COUNT(CASE WHEN status = 'FAIL' THEN 1 END) = 0
            THEN 'ALL TESTS PASSED — deployment validated for ' || $deployment_tier || ' tier'
        ELSE COUNT(CASE WHEN status = 'FAIL' THEN 1 END) || ' test(s) FAILED — review details above'
    END AS deployment_verdict,
    COUNT(*) AS total_tests,
    COUNT(CASE WHEN status = 'PASS' THEN 1 END) AS passed,
    COUNT(CASE WHEN status = 'FAIL' THEN 1 END) AS failed
FROM _deployment_test_results;


-- =============================================================================
-- FILE READINESS: Which analytics files can you run?
-- =============================================================================

WITH test_status AS (
    SELECT tier,
           CASE WHEN COUNT(CASE WHEN status = 'FAIL' THEN 1 END) = 0 THEN TRUE ELSE FALSE END AS tier_ready
    FROM _deployment_test_results
    GROUP BY tier
)
SELECT * FROM (VALUES
    ('03_billing_and_cost/storage_benchmark.sql',            'STANDARD'),
    ('03_billing_and_cost/cost_drivers_by_service.sql',      'STANDARD'),
    ('03_billing_and_cost/cost_allocation.sql',              'STANDARD'),
    ('03_billing_and_cost/cost_anomaly_detection.sql',       'STANDARD'),
    ('03_billing_and_cost/month_over_month_comparison.sql',  'STANDARD'),
    ('02_query_health/top_performance_issues.sql',           'ORGANIZATION'),
    ('02_query_health/warehouse_queuing_hotspots.sql',       'ORGANIZATION'),
    ('02_query_health/warehouse_queuing_correlation.sql',    'ORGANIZATION'),
    ('02_query_health/warehouse_cost_benchmark.sql',         'ORGANIZATION'),
    ('02_query_health/top_slow_queries.sql',                 'ORGANIZATION'),
    ('02_query_health/sql_anti_patterns.sql',                'ORGANIZATION'),
    ('04_security_and_users/dormant_users.sql',              'ORGANIZATION'),
    ('04_security_and_users/inactive_accounts.sql',          'ORGANIZATION'),
    ('04_security_and_users/churn_risk_model.sql',           'ORGANIZATION'),
    ('05_optimization_roadmap/credit_efficiency_outliers.sql','ORGANIZATION'),
    ('05_optimization_roadmap/technical_debt_predictor.sql', 'ORGANIZATION'),
    ('05_optimization_roadmap/churn_cost_drivers.sql',       'ORGANIZATION'),
    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'ORGANIZATION')
) AS f(file_path, required_tier)
JOIN test_status ts ON f.required_tier = ts.tier
SELECT
    f.file_path,
    f.required_tier,
    CASE WHEN ts.tier_ready THEN 'READY TO RUN' ELSE 'BLOCKED — tier tests failed' END AS file_status;


-- Cleanup temp table
DROP TABLE IF EXISTS _deployment_test_results;
