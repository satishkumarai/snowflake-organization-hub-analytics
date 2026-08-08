-- Execute all accessible queries, materialize results, and generate actionable summary report
--
-- =============================================================================
-- RUN EXECUTABLE QUERIES — MATERIALIZE & REPORT
-- =============================================================================
-- Description:
--   Runs all EXECUTABLE queries from the current account (based on available
--   views), stores results in temporary tables, and produces a unified summary
--   showing which optimization candidates are actionable today vs. blocked
--   by premium view access.
--
-- Prerequisites:
--   - Run generate_accessibility_matrix.sql first (creates _file_accessibility)
--   - ORGADMIN or ACCOUNTADMIN role
--   - A warehouse for execution
--   - A database context for temporary tables
--
-- Output tables:
--   _result_cost_drivers        — Cost by service type per account
--   _result_cost_anomalies      — Current month anomalies vs 90-day baseline
--   _result_storage_benchmark   — Storage footprint per account
--   _result_cost_allocation     — Warehouse credit allocation
--   _result_mom_comparison      — Month-over-month spend variance
--   _execution_report           — Summary of what ran and what's blocked
-- =============================================================================


-- =============================================================================
-- SETUP
-- =============================================================================

SET run_timestamp = CURRENT_TIMESTAMP();


-- =============================================================================
-- QUERY 1: Cost Drivers by Service Type (cost_drivers_by_service.sql)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _result_cost_drivers AS
SELECT
    account_name,
    service_type,
    ROUND(SUM(credits_used), 2)                                      AS total_credits,
    ROUND(AVG(credits_used), 4)                                      AS avg_daily_credits,
    ROUND(SUM(credits_used) * 100.0 / NULLIF(
        SUM(SUM(credits_used)) OVER (), 0
    ), 2)                                                             AS pct_of_org_total,
    ROUND(SUM(credits_used) * 100.0 / NULLIF(
        SUM(SUM(credits_used)) OVER (PARTITION BY account_name), 0
    ), 2)                                                             AS pct_of_account_total
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND usage_date < CURRENT_DATE()
GROUP BY account_name, service_type;


-- =============================================================================
-- QUERY 2: Cost Anomaly Detection (cost_anomaly_detection.sql)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _result_cost_anomalies AS
WITH rolling_baseline AS (
    SELECT
        account_name, service_type,
        ROUND(AVG(credits_used), 4) AS avg_daily_credits,
        ROUND(STDDEV(credits_used), 4) AS stddev_daily_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name, service_type
),
current_month AS (
    SELECT
        account_name, service_type,
        ROUND(SUM(credits_used), 2) AS mtd_credits,
        COUNT(DISTINCT usage_date) AS days_elapsed,
        ROUND(AVG(credits_used), 4) AS avg_daily_credits_mtd
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATE_TRUNC('month', CURRENT_DATE())
      AND usage_date < CURRENT_DATE()
    GROUP BY account_name, service_type
)
SELECT
    c.account_name, c.service_type, c.mtd_credits,
    c.days_elapsed AS mtd_days, c.avg_daily_credits_mtd,
    b.avg_daily_credits AS baseline_avg_daily,
    ROUND((c.avg_daily_credits_mtd - b.avg_daily_credits) * 100.0
          / NULLIF(b.avg_daily_credits, 0), 1) AS pct_change_vs_baseline,
    ROUND((c.avg_daily_credits_mtd - b.avg_daily_credits)
          / NULLIF(b.stddev_daily_credits, 0), 2) AS z_score,
    CASE
        WHEN b.avg_daily_credits = 0 AND c.avg_daily_credits_mtd > 0 THEN 'NEW_COST'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 2.0     THEN 'CRITICAL_SPIKE'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 1.5     THEN 'HIGH_ANOMALY'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 1.25    THEN 'MODERATE_INCREASE'
        WHEN c.avg_daily_credits_mtd < b.avg_daily_credits * 0.5     THEN 'SIGNIFICANT_DROP'
        ELSE 'NORMAL'
    END AS anomaly_status
FROM current_month c
JOIN rolling_baseline b ON c.account_name = b.account_name AND c.service_type = b.service_type
WHERE c.avg_daily_credits_mtd > b.avg_daily_credits * 1.25
   OR c.avg_daily_credits_mtd < b.avg_daily_credits * 0.5
   OR b.avg_daily_credits = 0;


-- =============================================================================
-- QUERY 3: Storage Benchmark (storage_benchmark.sql)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _result_storage_benchmark AS
WITH db_storage AS (
    SELECT account_name,
           AVG(average_database_bytes) AS avg_db_bytes,
           AVG(average_failsafe_bytes) AS avg_failsafe_bytes
    FROM SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE()) AND usage_date < CURRENT_DATE()
    GROUP BY account_name
),
stage_storage AS (
    SELECT account_name, AVG(average_stage_bytes) AS avg_stage_bytes
    FROM SNOWFLAKE.ORGANIZATION_USAGE.STAGE_STORAGE_USAGE_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE()) AND usage_date < CURRENT_DATE()
    GROUP BY account_name
)
SELECT
    COALESCE(d.account_name, s.account_name) AS account_name,
    ROUND(COALESCE(d.avg_db_bytes, 0) / POWER(1024, 4), 4) AS avg_database_tb,
    ROUND(COALESCE(d.avg_failsafe_bytes, 0) / POWER(1024, 4), 4) AS avg_failsafe_tb,
    ROUND(COALESCE(s.avg_stage_bytes, 0) / POWER(1024, 4), 4) AS avg_stage_tb,
    ROUND((COALESCE(d.avg_db_bytes, 0) + COALESCE(d.avg_failsafe_bytes, 0)
           + COALESCE(s.avg_stage_bytes, 0)) / POWER(1024, 4), 4) AS total_storage_tb
FROM db_storage d
FULL OUTER JOIN stage_storage s ON d.account_name = s.account_name;


-- =============================================================================
-- QUERY 4: Cost Allocation (cost_allocation.sql)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _result_cost_allocation AS
SELECT
    account_name, warehouse_name,
    ROUND(SUM(credits_used), 2) AS compute_credits,
    ROUND(SUM(credits_used_cloud_services), 4) AS cloud_services_credits,
    ROUND(SUM(credits_used_compute), 2) AS pure_compute_credits,
    ROUND(SUM(credits_used) + SUM(credits_used_cloud_services), 2) AS total_credits
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATEADD(day, -90, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name;


-- =============================================================================
-- QUERY 5: Month-over-Month Comparison (month_over_month_comparison.sql)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _result_mom_comparison AS
WITH current_m AS (
    SELECT account_name, ROUND(SUM(credits_used), 2) AS current_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name
),
prior_m AS (
    SELECT account_name, ROUND(SUM(credits_used), 2) AS prior_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -2, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
    GROUP BY account_name
)
SELECT
    COALESCE(c.account_name, p.account_name) AS account_name,
    COALESCE(p.prior_credits, 0) AS prior_month_credits,
    COALESCE(c.current_credits, 0) AS current_month_credits,
    ROUND(COALESCE(c.current_credits, 0) - COALESCE(p.prior_credits, 0), 2) AS absolute_change,
    ROUND((COALESCE(c.current_credits, 0) - COALESCE(p.prior_credits, 0))
          * 100.0 / NULLIF(COALESCE(p.prior_credits, 0), 0), 1) AS pct_change,
    CASE
        WHEN p.prior_credits IS NULL OR p.prior_credits = 0 THEN 'NEW_SPEND'
        WHEN c.current_credits > p.prior_credits * 1.5      THEN 'SPIKE'
        WHEN c.current_credits > p.prior_credits * 1.2      THEN 'INCREASE'
        WHEN c.current_credits < p.prior_credits * 0.5      THEN 'SIGNIFICANT_DROP'
        WHEN c.current_credits < p.prior_credits * 0.8      THEN 'DECREASE'
        ELSE 'STABLE'
    END AS variance_status
FROM current_m c
FULL OUTER JOIN prior_m p ON c.account_name = p.account_name;


-- =============================================================================
-- EXECUTION REPORT: What ran, what's blocked
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _execution_report AS
SELECT * FROM (VALUES
    ('03_billing_and_cost/cost_drivers_by_service.sql',  'EXECUTED', '_result_cost_drivers'),
    ('03_billing_and_cost/cost_anomaly_detection.sql',   'EXECUTED', '_result_cost_anomalies'),
    ('03_billing_and_cost/storage_benchmark.sql',        'EXECUTED', '_result_storage_benchmark'),
    ('03_billing_and_cost/cost_allocation.sql',          'EXECUTED', '_result_cost_allocation'),
    ('03_billing_and_cost/month_over_month_comparison.sql', 'EXECUTED', '_result_mom_comparison'),
    ('02_query_health/top_performance_issues.sql',       'BLOCKED', 'Requires QUERY_INSIGHTS (premium)'),
    ('02_query_health/warehouse_queuing_hotspots.sql',   'BLOCKED', 'Requires WAREHOUSE_LOAD_HISTORY (premium)'),
    ('02_query_health/warehouse_queuing_correlation.sql', 'BLOCKED', 'Requires WAREHOUSE_LOAD_HISTORY + QUERY_HISTORY (premium)'),
    ('02_query_health/warehouse_cost_benchmark.sql',     'BLOCKED', 'Requires QUERY_HISTORY (premium)'),
    ('02_query_health/top_slow_queries.sql',             'BLOCKED', 'Requires QUERY_HISTORY (premium)'),
    ('02_query_health/sql_anti_patterns.sql',            'BLOCKED', 'Requires QUERY_INSIGHTS + QUERY_HISTORY (premium)'),
    ('04_security_and_users/dormant_users.sql',          'BLOCKED', 'Requires USERS + LOGIN_HISTORY (premium)'),
    ('04_security_and_users/inactive_accounts.sql',      'BLOCKED', 'Requires LOGIN_HISTORY (premium)'),
    ('04_security_and_users/churn_risk_model.sql',       'BLOCKED', 'Requires LOGIN_HISTORY (premium)'),
    ('05_optimization_roadmap/credit_efficiency_outliers.sql', 'BLOCKED', 'Requires QUERY_HISTORY (premium)'),
    ('05_optimization_roadmap/technical_debt_predictor.sql',   'BLOCKED', 'Requires QUERY_HISTORY + LOGIN_HISTORY (premium)'),
    ('05_optimization_roadmap/churn_cost_drivers.sql',         'BLOCKED', 'Requires LOGIN_HISTORY (premium)'),
    ('05_optimization_roadmap/prioritized_remediation_roadmap.sql', 'BLOCKED', 'Requires QUERY_HISTORY + QUERY_INSIGHTS (premium)')
) AS t(file_path, execution_status, result_location);


-- =============================================================================
-- SUMMARY REPORTS
-- =============================================================================

-- Report 1: Execution summary
SELECT
    execution_status,
    COUNT(*) AS file_count,
    LISTAGG(file_path, CHR(10)) WITHIN GROUP (ORDER BY file_path) AS files
FROM _execution_report
GROUP BY execution_status;

-- Report 2: Cost drivers (top 10 by spend)
SELECT * FROM _result_cost_drivers
ORDER BY total_credits DESC
LIMIT 10;

-- Report 3: Active anomalies
SELECT * FROM _result_cost_anomalies
ORDER BY CASE anomaly_status
    WHEN 'CRITICAL_SPIKE' THEN 1 WHEN 'HIGH_ANOMALY' THEN 2
    WHEN 'NEW_COST' THEN 3 ELSE 4 END
LIMIT 10;

-- Report 4: Storage by account
SELECT * FROM _result_storage_benchmark
ORDER BY total_storage_tb DESC
LIMIT 10;

-- Report 5: Top cost warehouses
SELECT * FROM _result_cost_allocation
ORDER BY total_credits DESC
LIMIT 10;

-- Report 6: MoM variance (non-stable only)
SELECT * FROM _result_mom_comparison
WHERE variance_status != 'STABLE'
ORDER BY ABS(absolute_change) DESC
LIMIT 10;

-- Report 7: Actionable optimization candidates from EXECUTED queries
SELECT
    'COST_ANOMALY' AS category,
    account_name,
    service_type AS target,
    anomaly_status AS finding,
    'Review ' || service_type || ' — ' || pct_change_vs_baseline || '% above baseline' AS recommendation,
    mtd_credits AS current_impact,
    'ACTIONABLE_TODAY' AS status
FROM _result_cost_anomalies
WHERE anomaly_status IN ('CRITICAL_SPIKE', 'HIGH_ANOMALY')
UNION ALL
SELECT
    'COST_VARIANCE' AS category,
    account_name,
    'Account-level spend' AS target,
    variance_status AS finding,
    'Investigate ' || pct_change || '% MoM change (' || absolute_change || ' credits)' AS recommendation,
    current_month_credits AS current_impact,
    'ACTIONABLE_TODAY' AS status
FROM _result_mom_comparison
WHERE variance_status IN ('SPIKE', 'SIGNIFICANT_DROP')
UNION ALL
SELECT
    'STORAGE_REVIEW' AS category,
    account_name,
    'Total storage' AS target,
    'HIGH_STORAGE' AS finding,
    'Review storage — ' || total_storage_tb || ' TB total (includes failsafe)' AS recommendation,
    total_storage_tb * 23 AS current_impact,  -- ~$23/TB/month estimate
    'ACTIONABLE_TODAY' AS status
FROM _result_storage_benchmark
WHERE total_storage_tb > 1
ORDER BY current_impact DESC;
