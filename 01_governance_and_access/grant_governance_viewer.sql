-- Grant ORGANIZATION_GOVERNANCE_VIEWER and related roles to the data governance team
--
-- =============================================================================
-- GRANT GOVERNANCE ACCESS TO DATA GOVERNANCE TEAM
-- =============================================================================
-- Description:
--   Creates a dedicated role for the data governance team and grants
--   organization-wide visibility into queries, policies, and access history.
--
-- Prerequisites:
--   - GLOBALORGADMIN role in the organization account
--   - Replace user names with your actual team members
--
-- Grants access to:
--   ACCESS_HISTORY, AGGREGATE_QUERY_HISTORY, MASKING_POLICIES,
--   POLICY_REFERENCES, QUERY_ACCELERATION_ELIGIBLE, QUERY_HISTORY,
--   QUERY_INSIGHTS, ROW_ACCESS_POLICIES, STORAGE_LIFECYCLE_POLICIES,
--   STORAGE_LIFECYCLE_POLICY_HISTORY, TAG_REFERENCES
-- =============================================================================

USE ROLE GLOBALORGADMIN;

-- Create a dedicated role for the data governance team
CREATE ROLE IF NOT EXISTS DATA_GOVERNANCE_TEAM
  COMMENT = 'Role for data governance analysts with org-wide query and policy visibility';

-- Grant the Organization Governance Viewer application role
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_GOVERNANCE_VIEWER TO ROLE DATA_GOVERNANCE_TEAM;

-- Grant team members access (replace with actual usernames)
GRANT ROLE DATA_GOVERNANCE_TEAM TO USER governance_analyst_1;
GRANT ROLE DATA_GOVERNANCE_TEAM TO USER governance_analyst_2;
GRANT ROLE DATA_GOVERNANCE_TEAM TO USER governance_lead;

-- Optional: also grant security visibility for login/session analysis
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_SECURITY_VIEWER TO ROLE DATA_GOVERNANCE_TEAM;

-- Optional: grant usage viewer for metering/warehouse data
GRANT APPLICATION ROLE SNOWFLAKE.ORGANIZATION_USAGE_VIEWER TO ROLE DATA_GOVERNANCE_TEAM;

-- Verify grants
SHOW GRANTS TO ROLE DATA_GOVERNANCE_TEAM;
