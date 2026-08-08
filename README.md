# Snowflake Organization Hub Analytics

[![GitHub](https://img.shields.io/badge/GitHub-satishkumarai%2Fsnowflake--organization--hub--analytics-blue)](https://github.com/satishkumarai/snowflake-organization-hub-analytics)

A comprehensive SQL analytics suite for Snowflake's **Organization Hub** — providing cross-account visibility into query health, billing, security posture, and optimization opportunities using `ORGANIZATION_USAGE` premium views.

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                        ORGANIZATION HUB INSIGHTS                            │
│                                                                             │
│  ┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌────────────┐  │
│  │   Billing &  │   │   Security   │   │ Query Health │   │   Custom   │  │
│  │     Cost     │   │   Posture    │   │  & Perf      │   │  Analytics │  │
│  └──────┬───────┘   └──────┬───────┘   └──────┬───────┘   └──────┬─────┘  │
│         │                  │                   │                   │        │
└─────────┼──────────────────┼───────────────────┼───────────────────┼────────┘
          │                  │                   │                   │
          ▼                  ▼                   ▼                   ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                    ORGANIZATION_USAGE SCHEMA                                 │
│                                                                             │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────────────────┐ │
│  │ Standard Views  │  │ Premium Views   │  │ Billing Views               │ │
│  │                 │  │ (Org Account)   │  │                             │ │
│  │ • METERING_     │  │ • QUERY_HISTORY │  │ • CONTRACT_ITEMS            │ │
│  │   DAILY_HISTORY │  │ • QUERY_INSIGHTS│  │ • RATE_SHEET_DAILY          │ │
│  │ • WAREHOUSE_    │  │ • LOGIN_HISTORY │  │ • REMAINING_BALANCE_DAILY   │ │
│  │   METERING_     │  │ • WAREHOUSE_    │  │ • USAGE_IN_CURRENCY_DAILY   │ │
│  │   HISTORY       │  │   LOAD_HISTORY  │  │                             │ │
│  │ • DATABASE_     │  │ • USERS         │  │                             │ │
│  │   STORAGE_      │  │ • SESSIONS      │  │                             │ │
│  │   USAGE_HISTORY │  │ • ACCESS_HISTORY│  │                             │ │
│  │ • STAGE_STORAGE │  │ • TRUST_CENTER_ │  │                             │ │
│  │   _USAGE_HISTORY│  │   FINDINGS      │  │                             │ │
│  └─────────────────┘  └─────────────────┘  └─────────────────────────────┘ │
│                                                                             │
│  Access: GLOBALORGADMIN role or delegated application roles                 │
│  Latency: 2–24 hours depending on view                                     │
│  Retention: 365 days for historical views                                   │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Prerequisites

| Requirement | Details |
|-------------|---------|
| **Organization Account** | A dedicated org account created via `CREATE ORGANIZATION ACCOUNT` (Enterprise Edition+) |
| **Premium Views Enabled** | Enabled by default with org account; requires capacity contract |
| **GLOBALORGADMIN Role** | Required for Organization Hub access and premium view queries |
| **Capacity Contract** | On-demand orgs must contact Snowflake Support for access |
| **Data Population** | Allow up to 2 weeks after org account creation for historical data |

### Application Roles for Delegated Access

| Role | Access Scope |
|------|-------------|
| `SNOWFLAKE.ORG_USAGE_ADMIN` | All ORGANIZATION_USAGE views |
| `SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER` | QUERY_HISTORY, QUERY_INSIGHTS, ACCESS_HISTORY, policies |
| `SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER` | LOGIN_HISTORY, USERS, ROLES, SESSIONS |
| `SNOWFLAKE.ORGANIZATION_USAGE_VIEWER` | Metering, warehouse, storage usage views |
| `SNOWFLAKE.ORGANIZATION_BILLING_VIEWER` | CONTRACT_ITEMS, RATE_SHEET, REMAINING_BALANCE |
| `SNOWFLAKE.ORGANIZATION_OBJECT_VIEWER` | DATABASES, TABLES, COLUMNS, STAGES metadata |

## Quick Start

**Choose your deployment guide based on account type:**

| Account Type | Guide | What You Can Run |
|-------------|-------|-----------------|
| Standard Edition (ORGADMIN-enabled) | [`DEPLOY_STANDARD_EDITION.md`](DEPLOY_STANDARD_EDITION.md) | `03_billing_and_cost/` only (5 files) |
| Enterprise / Business Critical | [`DEPLOY_ENTERPRISE_EDITION.md`](DEPLOY_ENTERPRISE_EDITION.md) | `03_billing_and_cost/` + path to full access |
| Organization Account | [`DEPLOY_ORGANIZATION_ACCOUNT.md`](DEPLOY_ORGANIZATION_ACCOUNT.md) | Everything (18 files) |

**Not sure which you have?** Run `validate_accessibility.sql` — it will tell you exactly which files are executable from your current account.

### Fastest Path (Organization Account)

```sql
-- 1. Sign in to your organization account
-- 2. Switch to the admin role
USE ROLE GLOBALORGADMIN;

-- 3. Run any query from the repository
-- Example: Find your top cost anomalies
@03_billing_and_cost/cost_anomaly_detection.sql
```

**Standard views** (folders `03_billing_and_cost` partially) work from any ORGADMIN-enabled account.
**Premium views** require the organization account.

## Repository Structure

```
snowflake-organization-hub-analytics/
├── README.md                              ← You are here
├── DEPLOY_STANDARD_EDITION.md             ← Standard Edition deployment guide
├── DEPLOY_ENTERPRISE_EDITION.md           ← Enterprise/Business Critical guide
├── DEPLOY_ORGANIZATION_ACCOUNT.md         ← Organization Account (full access)
├── CONTRIBUTING.md                        ← Query style guide & best practices
├── LICENSE                                ← Apache 2.0
├── .gitignore
│
│── UTILITY SCRIPTS (run in order)
├── setup_roles_and_grants.sql             ← 1. Create roles per deployment tier
├── test_deployment.sql                    ← 2. Validate roles, views, data (PASS/FAIL)
├── validate_accessibility.sql             ← 3. Probe each view, map to files
├── generate_accessibility_matrix.sql      ← 4. Auto-categorize files dynamically
├── run_executable_queries.sql             ← 5. Execute accessible queries & materialize
├── cost_impact_summary.sql                ← 6. 20 recommendations with savings estimates
│
├── docs/
│   └── organization-hub-article.md        ← Medium article draft (723 lines)
├── 01_governance_and_access/
│   └── grant_governance_viewer.sql
├── 02_query_health/
│   ├── top_performance_issues.sql
│   ├── warehouse_queuing_hotspots.sql
│   ├── warehouse_queuing_correlation.sql
│   ├── warehouse_cost_benchmark.sql
│   ├── top_slow_queries.sql
│   └── sql_anti_patterns.sql
├── 03_billing_and_cost/
│   ├── storage_benchmark.sql
│   ├── cost_drivers_by_service.sql
│   ├── cost_allocation.sql
│   ├── cost_anomaly_detection.sql
│   └── month_over_month_comparison.sql
├── 04_security_and_users/
│   ├── dormant_users.sql
│   ├── inactive_accounts.sql
│   └── churn_risk_model.sql
└── 05_optimization_roadmap/
    ├── credit_efficiency_outliers.sql
    ├── technical_debt_predictor.sql
    ├── churn_cost_drivers.sql
    └── prioritized_remediation_roadmap.sql
```

## Utility Scripts — Execution Order

| # | Script | Purpose |
|---|--------|---------|
| 1 | `setup_roles_and_grants.sql` | Set `deployment_tier` variable, auto-creates all required roles and grants |
| 2 | `test_deployment.sql` | Validates roles exist, views are accessible, data is fresh — outputs PASS/FAIL per tier |
| 3 | `validate_accessibility.sql` | Probes each ORGANIZATION_USAGE view with lightweight queries |
| 4 | `generate_accessibility_matrix.sql` | Dynamically categorizes every analytics file as EXECUTABLE/PARTIAL/NOT_AVAILABLE |
| 5 | `run_executable_queries.sql` | Executes all accessible queries, materializes into temp tables, generates unified report |
| 6 | `cost_impact_summary.sql` | Produces 20 prioritized optimization recommendations with estimated credit/USD savings |

## Query-to-Use-Case Cross-Reference

| Use Case | Query File | Views Used | Standard/Premium |
|----------|-----------|------------|-----------------|
| **Grant org-wide governance access** | `01_governance_and_access/grant_governance_viewer.sql` | DDL | N/A |
| **Find top performance issues** | `02_query_health/top_performance_issues.sql` | QUERY_INSIGHTS | Premium |
| **Identify warehouse congestion** | `02_query_health/warehouse_queuing_hotspots.sql` | WAREHOUSE_LOAD_HISTORY | Premium |
| **Correlate queuing with failures** | `02_query_health/warehouse_queuing_correlation.sql` | WAREHOUSE_LOAD_HISTORY + QUERY_HISTORY | Premium |
| **Benchmark warehouse costs** | `02_query_health/warehouse_cost_benchmark.sql` | QUERY_HISTORY + WAREHOUSE_METERING_HISTORY | Mixed |
| **Find slowest queries & patterns** | `02_query_health/top_slow_queries.sql` | QUERY_HISTORY | Premium |
| **Extract SQL anti-patterns** | `02_query_health/sql_anti_patterns.sql` | QUERY_INSIGHTS + QUERY_HISTORY | Premium |
| **Benchmark storage across accounts** | `03_billing_and_cost/storage_benchmark.sql` | DATABASE_STORAGE + STAGE_STORAGE | Standard |
| **Top cost drivers by service** | `03_billing_and_cost/cost_drivers_by_service.sql` | METERING_DAILY_HISTORY | Standard |
| **Cost allocation by warehouse** | `03_billing_and_cost/cost_allocation.sql` | WAREHOUSE_METERING_HISTORY + METERING_DAILY_HISTORY | Standard |
| **Detect cost anomalies** | `03_billing_and_cost/cost_anomaly_detection.sql` | METERING_DAILY_HISTORY | Standard |
| **Month-over-month cost variance** | `03_billing_and_cost/month_over_month_comparison.sql` | METERING_DAILY_HISTORY | Standard |
| **Identify dormant users** | `04_security_and_users/dormant_users.sql` | USERS + LOGIN_HISTORY | Premium |
| **Find inactive but costly accounts** | `04_security_and_users/inactive_accounts.sql` | LOGIN_HISTORY + METERING_DAILY_HISTORY | Mixed |
| **Model churn risk** | `04_security_and_users/churn_risk_model.sql` | LOGIN_HISTORY + METERING_DAILY_HISTORY | Mixed |
| **Credit efficiency outliers** | `05_optimization_roadmap/credit_efficiency_outliers.sql` | WAREHOUSE_METERING_HISTORY + QUERY_HISTORY | Mixed |
| **Predict technical debt** | `05_optimization_roadmap/technical_debt_predictor.sql` | QUERY_HISTORY + LOGIN_HISTORY | Premium |
| **Cost drivers for at-risk accounts** | `05_optimization_roadmap/churn_cost_drivers.sql` | LOGIN_HISTORY + METERING_DAILY_HISTORY | Mixed |
| **Prioritized remediation roadmap** | `05_optimization_roadmap/prioritized_remediation_roadmap.sql` | QUERY_HISTORY + WAREHOUSE_METERING + QUERY_INSIGHTS | Premium |

## Organization Hub Tile Mapping

These queries map directly to Organization Hub Insights dashboard tiles:

| Dashboard Tile | Supporting Query |
|---------------|-----------------|
| Total Cost | `cost_drivers_by_service.sql`, `cost_allocation.sql` |
| Cost by Service Type | `cost_drivers_by_service.sql` |
| Total Storage | `storage_benchmark.sql` |
| Contract Utilization | `cost_allocation.sql`, `month_over_month_comparison.sql` |
| Trust Center Violations | *(Use Trust Center UI directly)* |
| Strong Authentication Progress | *(Use Trust Center UI directly)* |
| Login Failures by Type | `inactive_accounts.sql` |
| Dormant Users | `dormant_users.sql` |
| Failed Queries | `warehouse_queuing_correlation.sql`, `top_slow_queries.sql` |
| Warehouse Queued Load | `warehouse_queuing_hotspots.sql` |
| Top Grouped Queries by Cost | `sql_anti_patterns.sql`, `top_slow_queries.sql` |
| Warehouse Load and Queueing | `warehouse_cost_benchmark.sql` |

## Performance Best Practices

All queries in this repository follow these rules:

1. **Bounded time predicates** — Every historical view query uses the primary time filter column
2. **Explicit column selection** — No `SELECT *` anywhere
3. **Account filtering** — `account_name IN (...)` when full-org scan isn't needed
4. **Materialization** — For recurring dashboards, materialize into owned tables

See [CONTRIBUTING.md](CONTRIBUTING.md) for the complete style guide.

## Primary Time Filter Columns

| View | Filter Column |
|------|--------------|
| QUERY_HISTORY | `start_time` |
| QUERY_INSIGHTS | `start_time` |
| WAREHOUSE_LOAD_HISTORY | `start_time` |
| WAREHOUSE_METERING_HISTORY | `start_time` |
| METERING_DAILY_HISTORY | `usage_date` |
| LOGIN_HISTORY | `event_timestamp` |
| ACCESS_HISTORY | `query_start_time` |
| SESSIONS | `created_on` |
| DATABASE_STORAGE_USAGE_HISTORY | `usage_date` |
| STAGE_STORAGE_USAGE_HISTORY | `usage_date` |

## License

Apache 2.0 — See [LICENSE](LICENSE).
