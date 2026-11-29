USE credit_risk_db;
GO

-- Schema for the risk metric views
IF SCHEMA_ID('analytics') IS NULL
    EXEC('CREATE SCHEMA analytics');
GO

-- Alert limits for vw_concentration_risk, kept in a table so they can change without editing the view
-- Set 1.5-2 points above the current level. Final values to be agreed in Phase 5
DROP TABLE IF EXISTS analytics.risk_thresholds;
GO

CREATE TABLE analytics.risk_thresholds (
    rule_code       VARCHAR(30)   PRIMARY KEY,
    dimension       VARCHAR(30)   NOT NULL,
    segment         VARCHAR(50)   NULL,       -- NULL = every segment
    threshold_pct   DECIMAL(9, 4) NOT NULL,   -- breach when active_share_pct is above this
    description     VARCHAR(200)  NOT NULL
);
GO

INSERT INTO analytics.risk_thresholds (rule_code, dimension, segment, threshold_pct, description) VALUES
    ('STATE_SINGLE',   'addr_state',  NULL,  15.00, 'Any state above 15% of active exposure'),
    ('PURPOSE_SINGLE', 'purpose',     NULL,  60.00, 'Any loan purpose above 60% of active exposure'),
    ('GRADE_EFG',      'grade_group', 'E-G',  8.00, 'Grades E, F and G together above 8% of active exposure');
GO
