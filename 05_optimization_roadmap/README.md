# 05 — Optimization Roadmap

Advanced analytics combining multiple views to identify optimization opportunities, predict technical debt, and produce a prioritized remediation plan with estimated savings.

## Queries

| File | Purpose | Standard/Premium |
|------|---------|-----------------|
| `credit_efficiency_outliers.sql` | Credits-per-query outlier detection with z-scores | Mixed |
| `technical_debt_predictor.sql` | Rising failure rates + declining logins = abandonment risk | Premium |
| `churn_cost_drivers.sql` | Service-type cost breakdown for at-risk accounts | Mixed |
| `prioritized_remediation_roadmap.sql` | Top 50 fixes ranked by estimated credit savings | Premium |

## Prerequisites

- Organization account with premium views enabled
- GLOBALORGADMIN role or combination of GOVERNANCE_VIEWER + SECURITY_VIEWER + USAGE_VIEWER

## Views Used

- `SNOWFLAKE.ORGANIZATION_USAGE.QUERY_HISTORY` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.QUERY_INSIGHTS` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.LOGIN_HISTORY` (Premium)
- `SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY` (Standard)
- `SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY` (Standard)

## How to Use the Remediation Roadmap

1. Run `credit_efficiency_outliers.sql` to find overprovisioned warehouses
2. Run `technical_debt_predictor.sql` to flag accounts needing attention
3. Run `churn_cost_drivers.sql` to understand where money is burning
4. Run `prioritized_remediation_roadmap.sql` for the consolidated, ranked action plan
