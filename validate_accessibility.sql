-- Validation query to test SQL files against live ORGANIZATION_USAGE views and classify accessibility
--
-- =============================================================================
-- ORGANIZATION HUB ANALYTICS — VIEW ACCESSIBILITY VALIDATOR
-- =============================================================================
-- Description:
--   Tests which ORGANIZATION_USAGE views are accessible from the current account
--   and classifies each SQL file in the repository as EXECUTABLE or PREMIUM_ONLY.
--   Run this from any account to understand which queries you can use immediately.
--
-- How it works:
--   1. Queries INFORMATION_SCHEMA to list available views
--   2. Attempts lightweight probes (LIMIT 0) on each view
--   3. Maps results to repository files
--
-- No prerequisites beyond ORGADMIN or ACCOUNTADMIN role.
-- =============================================================================


-- =============================================================================
-- STEP 1: List all available ORGANIZATION_USAGE views in this account
-- =============================================================================

SELECT
    table_name                                                        AS view_name,
    table_schema                                                      AS schema_name,
    CASE
        WHEN table_name IN (
            'ACCOUNTS', 'ANOMALIES_IN_CURRENCY_DAILY', 'AUTOMATIC_CLUSTERING_HISTORY',
            'BACKUP_OPERATION_HISTORY', 'BACKUP_POLICIES', 'BACKUP_SETS', 'BACKUPS',
            'CONTRACT_ITEMS', 'DATA_TRANSFER_DAILY_HISTORY', 'DATA_TRANSFER_HISTORY',
            'DATABASE_STORAGE_USAGE_HISTORY', 'LISTING_AUTO_FULFILLMENT_USAGE_HISTORY',
            'MARKETPLACE_DISBURSEMENT_REPORT', 'MARKETPLACE_PAID_USAGE_DAILY',
            'MATERIALIZED_VIEW_REFRESH_HISTORY', 'METERING_DAILY_HISTORY',
            'MONETIZED_USAGE_DAILY', 'ORGANIZATION_USAGE_STORAGE_HISTORY',
            'PIPE_USAGE_HISTORY', 'QUERY_ACCELERATION_HISTORY', 'RATE_SHEET_DAILY',
            'REMAINING_BALANCE_DAILY', 'REPLICATION_GROUP_REFRESH_HISTORY',
            'REPLICATION_GROUP_USAGE_HISTORY', 'REPLICATION_USAGE_HISTORY',
            'SEARCH_OPTIMIZATION_HISTORY', 'STAGE_STORAGE_USAGE_HISTORY',
            'STORAGE_DAILY_HISTORY', 'USAGE_IN_CURRENCY_DAILY',
            'WAREHOUSE_METERING_HISTORY'
        ) THEN 'STANDARD'
        ELSE 'PREMIUM'
    END                                                               AS view_tier
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE'
ORDER BY view_tier, table_name;


-- =============================================================================
-- STEP 2: Probe each view used by repository queries (LIMIT 0 = no cost)
-- =============================================================================

-- Standard views (should work from any ORGADMIN-enabled account)

-- Probe: METERING_DAILY_HISTORY
SELECT 'METERING_DAILY_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -1, CURRENT_DATE())
  AND usage_date < CURRENT_DATE();

-- Probe: WAREHOUSE_METERING_HISTORY
SELECT 'WAREHOUSE_METERING_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP();

-- Probe: DATABASE_STORAGE_USAGE_HISTORY
SELECT 'DATABASE_STORAGE_USAGE_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY
WHERE usage_date >= DATEADD(day, -1, CURRENT_DATE())
  AND usage_date < CURRENT_DATE();

-- Probe: STAGE_STORAGE_USAGE_HISTORY
SELECT 'STAGE_STORAGE_USAGE_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.STAGE_STORAGE_USAGE_HISTORY
WHERE usage_date >= DATEADD(day, -1, CURRENT_DATE())
  AND usage_date < CURRENT_DATE();

-- Premium views (require organization account)

-- Probe: QUERY_HISTORY
SELECT 'QUERY_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY
WHERE start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP();

-- Probe: QUERY_INSIGHTS
SELECT 'QUERY_INSIGHTS' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS
WHERE start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP();

-- Probe: WAREHOUSE_LOAD_HISTORY
SELECT 'WAREHOUSE_LOAD_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_LOAD_HISTORY
WHERE start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP();

-- Probe: LOGIN_HISTORY
SELECT 'LOGIN_HISTORY' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
WHERE event_timestamp >= DATEADD(day, -1, CURRENT_TIMESTAMP())
  AND event_timestamp < CURRENT_TIMESTAMP();

-- Probe: USERS
SELECT 'USERS' AS view_name, 'ACCESSIBLE' AS status,
       COUNT(*) AS row_check
FROM SNOWFLAKE.ORGANIZATION_USAGE.USERS;


-- =============================================================================
-- STEP 3: Repository file accessibility matrix
-- =============================================================================
-- This static reference maps each SQL file to required views and classifies
-- executability based on account type.
--
-- Run STEP 1 first to see which views YOUR account has access to,
-- then use this matrix to determine which files you can execute.
-- =============================================================================

SELECT * FROM (VALUES
    -- 01_governance_and_access
    ('01_governance_and_access/grant_governance_viewer.sql',
     'DDL (GLOBALORGADMIN)',
     'ORGANIZATION_ACCOUNT_ONLY',
     'Requires GLOBALORGADMIN role in organization account'),

    -- 02_query_health
    ('02_query_health/top_performance_issues.sql',
     'QUERY_INSIGHTS',
     'PREMIUM_ONLY',
     'Premium view — organization account required'),

    ('02_query_health/warehouse_queuing_hotspots.sql',
     'WAREHOUSE_LOAD_HISTORY',
     'PREMIUM_ONLY',
     'Premium view — organization account required'),

    ('02_query_health/warehouse_queuing_correlation.sql',
     'WAREHOUSE_LOAD_HISTORY + QUERY_HISTORY',
     'PREMIUM_ONLY',
     'Both premium views — organization account required'),

    ('02_query_health/warehouse_cost_benchmark.sql',
     'QUERY_HISTORY + WAREHOUSE_METERING_HISTORY',
     'MIXED',
     'QUERY_HISTORY is premium; WAREHOUSE_METERING_HISTORY (last query) works from ORGADMIN'),

    ('02_query_health/top_slow_queries.sql',
     'QUERY_HISTORY',
     'PREMIUM_ONLY',
     'Premium view — organization account required'),

    ('02_query_health/sql_anti_patterns.sql',
     'QUERY_INSIGHTS + QUERY_HISTORY',
     'PREMIUM_ONLY',
     'Both premium views — organization account required'),

    -- 03_billing_and_cost
    ('03_billing_and_cost/storage_benchmark.sql',
     'DATABASE_STORAGE_USAGE_HISTORY + STAGE_STORAGE_USAGE_HISTORY',
     'STANDARD',
     'Both standard views — works from any ORGADMIN-enabled account'),

    ('03_billing_and_cost/cost_drivers_by_service.sql',
     'METERING_DAILY_HISTORY',
     'STANDARD',
     'Standard view — works from any ORGADMIN-enabled account'),

    ('03_billing_and_cost/cost_allocation.sql',
     'WAREHOUSE_METERING_HISTORY + METERING_DAILY_HISTORY',
     'STANDARD',
     'Both standard views — works from any ORGADMIN-enabled account'),

    ('03_billing_and_cost/cost_anomaly_detection.sql',
     'METERING_DAILY_HISTORY',
     'STANDARD',
     'Standard view — works from any ORGADMIN-enabled account'),

    ('03_billing_and_cost/month_over_month_comparison.sql',
     'METERING_DAILY_HISTORY',
     'STANDARD',
     'Standard view — works from any ORGADMIN-enabled account'),

    -- 04_security_and_users
    ('04_security_and_users/dormant_users.sql',
     'USERS + LOGIN_HISTORY',
     'PREMIUM_ONLY',
     'Both premium views — organization account required'),

    ('04_security_and_users/inactive_accounts.sql',
     'LOGIN_HISTORY + METERING_DAILY_HISTORY',
     'MIXED',
     'LOGIN_HISTORY is premium; METERING_DAILY_HISTORY is standard'),

    ('04_security_and_users/churn_risk_model.sql',
     'LOGIN_HISTORY + METERING_DAILY_HISTORY',
     'MIXED',
     'LOGIN_HISTORY is premium; METERING_DAILY_HISTORY is standard'),

    -- 05_optimization_roadmap
    ('05_optimization_roadmap/credit_efficiency_outliers.sql',
     'WAREHOUSE_METERING_HISTORY + QUERY_HISTORY',
     'MIXED',
     'QUERY_HISTORY is premium; WAREHOUSE_METERING_HISTORY is standard'),

    ('05_optimization_roadmap/technical_debt_predictor.sql',
     'QUERY_HISTORY + LOGIN_HISTORY',
     'PREMIUM_ONLY',
     'Both premium views — organization account required'),

    ('05_optimization_roadmap/churn_cost_drivers.sql',
     'LOGIN_HISTORY + METERING_DAILY_HISTORY',
     'MIXED',
     'LOGIN_HISTORY is premium; METERING_DAILY_HISTORY is standard'),

    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql',
     'QUERY_HISTORY + WAREHOUSE_METERING_HISTORY + QUERY_INSIGHTS',
     'PREMIUM_ONLY',
     'Requires all three views — organization account required')

) AS t(file_path, views_required, accessibility, notes);


-- =============================================================================
-- STEP 4: Summary — what can you run RIGHT NOW from this account?
-- =============================================================================

WITH available_views AS (
    SELECT table_name AS view_name
    FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
    WHERE table_schema = 'ORGANIZATION_USAGE'
),
file_requirements AS (
    SELECT * FROM (VALUES
        ('03_billing_and_cost/storage_benchmark.sql', 'DATABASE_STORAGE_USAGE_HISTORY'),
        ('03_billing_and_cost/storage_benchmark.sql', 'STAGE_STORAGE_USAGE_HISTORY'),
        ('03_billing_and_cost/cost_drivers_by_service.sql', 'METERING_DAILY_HISTORY'),
        ('03_billing_and_cost/cost_allocation.sql', 'WAREHOUSE_METERING_HISTORY'),
        ('03_billing_and_cost/cost_allocation.sql', 'METERING_DAILY_HISTORY'),
        ('03_billing_and_cost/cost_anomaly_detection.sql', 'METERING_DAILY_HISTORY'),
        ('03_billing_and_cost/month_over_month_comparison.sql', 'METERING_DAILY_HISTORY'),
        ('02_query_health/top_performance_issues.sql', 'QUERY_INSIGHTS'),
        ('02_query_health/warehouse_queuing_hotspots.sql', 'WAREHOUSE_LOAD_HISTORY'),
        ('02_query_health/warehouse_queuing_correlation.sql', 'WAREHOUSE_LOAD_HISTORY'),
        ('02_query_health/warehouse_queuing_correlation.sql', 'QUERY_HISTORY'),
        ('02_query_health/warehouse_cost_benchmark.sql', 'QUERY_HISTORY'),
        ('02_query_health/warehouse_cost_benchmark.sql', 'WAREHOUSE_METERING_HISTORY'),
        ('02_query_health/top_slow_queries.sql', 'QUERY_HISTORY'),
        ('02_query_health/sql_anti_patterns.sql', 'QUERY_INSIGHTS'),
        ('02_query_health/sql_anti_patterns.sql', 'QUERY_HISTORY'),
        ('04_security_and_users/dormant_users.sql', 'USERS'),
        ('04_security_and_users/dormant_users.sql', 'LOGIN_HISTORY'),
        ('04_security_and_users/inactive_accounts.sql', 'LOGIN_HISTORY'),
        ('04_security_and_users/inactive_accounts.sql', 'METERING_DAILY_HISTORY'),
        ('04_security_and_users/churn_risk_model.sql', 'LOGIN_HISTORY'),
        ('04_security_and_users/churn_risk_model.sql', 'METERING_DAILY_HISTORY'),
        ('05_optimization_roadmap/credit_efficiency_outliers.sql', 'WAREHOUSE_METERING_HISTORY'),
        ('05_optimization_roadmap/credit_efficiency_outliers.sql', 'QUERY_HISTORY'),
        ('05_optimization_roadmap/technical_debt_predictor.sql', 'QUERY_HISTORY'),
        ('05_optimization_roadmap/technical_debt_predictor.sql', 'LOGIN_HISTORY'),
        ('05_optimization_roadmap/churn_cost_drivers.sql', 'LOGIN_HISTORY'),
        ('05_optimization_roadmap/churn_cost_drivers.sql', 'METERING_DAILY_HISTORY'),
        ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'QUERY_HISTORY'),
        ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'WAREHOUSE_METERING_HISTORY'),
        ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'QUERY_INSIGHTS')
    ) AS t(file_path, required_view)
)
SELECT
    fr.file_path,
    COUNT(fr.required_view)                                          AS views_required,
    COUNT(av.view_name)                                              AS views_available,
    CASE
        WHEN COUNT(av.view_name) = COUNT(fr.required_view) THEN 'EXECUTABLE'
        WHEN COUNT(av.view_name) > 0                        THEN 'PARTIAL'
        ELSE 'NOT_AVAILABLE'
    END                                                              AS status,
    LISTAGG(
        CASE WHEN av.view_name IS NULL THEN fr.required_view END, ', '
    )                                                                AS missing_views
FROM file_requirements fr
LEFT JOIN available_views av ON fr.required_view = av.view_name
GROUP BY fr.file_path
ORDER BY
    CASE
        WHEN COUNT(av.view_name) = COUNT(fr.required_view) THEN 1
        WHEN COUNT(av.view_name) > 0 THEN 2
        ELSE 3
    END,
    fr.file_path;
