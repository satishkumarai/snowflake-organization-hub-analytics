-- Churn risk model correlating declining login frequency with rising per-user costs
--
-- =============================================================================
-- CHURN RISK MODEL
-- =============================================================================
-- Description:
--   Compares active user counts and login frequency over 3 months, overlays
--   cost trends, and scores accounts: ABANDONED, HIGH_CHURN_RISK,
--   MODERATE_CHURN_RISK, LOW_CHURN_RISK, GROWING, or STABLE.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SECURITY_VIEWER + USAGE_VIEWER
--   - Premium views for LOGIN_HISTORY; standard for METERING_DAILY_HISTORY
--
-- Views: LOGIN_HISTORY (Premium) + METERING_DAILY_HISTORY (Standard)
-- Primary time filter: event_timestamp / usage_date
-- Lookback: 3 months
-- =============================================================================

-- Monthly login trends per account with cost overlay
WITH monthly_logins AS (
    SELECT
        account_name,
        DATE_TRUNC('month', event_timestamp)                         AS login_month,
        COUNT(CASE WHEN is_success = 'YES' THEN 1 END)              AS successful_logins,
        COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
      AND event_timestamp < DATE_TRUNC('month', CURRENT_TIMESTAMP())
    GROUP BY account_name, login_month
),
monthly_cost AS (
    SELECT
        account_name,
        DATE_TRUNC('month', usage_date)                              AS cost_month,
        ROUND(SUM(credits_used), 2)                                  AS monthly_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name, cost_month
)
SELECT
    l.account_name,
    l.login_month,
    l.successful_logins,
    l.active_users,
    c.monthly_credits,
    ROUND(c.monthly_credits / NULLIF(l.active_users, 0), 2)         AS credits_per_active_user,
    LAG(l.active_users) OVER (
        PARTITION BY l.account_name ORDER BY l.login_month
    )                                                                AS prev_month_users,
    ROUND(
        (l.active_users - LAG(l.active_users) OVER (
            PARTITION BY l.account_name ORDER BY l.login_month
        )) * 100.0 / NULLIF(
            LAG(l.active_users) OVER (
                PARTITION BY l.account_name ORDER BY l.login_month
            ), 0
        ), 1
    )                                                                AS user_growth_pct
FROM monthly_logins l
LEFT JOIN monthly_cost c
  ON l.account_name = c.account_name
  AND l.login_month = c.cost_month
ORDER BY l.account_name, l.login_month;


-- Churn risk scorecard
WITH month1 AS (
    SELECT
        account_name,
        COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
      AND event_timestamp < DATEADD(month, -2, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
    GROUP BY account_name
),
month3 AS (
    SELECT
        account_name,
        COUNT(DISTINCT CASE WHEN is_success = 'YES' THEN user_name END) AS active_users
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_TIMESTAMP()))
      AND event_timestamp < DATE_TRUNC('month', CURRENT_TIMESTAMP())
    GROUP BY account_name
),
cost_trend AS (
    SELECT
        account_name,
        ROUND(SUM(CASE
            WHEN usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
            THEN credits_used ELSE 0
        END), 2) AS recent_month_credits,
        ROUND(SUM(CASE
            WHEN usage_date >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_DATE()))
              AND usage_date < DATEADD(month, -2, DATE_TRUNC('month', CURRENT_DATE()))
            THEN credits_used ELSE 0
        END), 2) AS earliest_month_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name
)
SELECT
    COALESCE(m1.account_name, m3.account_name)                       AS account_name,
    COALESCE(m1.active_users, 0)                                     AS users_3_months_ago,
    COALESCE(m3.active_users, 0)                                     AS users_last_month,
    ROUND(
        (COALESCE(m3.active_users, 0) - COALESCE(m1.active_users, 0))
        * 100.0 / NULLIF(COALESCE(m1.active_users, 0), 0), 1
    )                                                                AS user_change_pct,
    ct.earliest_month_credits,
    ct.recent_month_credits,
    ROUND(
        (ct.recent_month_credits - ct.earliest_month_credits)
        * 100.0 / NULLIF(ct.earliest_month_credits, 0), 1
    )                                                                AS cost_change_pct,
    ROUND(ct.recent_month_credits / NULLIF(COALESCE(m3.active_users, 0), 0), 2) AS current_cost_per_user,
    ROUND(ct.earliest_month_credits / NULLIF(COALESCE(m1.active_users, 0), 0), 2) AS historical_cost_per_user,
    CASE
        WHEN COALESCE(m3.active_users, 0) = 0                        THEN 'ABANDONED'
        WHEN COALESCE(m3.active_users, 0) < COALESCE(m1.active_users, 0) * 0.5
             AND ct.recent_month_credits >= ct.earliest_month_credits THEN 'HIGH_CHURN_RISK'
        WHEN COALESCE(m3.active_users, 0) < COALESCE(m1.active_users, 0) * 0.7 THEN 'MODERATE_CHURN_RISK'
        WHEN COALESCE(m3.active_users, 0) < COALESCE(m1.active_users, 0) * 0.9 THEN 'LOW_CHURN_RISK'
        WHEN COALESCE(m3.active_users, 0) > COALESCE(m1.active_users, 0) * 1.2 THEN 'GROWING'
        ELSE 'STABLE'
    END                                                              AS churn_risk_status
FROM month1 m1
FULL OUTER JOIN month3 m3 ON m1.account_name = m3.account_name
LEFT JOIN cost_trend ct ON COALESCE(m1.account_name, m3.account_name) = ct.account_name
WHERE COALESCE(m1.active_users, 0) > 0
   OR COALESCE(m3.active_users, 0) > 0
ORDER BY
    CASE
        WHEN COALESCE(m3.active_users, 0) = 0 THEN 1
        WHEN COALESCE(m3.active_users, 0) < COALESCE(m1.active_users, 0) * 0.5 THEN 2
        WHEN COALESCE(m3.active_users, 0) < COALESCE(m1.active_users, 0) * 0.7 THEN 3
        ELSE 4
    END,
    ct.recent_month_credits DESC;
