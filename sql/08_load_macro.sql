USE credit_risk_db;
GO

-- Monthly FRED data for 2007-2019, the same years as Dim_Date
-- month_date_key uses the same YYYYMMDD format as Dim_Date.date_key (no foreign key)
DROP TABLE IF EXISTS warehouse.Macro_Monthly;
GO

CREATE TABLE warehouse.Macro_Monthly (
    month_date_key    INT PRIMARY KEY,      -- 20150301
    month_start       DATE NOT NULL,
    unemployment_rate DECIMAL(5, 2) NULL,   -- %
    fed_funds_rate    DECIMAL(5, 2) NULL,   -- %
    cpi_index         DECIMAL(9, 3) NULL,
    cpi_yoy_inflation DECIMAL(6, 2) NULL    -- % change vs the same month last year
);
GO

INSERT INTO warehouse.Macro_Monthly
    (month_date_key, month_start, unemployment_rate, fed_funds_rate, cpi_index, cpi_yoy_inflation)
SELECT
    YEAR(d) * 10000 + MONTH(d) * 100 + 1, d,
    CAST(TRY_CAST(unemployment_rate AS FLOAT) AS DECIMAL(5, 2)),
    CAST(TRY_CAST(fed_funds_rate    AS FLOAT) AS DECIMAL(5, 2)),
    CAST(TRY_CAST(cpi_index         AS FLOAT) AS DECIMAL(9, 3)),
    CAST(TRY_CAST(cpi_yoy_inflation AS FLOAT) AS DECIMAL(6, 2))
FROM (
    SELECT TRY_CAST([date] AS DATE) AS d, *
    FROM staging.stg_macro_fred
) AS m
WHERE d BETWEEN '2007-01-01' AND '2019-12-01';
GO

-- Check: 156 months, 0 gaps
SELECT
    COUNT(*)                     AS months,
    MIN(month_start)             AS first_month,
    MAX(month_start)             AS last_month,
    SUM(CASE WHEN unemployment_rate IS NULL OR fed_funds_rate IS NULL
               OR cpi_yoy_inflation IS NULL THEN 1 ELSE 0 END) AS months_with_gaps
FROM warehouse.Macro_Monthly;
GO
