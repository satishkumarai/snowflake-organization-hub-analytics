-- Identify inactive accounts with ongoing costs using LOGIN_HISTORY and METERING_DAILY_HISTORY
--
-- =============================================================================
-- INACTIVE ACCOUNTS CORRELATED WITH COST DRIVERS
-- =============================================================================
-- Description:
--   Uses LOGIN_HISTORY to identify accounts with minimal or no login activity,
--   then correlates with METERING_DAILY_HISTORY to find accounts that still
--   consume credits despite low usage — prime optimization candidates.
--
-- Prerequisites:
--   - GLOBALORGADMIN or SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER + USAGE_VIEWER
--   - Premium views for LOGIN_HISTORY; standard for METERING_DAILY_HISTORY
--
-- Views: LOGIN_HISTORY (Premium) + METERING_DAILY_HISTORY (Standard)
-- Primary time filter: event_timestamp / usage_date
-- Lookback: 90 days
-- =============================================================================

-- Account login activity summary
SELECT
    account_name,
    COUNT(*)                                                          AS total_login_attempts,
    COUNT(CASE WHEN is_success = 'YES' THEN 1 END)                   AS successful_logins,
    COUNT(DISTINCT user_name)                                         AS distinct_users,
    MAX(event_timestamp)                                              AS last_login,
    DATEDIFF(day, MAX(event_timestamp), CURRENT_TIMESTAMP())         AS days_since_last_login
FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
WHERE event_timestamp >= DATEADD(day, -90, CURRENT_TIMESTAMP())
  AND event_timestamp < CURRENT_TIMESTAMP()
GROUP BY account_name
ORDER BY successful_logins ASC;


-- Inactive accounts still incurring costs
WITH account_activity AS (
    SELECT
        account_name,
        COUNT(CASE WHEN is_success = 'YES' THEN 1 END)              AS successful_logins,
        COUNT(DISTINCT user_name)                                    AS active_users,
        MAX(event_timestamp)                                         AS last_login
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(day, -90, CURRENT_TIMESTAMP())
      AND event_timestamp < CURRENT_TIMESTAMP()
    GROUP BY account_name
),
account_cost AS (
    SELECT
        account_name,
        ROUND(SUM(credits_used), 2)                                  AS total_credits_90d,
        ROUND(AVG(credits_used), 4)                                  AS avg_daily_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(day, -90, CURRENT_DATE())
      AND usage_date < CURRENT_DATE()
    GROUP BY account_name
)
SELECT
    c.account_name,
    COALESCE(a.successful_logins, 0)                                 AS logins_90d,
    COALESCE(a.active_users, 0)                                      AS active_users,
    a.last_login,
    DATEDIFF(day, a.last_login, CURRENT_TIMESTAMP())                 AS days_since_last_login,
    c.total_credits_90d,
    c.avg_daily_credits,
    CASE
        WHEN COALESCE(a.successful_logins, 0) = 0                    THEN 'NO_LOGINS'
        WHEN a.successful_logins < 10                                THEN 'MINIMAL_ACTIVITY'
        WHEN DATEDIFF(day, a.last_login, CURRENT_TIMESTAMP()) > 30   THEN 'RECENTLY_INACTIVE'
        ELSE 'ACTIVE'
    END                                                              AS activity_status,
    ROUND(
        c.total_credits_90d / NULLIF(COALESCE(a.successful_logins, 0), 0), 2
    )                                                                AS credits_per_login
FROM account_cost c
LEFT JOIN account_activity a ON c.account_name = a.account_name
WHERE COALESCE(a.successful_logins, 0) < 50
  AND c.total_credits_90d > 1
ORDER BY c.total_credits_90d DESC;


-- Cost breakdown by service type for inactive accounts
WITH inactive_accounts AS (
    SELECT account_name
    FROM SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY
    WHERE event_timestamp >= DATEADD(day, -90, CURRENT_TIMESTAMP())
      AND event_timestamp < CURRENT_TIMESTAMP()
    GROUP BY account_name
    HAVING COUNT(CASE WHEN is_success = 'YES' THEN 1 END) < 10
)
SELECT
    m.account_name,
    m.service_type,
    ROUND(SUM(m.credits_used), 2)                                    AS credits_90d,
    ROUND(SUM(m.credits_used) * 100.0 / NULLIF(
        SUM(SUM(m.credits_used)) OVER (PARTITION BY m.account_name), 0
    ), 1)                                                            AS pct_of_account_spend
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY m
JOIN inactive_accounts ia ON m.account_name = ia.account_name
WHERE m.usage_date >= DATEADD(day, -90, CURRENT_DATE())
  AND m.usage_date < CURRENT_DATE()
GROUP BY m.account_name, m.service_type
ORDER BY m.account_name, credits_90d DESC;
