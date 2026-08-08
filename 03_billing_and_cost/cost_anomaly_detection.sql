-- Detect cost anomalies by comparing current month to rolling 90-day baseline with z-scores
--
-- =============================================================================
-- COST ANOMALY DETECTION — CURRENT MONTH VS ROLLING 90-DAY AVERAGE
-- =============================================================================
-- Description:
--   Compares current month-to-date credit usage per service_type and account
--   against the rolling 90-day daily average. Flags anomalies using z-scores
--   and severity tiers. Includes projected month-end cost at current run rate.
--
-- Prerequisites:
--   - ORGADMIN role (standard view)
--
-- Views: METERING_DAILY_HISTORY (Standard)
-- Primary time filter: usage_date
-- Lookback: 90 days baseline + current MTD
-- =============================================================================

WITH rolling_baseline AS (
    SELECT
        account_name,
        service_type,
        ROUND(AVG(credits_used), 4)                                  AS avg_daily_credits,
        ROUND(STDDEV(credits_used), 4)                               AS stddev_daily_credits,
        COUNT(*)                                                     AS baseline_days
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name, service_type
),
current_month AS (
    SELECT
        account_name,
        service_type,
        ROUND(SUM(credits_used), 2)                                  AS mtd_credits,
        COUNT(DISTINCT usage_date)                                   AS days_elapsed,
        ROUND(AVG(credits_used), 4)                                  AS avg_daily_credits_mtd
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATE_TRUNC('month', CURRENT_DATE())
      AND usage_date < CURRENT_DATE()
    GROUP BY account_name, service_type
)
SELECT
    c.account_name,
    c.service_type,
    c.mtd_credits,
    c.days_elapsed                                                   AS mtd_days,
    c.avg_daily_credits_mtd,
    b.avg_daily_credits                                              AS baseline_avg_daily,
    b.stddev_daily_credits                                           AS baseline_stddev,
    ROUND(
        (c.avg_daily_credits_mtd - b.avg_daily_credits)
        * 100.0 / NULLIF(b.avg_daily_credits, 0), 1
    )                                                                AS pct_change_vs_baseline,
    ROUND(
        (c.avg_daily_credits_mtd - b.avg_daily_credits)
        / NULLIF(b.stddev_daily_credits, 0), 2
    )                                                                AS z_score,
    CASE
        WHEN b.avg_daily_credits = 0 AND c.avg_daily_credits_mtd > 0 THEN 'NEW_COST'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 2.0     THEN 'CRITICAL_SPIKE'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 1.5     THEN 'HIGH_ANOMALY'
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 1.25    THEN 'MODERATE_INCREASE'
        WHEN c.avg_daily_credits_mtd < b.avg_daily_credits * 0.5     THEN 'SIGNIFICANT_DROP'
        ELSE 'NORMAL'
    END                                                              AS anomaly_status,
    ROUND(
        c.avg_daily_credits_mtd * DAY(LAST_DAY(CURRENT_DATE())), 2
    )                                                                AS projected_month_total,
    ROUND(
        b.avg_daily_credits * DAY(LAST_DAY(CURRENT_DATE())), 2
    )                                                                AS expected_month_total
FROM current_month c
JOIN rolling_baseline b
  ON c.account_name = b.account_name
  AND c.service_type = b.service_type
WHERE c.avg_daily_credits_mtd > b.avg_daily_credits * 1.25
   OR c.avg_daily_credits_mtd < b.avg_daily_credits * 0.5
   OR b.avg_daily_credits = 0
ORDER BY
    CASE
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 2.0 THEN 1
        WHEN c.avg_daily_credits_mtd > b.avg_daily_credits * 1.5 THEN 2
        WHEN b.avg_daily_credits = 0                              THEN 3
        WHEN c.avg_daily_credits_mtd < b.avg_daily_credits * 0.5 THEN 4
        ELSE 5
    END,
    (c.avg_daily_credits_mtd - b.avg_daily_credits) DESC;
