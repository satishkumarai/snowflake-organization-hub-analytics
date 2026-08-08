-- Dynamic SQL generator: auto-detect available views and categorize each analytics file
--
-- =============================================================================
-- DYNAMIC ACCESSIBILITY GENERATOR
-- =============================================================================
-- Description:
--   Queries INFORMATION_SCHEMA to detect which ORGANIZATION_USAGE views exist
--   in the current account, then automatically categorizes every analytics file
--   as EXECUTABLE, PARTIAL, or NOT_AVAILABLE. No hardcoded assumptions —
--   works in any account type (Standard, Enterprise, Organization).
--
-- Output:
--   1. Detected views inventory with tier classification
--   2. Per-file accessibility matrix with missing view details
--   3. Executable file list ready for the companion run script
--
-- Prerequisites:
--   - Any role with access to SNOWFLAKE.INFORMATION_SCHEMA
--   - A current database context (USE DATABASE ...)
-- =============================================================================


-- =============================================================================
-- STEP 1: Discover all available ORGANIZATION_USAGE views in this account
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _available_views AS
SELECT
    table_name AS view_name,
    CASE
        WHEN table_name IN (
            'ACCOUNTS', 'ANOMALIES_IN_CURRENCY_DAILY', 'AUTOMATIC_CLUSTERING_HISTORY',
            'BACKUP_OPERATION_HISTORY', 'BACKUP_POLICIES', 'BACKUP_SETS', 'BACKUPS',
            'CONTRACT_ITEMS', 'DATA_TRANSFER_DAILY_HISTORY', 'DATA_TRANSFER_HISTORY',
            'DATABASE_STORAGE_USAGE_HISTORY', 'LISTING_AUTO_FULFILLMENT_USAGE_HISTORY',
            'MARKETPLACE_DISBURSEMENT_REPORT', 'MARKETPLACE_PAID_USAGE_DAILY',
            'MARKETPLACE_PURCHASE_EVENTS_DAILY', 'MATERIALIZED_VIEW_REFRESH_HISTORY',
            'METERING_DAILY_HISTORY', 'MONETIZED_USAGE_DAILY',
            'ORGANIZATION_USAGE_STORAGE_HISTORY', 'PIPE_USAGE_HISTORY',
            'QUERY_ACCELERATION_HISTORY', 'RATE_SHEET_DAILY', 'REMAINING_BALANCE_DAILY',
            'REPLICATION_GROUP_REFRESH_HISTORY', 'REPLICATION_GROUP_USAGE_HISTORY',
            'REPLICATION_USAGE_HISTORY', 'SEARCH_OPTIMIZATION_HISTORY',
            'STAGE_STORAGE_USAGE_HISTORY', 'STORAGE_DAILY_HISTORY',
            'USAGE_IN_CURRENCY_DAILY', 'WAREHOUSE_METERING_HISTORY'
        ) THEN 'STANDARD'
        ELSE 'PREMIUM'
    END AS view_tier
FROM SNOWFLAKE.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'ORGANIZATION_USAGE';


-- =============================================================================
-- STEP 2: Define file-to-view dependency map
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _file_view_dependencies AS
SELECT * FROM (VALUES
    -- 02_query_health
    ('02_query_health/top_performance_issues.sql',       'QUERY_INSIGHTS'),
    ('02_query_health/warehouse_queuing_hotspots.sql',   'WAREHOUSE_LOAD_HISTORY'),
    ('02_query_health/warehouse_queuing_correlation.sql', 'WAREHOUSE_LOAD_HISTORY'),
    ('02_query_health/warehouse_queuing_correlation.sql', 'QUERY_HISTORY'),
    ('02_query_health/warehouse_cost_benchmark.sql',     'QUERY_HISTORY'),
    ('02_query_health/warehouse_cost_benchmark.sql',     'WAREHOUSE_METERING_HISTORY'),
    ('02_query_health/top_slow_queries.sql',             'QUERY_HISTORY'),
    ('02_query_health/sql_anti_patterns.sql',            'QUERY_INSIGHTS'),
    ('02_query_health/sql_anti_patterns.sql',            'QUERY_HISTORY'),
    -- 03_billing_and_cost
    ('03_billing_and_cost/storage_benchmark.sql',        'DATABASE_STORAGE_USAGE_HISTORY'),
    ('03_billing_and_cost/storage_benchmark.sql',        'STAGE_STORAGE_USAGE_HISTORY'),
    ('03_billing_and_cost/cost_drivers_by_service.sql',  'METERING_DAILY_HISTORY'),
    ('03_billing_and_cost/cost_allocation.sql',          'WAREHOUSE_METERING_HISTORY'),
    ('03_billing_and_cost/cost_allocation.sql',          'METERING_DAILY_HISTORY'),
    ('03_billing_and_cost/cost_anomaly_detection.sql',   'METERING_DAILY_HISTORY'),
    ('03_billing_and_cost/month_over_month_comparison.sql', 'METERING_DAILY_HISTORY'),
    -- 04_security_and_users
    ('04_security_and_users/dormant_users.sql',          'USERS'),
    ('04_security_and_users/dormant_users.sql',          'LOGIN_HISTORY'),
    ('04_security_and_users/inactive_accounts.sql',      'LOGIN_HISTORY'),
    ('04_security_and_users/inactive_accounts.sql',      'METERING_DAILY_HISTORY'),
    ('04_security_and_users/churn_risk_model.sql',       'LOGIN_HISTORY'),
    ('04_security_and_users/churn_risk_model.sql',       'METERING_DAILY_HISTORY'),
    -- 05_optimization_roadmap
    ('05_optimization_roadmap/credit_efficiency_outliers.sql', 'WAREHOUSE_METERING_HISTORY'),
    ('05_optimization_roadmap/credit_efficiency_outliers.sql', 'QUERY_HISTORY'),
    ('05_optimization_roadmap/technical_debt_predictor.sql',   'QUERY_HISTORY'),
    ('05_optimization_roadmap/technical_debt_predictor.sql',   'LOGIN_HISTORY'),
    ('05_optimization_roadmap/churn_cost_drivers.sql',         'LOGIN_HISTORY'),
    ('05_optimization_roadmap/churn_cost_drivers.sql',         'METERING_DAILY_HISTORY'),
    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'QUERY_HISTORY'),
    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'WAREHOUSE_METERING_HISTORY'),
    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'QUERY_INSIGHTS')
) AS t(file_path, required_view);


-- =============================================================================
-- STEP 3: View inventory report
-- =============================================================================

SELECT
    view_tier,
    COUNT(*) AS view_count,
    LISTAGG(view_name, ', ') WITHIN GROUP (ORDER BY view_name) AS views
FROM _available_views
GROUP BY view_tier
ORDER BY view_tier;


-- =============================================================================
-- STEP 4: Auto-categorize each file
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _file_accessibility AS
SELECT
    d.file_path,
    COUNT(d.required_view)                                            AS views_required,
    COUNT(a.view_name)                                                AS views_available,
    CASE
        WHEN COUNT(a.view_name) = COUNT(d.required_view) THEN 'EXECUTABLE'
        WHEN COUNT(a.view_name) > 0                       THEN 'PARTIAL'
        ELSE 'NOT_AVAILABLE'
    END                                                               AS accessibility,
    LISTAGG(
        CASE WHEN a.view_name IS NULL THEN d.required_view END, ', '
    )                                                                 AS missing_views,
    LISTAGG(
        CASE WHEN a.view_name IS NOT NULL THEN d.required_view END, ', '
    )                                                                 AS available_views
FROM _file_view_dependencies d
LEFT JOIN _available_views a ON d.required_view = a.view_name
GROUP BY d.file_path;

-- Full accessibility matrix
SELECT
    accessibility,
    file_path,
    views_required,
    views_available,
    missing_views,
    available_views
FROM _file_accessibility
ORDER BY
    CASE accessibility
        WHEN 'EXECUTABLE' THEN 1
        WHEN 'PARTIAL' THEN 2
        WHEN 'NOT_AVAILABLE' THEN 3
    END,
    file_path;


-- =============================================================================
-- STEP 5: Summary statistics
-- =============================================================================

SELECT
    accessibility,
    COUNT(*) AS file_count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM _file_accessibility), 1) AS pct_of_total
FROM _file_accessibility
GROUP BY accessibility
ORDER BY CASE accessibility WHEN 'EXECUTABLE' THEN 1 WHEN 'PARTIAL' THEN 2 ELSE 3 END;


-- =============================================================================
-- STEP 6: Column-level validation for EXECUTABLE files
-- =============================================================================
-- Verifies that key columns exist in the views used by EXECUTABLE files.

CREATE OR REPLACE TEMPORARY TABLE _column_checks AS
SELECT * FROM (VALUES
    ('METERING_DAILY_HISTORY', 'CREDITS_USED'),
    ('METERING_DAILY_HISTORY', 'CREDITS_BILLED'),
    ('METERING_DAILY_HISTORY', 'SERVICE_TYPE'),
    ('METERING_DAILY_HISTORY', 'USAGE_DATE'),
    ('METERING_DAILY_HISTORY', 'ACCOUNT_NAME'),
    ('WAREHOUSE_METERING_HISTORY', 'CREDITS_USED'),
    ('WAREHOUSE_METERING_HISTORY', 'CREDITS_USED_COMPUTE'),
    ('WAREHOUSE_METERING_HISTORY', 'CREDITS_USED_CLOUD_SERVICES'),
    ('WAREHOUSE_METERING_HISTORY', 'START_TIME'),
    ('WAREHOUSE_METERING_HISTORY', 'WAREHOUSE_NAME'),
    ('WAREHOUSE_METERING_HISTORY', 'ACCOUNT_NAME'),
    ('DATABASE_STORAGE_USAGE_HISTORY', 'AVERAGE_DATABASE_BYTES'),
    ('DATABASE_STORAGE_USAGE_HISTORY', 'AVERAGE_FAILSAFE_BYTES'),
    ('DATABASE_STORAGE_USAGE_HISTORY', 'USAGE_DATE'),
    ('DATABASE_STORAGE_USAGE_HISTORY', 'ACCOUNT_NAME'),
    ('STAGE_STORAGE_USAGE_HISTORY', 'AVERAGE_STAGE_BYTES'),
    ('STAGE_STORAGE_USAGE_HISTORY', 'USAGE_DATE'),
    ('STAGE_STORAGE_USAGE_HISTORY', 'ACCOUNT_NAME')
) AS t(view_name, required_column);

SELECT
    cc.view_name,
    cc.required_column,
    CASE WHEN c.column_name IS NOT NULL THEN 'FOUND' ELSE 'MISSING' END AS status
FROM _column_checks cc
LEFT JOIN SNOWFLAKE.INFORMATION_SCHEMA.COLUMNS c
  ON c.table_schema = 'ORGANIZATION_USAGE'
  AND c.table_name = cc.view_name
  AND c.column_name = cc.required_column
ORDER BY cc.view_name, cc.required_column;


-- =============================================================================
-- STEP 7: Generate executable file list (for use by run_executable_queries.sql)
-- =============================================================================

SELECT file_path
FROM _file_accessibility
WHERE accessibility = 'EXECUTABLE'
ORDER BY file_path;


-- Cleanup
DROP TABLE IF EXISTS _available_views;
DROP TABLE IF EXISTS _file_view_dependencies;
DROP TABLE IF EXISTS _column_checks;
-- Keep _file_accessibility for use by companion scripts
