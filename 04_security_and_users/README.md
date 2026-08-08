# 04 — Security and Users

Queries for identifying dormant users, inactive accounts, and accounts at risk of churn based on login patterns. Maps to the **Security** section of Organization Hub Insights.

## Queries

| File | Purpose | Hub Tile | Standard/Premium |
|------|---------|----------|-----------------|
| `dormant_users.sql` | Users with no login in 90+ days | Dormant Users | Premium |
| `inactive_accounts.sql` | Accounts with minimal login activity but ongoing costs | Login Failures | Mixed |
| `churn_risk_model.sql` | Correlate declining login frequency with rising per-user costs | — | Mixed |

## Prerequisites

- GLOBALORGADMIN or `SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER` (for LOGIN_HISTORY, USERS)
- `SNOWFLAKE.ORGANIZATION_USAGE_VIEWER` for metering data

## Views Used

- `SNOWFLAKE.ORGANIZATION_USAGE.USERS` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY` (Standard)
