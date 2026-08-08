# 03 — Billing and Cost

Queries for storage benchmarking, cost driver analysis, anomaly detection, and month-over-month variance tracking. Maps to the **Billing and Cost Management** section of Organization Hub Insights.

## Queries

| File | Purpose | Hub Tile | Standard/Premium |
|------|---------|----------|-----------------|
| `storage_benchmark.sql` | Storage footprint across accounts (DB + stage) | Total Storage | Standard |
| `cost_drivers_by_service.sql` | Credit breakdown by service type per account | Cost by Service Type | Standard |
| `cost_allocation.sql` | Warehouse-level cost allocation and monthly trends | Contract Utilization | Standard |
| `cost_anomaly_detection.sql` | Current month vs 90-day rolling average with z-scores | Total Cost | Standard |
| `month_over_month_comparison.sql` | MoM spend variance with service-level drill-down | Total Cost | Standard |

## Prerequisites

- ORGADMIN role (standard views) or GLOBALORGADMIN (all views)
- All queries in this folder use **standard views** accessible from ORGADMIN-enabled accounts

## Views Used

- `SNOWFLAKE.ORGANIZATION_USAGE.DATABASE_STORAGE_USAGE_HISTORY` (Standard)
- `SNOWFLAKE.ORGANIZATION_USAGE.STAGE_STORAGE_USAGE_HISTORY` (Standard)
- `SNOWFLAKE.ORGANIZATION_USAGE.METERING_DAILY_HISTORY` (Standard)
- `SNOWFLAKE.ORGANIZATION_USAGE.WAREHOUSE_METERING_HISTORY` (Standard)
