-- Month-over-month cost comparison by account with variance classification and service drill-down
--
-- =============================================================================
-- MONTH-OVER-MONTH COST COMPARISON BY ACCOUNT
-- =============================================================================
-- Description:
--   Identifies accounts with the largest spend variance month-over-month.
--   Classifies variance as SPIKE/INCREASE/STABLE/DECREASE/SIGNIFICANT_DROP.
--   Includes service-type breakdown for top variance accounts.
--
-- Prerequisites:
--   - ORGADMIN role (standard view)
--
-- Views: METERING_DAILY_HISTORY (Standard)
-- Primary time filter: usage_date
-- Lookback: 3 months
-- =============================================================================

-- Monthly spend per account with MoM change using LAG
WITH monthly_spend AS (
    SELECT
        account_name,
        DATE_TRUNC('month', usage_date)                              AS spend_month,
        ROUND(SUM(credits_used), 2)                                  AS monthly_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -3, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name, spend_month
)
SELECT
    account_name,
    spend_month,
    monthly_credits,
    LAG(monthly_credits) OVER (
        PARTITION BY account_name ORDER BY spend_month
    )                                                                AS prev_month_credits,
    ROUND(
        monthly_credits - LAG(monthly_credits) OVER (
            PARTITION BY account_name ORDER BY spend_month
        ), 2
    )                                                                AS mom_change_credits,
    ROUND(
        (monthly_credits - LAG(monthly_credits) OVER (
            PARTITION BY account_name ORDER BY spend_month
        )) * 100.0 / NULLIF(
            LAG(monthly_credits) OVER (
                PARTITION BY account_name ORDER BY spend_month
            ), 0
        ), 1
    )                                                                AS mom_change_pct
FROM monthly_spend
ORDER BY spend_month DESC, ABS(mom_change_credits) DESC NULLS LAST;


-- Accounts with largest absolute spend variance (last 2 full months)
WITH current_month AS (
    SELECT
        account_name,
        ROUND(SUM(credits_used), 2) AS current_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name
),
prior_month AS (
    SELECT
        account_name,
        ROUND(SUM(credits_used), 2) AS prior_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -2, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
    GROUP BY account_name
)
SELECT
    COALESCE(c.account_name, p.account_name)                         AS account_name,
    COALESCE(p.prior_credits, 0)                                     AS prior_month_credits,
    COALESCE(c.current_credits, 0)                                   AS current_month_credits,
    ROUND(COALESCE(c.current_credits, 0) - COALESCE(p.prior_credits, 0), 2) AS absolute_change,
    ROUND(
        (COALESCE(c.current_credits, 0) - COALESCE(p.prior_credits, 0))
        * 100.0 / NULLIF(COALESCE(p.prior_credits, 0), 0), 1
    )                                                                AS pct_change,
    CASE
        WHEN p.prior_credits IS NULL OR p.prior_credits = 0          THEN 'NEW_SPEND'
        WHEN c.current_credits > p.prior_credits * 1.5               THEN 'SPIKE'
        WHEN c.current_credits > p.prior_credits * 1.2               THEN 'INCREASE'
        WHEN c.current_credits < p.prior_credits * 0.5               THEN 'SIGNIFICANT_DROP'
        WHEN c.current_credits < p.prior_credits * 0.8               THEN 'DECREASE'
        ELSE 'STABLE'
    END                                                              AS variance_status
FROM current_month c
FULL OUTER JOIN prior_month p ON c.account_name = p.account_name
ORDER BY ABS(COALESCE(c.current_credits, 0) - COALESCE(p.prior_credits, 0)) DESC
LIMIT 30;


-- Service type breakdown for top variance accounts
WITH account_variance AS (
    SELECT
        account_name,
        SUM(CASE
            WHEN usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
            THEN credits_used ELSE 0
        END) AS current_credits,
        SUM(CASE
            WHEN usage_date < DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
            THEN credits_used ELSE 0
        END) AS prior_credits
    FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY
    WHERE usage_date >= DATEADD(month, -2, DATE_TRUNC('month', CURRENT_DATE()))
      AND usage_date < DATE_TRUNC('month', CURRENT_DATE())
    GROUP BY account_name
    HAVING ABS(current_credits - prior_credits) > 10
    ORDER BY ABS(current_credits - prior_credits) DESC
    LIMIT 10
)
SELECT
    m.account_name,
    m.service_type,
    ROUND(SUM(CASE
        WHEN m.usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
        THEN m.credits_used ELSE 0
    END), 2)                                                         AS current_month_credits,
    ROUND(SUM(CASE
        WHEN m.usage_date < DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
        THEN m.credits_used ELSE 0
    END), 2)                                                         AS prior_month_credits,
    ROUND(
        SUM(CASE WHEN m.usage_date >= DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
            THEN m.credits_used ELSE 0 END)
        - SUM(CASE WHEN m.usage_date < DATEADD(month, -1, DATE_TRUNC('month', CURRENT_DATE()))
            THEN m.credits_used ELSE 0 END), 2
    )                                                                AS service_change
FROM SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY m
JOIN account_variance av ON m.account_name = av.account_name
WHERE m.usage_date >= DATEADD(month, -2, DATE_TRUNC('month', CURRENT_DATE()))
  AND m.usage_date < DATE_TRUNC('month', CURRENT_DATE())
GROUP BY m.account_name, m.service_type
ORDER BY m.account_name, ABS(service_change) DESC;
