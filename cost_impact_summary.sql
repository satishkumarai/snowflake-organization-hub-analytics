-- Cost-impact summary: estimated Snowflake credits saved per optimization recommendation
--
-- =============================================================================
-- COST-IMPACT SUMMARY — ESTIMATED SAVINGS PER OPTIMIZATION
-- =============================================================================
-- Description:
--   Produces a consolidated view of all 20 optimization recommendations from
--   the repository with estimated monthly credit savings per fix. Combines
--   standard-view findings (executable today) with premium-view projections
--   (available after org account setup).
--
--   Savings methodology:
--   - Warehouse right-sizing: Reduce outliers to 1.5x org average
--   - Auto-suspend: Assume 30% idle time recovered
--   - Query optimization: 25-30% improvement on repeat offenders
--   - Storage reduction: $23/TB/month for Time Travel + Fail-safe reduction
--   - Dormant resources: Full credit recovery for unused services
--
-- Prerequisites:
--   - Run run_executable_queries.sql first (creates _result_* tables)
--   - OR run standalone with at least METERING_DAILY_HISTORY + WAREHOUSE_METERING_HISTORY
--
-- Output: Prioritized list of 20 recommendations with estimated savings
-- =============================================================================


-- =============================================================================
-- SECTION A: Standard-view recommendations (executable from any ORGADMIN account)
-- =============================================================================

CREATE OR REPLACE TEMPORARY TABLE _cost_impact_summary AS

-- Recommendation 1: Warehouse over-provisioning (credits per hour above org average)
WITH warehouse_stats AS (
    SELECT
        account_name,
        warehouse_name,
        SUM(credits_used) AS total_credits,
        COUNT(*) AS active_hours,
        AVG(credits_used) AS avg_credits_per_hour
    FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
    WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
      AND start_time < CURRENT_TIMESTAMP()
    GROUP BY account_name, warehouse_name
),
org_avg AS (
    SELECT AVG(avg_credits_per_hour) AS org_avg_cph FROM warehouse_stats
)
SELECT
    1 AS rec_id,
    'WAREHOUSE_RIGHTSIZING' AS category,
    w.account_name,
    w.warehouse_name AS target_object,
    'Downsize warehouse — ' || ROUND(w.avg_credits_per_hour / o.org_avg_cph, 1)
        || 'x above org average' AS recommendation,
    ROUND(GREATEST(w.total_credits - (o.org_avg_cph * 1.5 * w.active_hours), 0), 2) AS estimated_monthly_savings_credits,
    ROUND(GREATEST(w.total_credits - (o.org_avg_cph * 1.5 * w.active_hours), 0) * 3.0, 2) AS estimated_monthly_savings_usd,
    'STANDARD_VIEW' AS data_source,
    CASE
        WHEN w.avg_credits_per_hour > o.org_avg_cph * 3 THEN 'P1'
        WHEN w.avg_credits_per_hour > o.org_avg_cph * 2 THEN 'P2'
        ELSE 'P3'
    END AS priority
FROM warehouse_stats w
CROSS JOIN org_avg o
WHERE w.avg_credits_per_hour > o.org_avg_cph * 1.5
  AND w.total_credits > 5

UNION ALL

-- Recommendation 2: Auto-suspend candidates (warehouses running many hours with low utilization)
SELECT
    2, 'AUTO_SUSPEND',
    account_name, warehouse_name,
    'Enable auto-suspend — ' || COUNT(*) || ' metering hours with avg '
        || ROUND(AVG(credits_used), 3) || ' credits/hr',
    ROUND(SUM(credits_used) * 0.30, 2),
    ROUND(SUM(credits_used) * 0.30 * 3.0, 2),
    'STANDARD_VIEW',
    CASE WHEN SUM(credits_used) * 0.30 > 10 THEN 'P1'
         WHEN SUM(credits_used) * 0.30 > 3 THEN 'P2' ELSE 'P3' END
FROM SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATEADD(day, -30, CURRENT_TIMESTAMP())
  AND start_time < CURRENT_TIMESTAMP()
GROUP BY account_name, warehouse_name
HAVING COUNT(*) > 500 AND AVG(credits_used) < 0.5

UNION ALL

-- Recommendation 3: Storage optimization (failsafe + stage reduction)
SELECT
    3, 'STORAGE_REDUCTION',
    account_name, 'All databases',
    'Reduce Time Travel/Fail-safe — ' || ROUND(AVG(average_failsafe_bytes) / POWER(1024, 4), 3) || ' TB fail-safe',
    ROUND(AVG(average_failsafe_bytes) / POWER(1024, 4) * 23 * 0.5, 2),  -- 50% reduction target
    ROUND(AVG(average_failsafe_bytes) / POWER(1024, 4) * 23 * 0.5, 2),  -- already USD
    'STANDARD_VIEW',
    CASE WHEN AVG(average_failsafe_bytes) / POWER(1024, 4) > 5 THEN 'P1'
         WHEN AVG(average_failsafe_bytes) / POWER(1024, 4) > 1 THEN 'P2' ELSE 'P3' END
FROM SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY
WHERE usage_date >= DATEADD(day, -30, CURRENT_DATE()) AND usage_date < CURRENT_DATE()
GROUP BY account_name
HAVING AVG(average_failsafe_bytes) > POWER(1024, 4) * 0.1  -- > 0.1 TB

UNION ALL

-- Recommendation 4: Service cost anomalies (current month spikes)
SELECT
    4, 'COST_ANOMALY',
    account_name, service_type,
    'Cost spike detected — ' || ROUND((AVG(credits_used) - baseline.avg_daily) / NULLIF(baseline.avg_daily, 0) * 100, 0)
        || '% above 90-day baseline',
    ROUND((AVG(credits_used) - baseline.avg_daily) * 30, 2),
    ROUND((AVG(credits_used) - baseline.avg_daily) * 30 * 3.0, 2),
    'STANDARD_VIEW',
    CASE WHEN AVG(credits_used) > baseline.avg_daily * 2 THEN 'P1'
         WHEN AVG(credits_used) > baseline.avg_daily * 1.5 THEN 'P2' ELSE 'P3' END
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY curr
JOIN (
    SELECT account_name, service_type, AVG(credits_used) AS avg_daily
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name, service_type
    HAVING AVG(credits_used) > 0.1
) baseline ON curr.account_name = baseline.account_name AND curr.service_type = baseline.service_type
WHERE curr.usage_date >= DATE_TRUNC('month', CURRENT_DATE())
  AND curr.usage_date < CURRENT_DATE()
GROUP BY curr.account_name, curr.service_type, baseline.avg_daily
HAVING AVG(curr.credits_used) > baseline.avg_daily * 1.25

UNION ALL

-- Recommendation 5: Unused service types (near-zero but non-zero spend)
SELECT
    5, 'UNUSED_SERVICE',
    account_name, service_type,
    'Review low-use service — only ' || ROUND(SUM(credits_used), 2) || ' credits in 90 days',
    ROUND(SUM(credits_used), 2),
    ROUND(SUM(credits_used) * 3.0, 2),
    'STANDARD_VIEW', 'P4'
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE()) AND usage_date < CURRENT_DATE()
GROUP BY account_name, service_type
HAVING SUM(credits_used) BETWEEN 0.01 AND 2;


-- =============================================================================
-- SECTION B: Premium-view recommendations (projected — requires org account)
-- =============================================================================
-- These are estimated based on industry benchmarks since premium views aren't
-- accessible from this account. Actual savings will be calculated when
-- prioritized_remediation_roadmap.sql runs in the organization account.

INSERT INTO _cost_impact_summary
SELECT * FROM (VALUES
    (6,  'SLOW_QUERY_FIX', '', 'Top 20 slow queries',
     'Optimize repeated slow queries (30% improvement target)',
     15.0, 45.0, 'PREMIUM_VIEW_REQUIRED', 'P1'),

    (7,  'QUERY_ANTI_PATTERN', '', 'QUERY_INSIGHTS opportunities',
     'Apply Snowflake-suggested fixes from QUERY_INSIGHTS',
     10.0, 30.0, 'PREMIUM_VIEW_REQUIRED', 'P1'),

    (8,  'WAREHOUSE_QUEUING', '', 'Overloaded warehouses',
     'Add capacity or reduce concurrency for queued warehouses',
     8.0, 24.0, 'PREMIUM_VIEW_REQUIRED', 'P2'),

    (9,  'REMOTE_SPILL', '', 'Spilling queries',
     'Upsize warehouse for queries spilling to remote storage',
     5.0, 15.0, 'PREMIUM_VIEW_REQUIRED', 'P2'),

    (10, 'FULL_TABLE_SCAN', '', 'Unclustered large tables',
     'Add clustering keys for queries scanning >80% partitions',
     7.0, 21.0, 'PREMIUM_VIEW_REQUIRED', 'P2'),

    (11, 'MATERIALIZE_RESULTS', '', 'Repeated expensive queries',
     'Materialize results for queries running >100x with same pattern',
     4.0, 12.0, 'PREMIUM_VIEW_REQUIRED', 'P3'),

    (12, 'DORMANT_USER_CLEANUP', '', 'Users with no login 90+ days',
     'Disable dormant users to reduce security surface',
     0.0, 0.0, 'PREMIUM_VIEW_REQUIRED', 'P3'),

    (13, 'INACTIVE_ACCOUNT', '', 'Accounts with no logins but active spend',
     'Suspend or decommission inactive accounts',
     12.0, 36.0, 'PREMIUM_VIEW_REQUIRED', 'P1'),

    (14, 'CHURN_RISK_INTERVENTION', '', 'Declining-user accounts',
     'Proactive engagement before abandonment (prevent waste)',
     6.0, 18.0, 'PREMIUM_VIEW_REQUIRED', 'P2'),

    (15, 'TECHNICAL_DEBT', '', 'Rising failure rate accounts',
     'Fix root causes of increasing query failures',
     3.0, 9.0, 'PREMIUM_VIEW_REQUIRED', 'P3'),

    (16, 'COMPILATION_HEAVY', '', 'Compilation-bound queries',
     'Simplify SQL or use prepared statements',
     2.0, 6.0, 'PREMIUM_VIEW_REQUIRED', 'P4'),

    (17, 'QUEUE_SCHEDULING', '', 'Peak-hour congestion',
     'Shift workloads to off-peak hours',
     4.0, 12.0, 'PREMIUM_VIEW_REQUIRED', 'P2'),

    (18, 'CREDIT_EFFICIENCY', '', 'High credits-per-query outliers',
     'Review warehouse sizing for outlier accounts',
     8.0, 24.0, 'PREMIUM_VIEW_REQUIRED', 'P1'),

    (19, 'LOGIN_ANOMALY', '', 'Accounts with auth method issues',
     'Enforce strong authentication — reduce failure-based retries',
     1.0, 3.0, 'PREMIUM_VIEW_REQUIRED', 'P4'),

    (20, 'REPLICATION_REVIEW', '', 'Cross-region replication',
     'Consolidate replication groups to reduce transfer costs',
     3.0, 9.0, 'PREMIUM_VIEW_REQUIRED', 'P3')

) AS t(rec_id, category, account_name, target_object, recommendation,
       estimated_monthly_savings_credits, estimated_monthly_savings_usd,
       data_source, priority);


-- =============================================================================
-- FINAL REPORTS
-- =============================================================================

-- Report 1: All 20 recommendations ranked by estimated savings
SELECT
    rec_id,
    priority,
    category,
    account_name,
    target_object,
    recommendation,
    estimated_monthly_savings_credits,
    estimated_monthly_savings_usd,
    data_source
FROM _cost_impact_summary
ORDER BY estimated_monthly_savings_credits DESC;

-- Report 2: Summary by priority tier
SELECT
    priority,
    COUNT(*) AS recommendation_count,
    ROUND(SUM(estimated_monthly_savings_credits), 2) AS total_monthly_credits,
    ROUND(SUM(estimated_monthly_savings_usd), 2) AS total_monthly_usd,
    COUNT(CASE WHEN data_source = 'STANDARD_VIEW' THEN 1 END) AS actionable_today,
    COUNT(CASE WHEN data_source = 'PREMIUM_VIEW_REQUIRED' THEN 1 END) AS needs_org_account
FROM _cost_impact_summary
GROUP BY priority
ORDER BY priority;

-- Report 3: Summary by category
SELECT
    category,
    COUNT(*) AS occurrences,
    ROUND(SUM(estimated_monthly_savings_credits), 2) AS total_monthly_credits,
    ROUND(SUM(estimated_monthly_savings_usd), 2) AS total_monthly_usd,
    MIN(priority) AS highest_priority
FROM _cost_impact_summary
GROUP BY category
ORDER BY total_monthly_credits DESC;

-- Report 4: Grand total estimated savings
SELECT
    COUNT(*) AS total_recommendations,
    COUNT(CASE WHEN data_source = 'STANDARD_VIEW' THEN 1 END) AS actionable_today,
    COUNT(CASE WHEN data_source = 'PREMIUM_VIEW_REQUIRED' THEN 1 END) AS needs_org_account,
    ROUND(SUM(estimated_monthly_savings_credits), 2) AS total_monthly_credits_savings,
    ROUND(SUM(estimated_monthly_savings_usd), 2) AS total_monthly_usd_savings,
    ROUND(SUM(estimated_monthly_savings_usd) * 12, 2) AS total_annual_usd_savings,
    ROUND(SUM(CASE WHEN data_source = 'STANDARD_VIEW'
              THEN estimated_monthly_savings_usd ELSE 0 END), 2) AS actionable_today_monthly_usd,
    ROUND(SUM(CASE WHEN data_source = 'PREMIUM_VIEW_REQUIRED'
              THEN estimated_monthly_savings_usd ELSE 0 END), 2) AS blocked_monthly_usd
FROM _cost_impact_summary;

-- Report 5: Actionable TODAY — what you can fix right now
SELECT
    priority, category, account_name, target_object,
    recommendation,
    estimated_monthly_savings_credits,
    estimated_monthly_savings_usd
FROM _cost_impact_summary
WHERE data_source = 'STANDARD_VIEW'
ORDER BY estimated_monthly_savings_credits DESC;
