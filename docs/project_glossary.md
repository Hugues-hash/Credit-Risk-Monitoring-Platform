# Project Glossary

## Data Terms

### ETL (Extract, Transform, Load)
The process of moving data from a source into a database.
- **Extract:** `python/stage_raw_data.py` reads the CSV in chunks.
- **Transform:** `sql/02_clean_staging.sql` fixes types, text values and bad values.
- **Load:** the raw data goes into `staging`, the cleaned data into `filtered`, and the star schema into `warehouse`.

### Schema
A folder inside the database that groups tables. This project uses four: `staging` (raw data), `filtered` (cleaned data), `warehouse` (star schema) and `analytics` (risk metric views).

### Star Schema
A database design with one central fact table linked to several dimension tables.

### Dimension Table (`Dim_...`)
A table of descriptive values used to filter and group data, such as state, grade or loan status. This project has `Dim_Borrower`, `Dim_Loan`, `Dim_Geography`, `Dim_Date` and `Dim_Status`.

### Fact Table (`Fact_...`)
The central table that holds the numbers (amounts, rates, scores) and the keys that link to each dimension. This project has `Fact_Loan_Performance`, with one row per loan.

### Surrogate Key
A number created by the database to identify a row, such as `borrower_key`. The fact table stores these numbers instead of repeating the text values.

### View (`vw_...`)
A saved query that looks like a table but stores no data. It recalculates from the tables underneath every time it is read. The risk metrics are views, such as `analytics.vw_default_rates`.

### Analytics Layer (`analytics` schema)
The views built on the warehouse, plus the alert limits table `analytics.risk_thresholds`. Power BI reads from here.

### Grain
What one row stands for. `Fact_Loan_Performance` has one row per loan; `vw_exposure_loss` has one row per issue year and grade.

### Snapshot
The data at one moment. The LendingClub file is a snapshot from around **2019-03-01**: each loan appears once, with its status on that date, so we can't see how its status changed over time.

### Conservation Check
A check that the parts add up to the whole, so nothing was lost or counted twice. For example, the four delinquency bucket balances must add up to the total open balance.

### Hand Check
Recalculating a small slice of the data a different way (Excel, pandas or a separate query) and comparing it with the view. We use Grade G loans issued in 2015.

### Integer Division
In SQL Server, dividing two whole numbers drops the decimals: `1 / 4` gives `0`. So `SUM(is_default) / COUNT(is_default)` would give 0. The views write `100e0 * ...` to get decimals.

### FRED (Federal Reserve Economic Data)
Free US economic data from the Federal Reserve Bank of St. Louis. We use the unemployment rate, Fed funds rate and inflation, stored in `warehouse.Macro_Monthly`.

### Macro Data (Macroeconomic Data)
Figures about the whole economy, such as unemployment and interest rates, rather than one borrower.

### Percentage Point
The plain difference between two percentages. Going from 2% to 3% is a rise of **1 percentage point**, but a rise of **50 percent** (because 1 is half of 2). Thresholds in this project are written in points.

---

## Credit Risk Terms

### Loan Status (`loan_status`)
The current state of a loan, such as Current, Fully Paid or Charged Off. Stored in `Dim_Status`, together with `status_group` (Active, Late, Paid, Defaulted).

### Default
When a borrower stops making the required payments. In this project, `is_default = 1` for Charged Off and Default loans, `0` for Fully Paid loans, and `NULL` for loans that are still open.

### Charged Off
The lender has written the loan off as a loss because the borrower is far behind and collection has failed. This is the most common default status in the data.

### Grace Period
A short window (usually up to 15 days) after a payment is due, during which the borrower can pay without a late fee.

### Late (`Late (16-30 days)` / `Late (31-120 days)`)
The borrower has missed a payment beyond the grace period. Late loans are at high risk of default but are not counted as defaults.

### Joint Application
A loan that two people apply for together. For these loans the combined income (`annual_inc_joint`) and combined DTI (`dti_joint`) are used.

### DTI (Debt-to-Income Ratio)
A borrower's monthly debt payments divided by their monthly income, as a percentage. Higher DTI means more risk.

### FICO Score
The standard US credit score, from 300 to 850. Higher means lower risk. LendingClub gives a range (`fico_range_low`, `fico_range_high`), so `fico_score` is the average of the two. In this data it ranges from 612 to 847.5.

`last_fico_range_low` and `last_fico_range_high` are not used. They are measured after the loan was issued, so they already reflect whether the borrower defaulted and would leak the outcome into the model.

### Revolving Utilization (`revol_util`)
How much of their available credit card limit a borrower is using, as a percentage. Values above 100% mean the borrower is over their limit.

### Closed Loan / Open (Active) Loan
- **Closed:** paid off or defaulted (`is_default` is 0 or 1).
- **Open (active):** still paying, or late (`is_default` is empty).

### Default Rate
The share of closed loans that defaulted. Open loans are left out because they have no outcome yet.
- **Count-based:** defaulted loans ÷ closed loans.
- **Dollar-weighted:** amount lent on defaulted loans ÷ amount lent on closed loans. Big loans count more.

### Maturity Rate
The share of a group of loans that has closed. A low maturity rate means the default rate isn't final yet: most loans are still open, and the early closers are mostly people who paid off early.

### Exposure
Money the lender could lose. Three kinds:
- **Originated exposure:** all money lent (`funded_amnt`).
- **Active exposure:** still owed on open loans (`out_prncp`).
- **Exposure at default (EAD):** still owed when a loan defaulted: amount lent minus principal repaid.

### Outstanding Principal (`out_prncp`)
The part of the original loan amount that the borrower still has to pay back, not counting future interest.

### Recoveries
Money collected from a borrower **after** the loan defaulted, for example through a collection agency or a debt sale.

### Net Principal Loss
The money actually lost on a defaulted loan: exposure at default minus recoveries.

### LGD (Loss Given Default)
The share of what was still owed that is never recovered after a default. LGD = net principal loss ÷ exposure at default. Ours is about **89%**, normal for unsecured loans (no house or car to sell).

### PD (Probability of Default)
The chance that a borrower will default, from 0% to 100%. This is what the optional Phase 7 model will predict for each loan.

### Expected Loss
**Expected Loss = PD × LGD × EAD**. For example: 10% chance of default × 89% lost × $10,000 owed = $890.

### Write-off
When the lender officially records a loan as lost. "Charged Off" in the data means the loan has been written off.

### Delinquency
Being behind on payments. Not a default yet, but often the step before one.

### DPD (Days Past Due)
How many days late the borrower's oldest missed payment is. "31+ DPD" means more than 30 days late.

### Delinquency Buckets
Open loans grouped by how late they are: Current → In Grace Period (1–15 days) → Late 16–30 days → Late 31–120 days. The further right, the closer to default.

### Delinquency Rate
The share of the open balance that is in grace period or late. **4.04%** on 2019-03-01.

### Roll Rate
The share of loans that move to a worse delinquency bucket from one month to the next. It needs monthly history of each loan, which our data doesn't have, so we use the **delinquency funnel** instead.

### Proxy
A stand-in when the real measure can't be calculated. The last payment date is our proxy for the default date.

### Cohort / Vintage
A group of loans issued in the same period, such as "2015-Q1". Comparing vintages shows whether lending got riskier over time.

### Underwriting
The lender's process of checking a borrower and deciding whether to lend, and at what rate.

### Months on Book (MOB)
Months since the loan was issued.

### Vintage Curve
A line showing the share of a cohort's loans that had defaulted by each month on book. It compares cohorts at the same age.

### Concentration Risk
Having too much of the book in one state, purpose or grade, so trouble there hits a large part of the book at once.

### Early Warning / Threshold / Breach
- **Early warning:** a sign that risk is building before losses happen.
- **Threshold:** the agreed limit, e.g. no state above 15% of the open balance. Stored in `analytics.risk_thresholds`.
- **Breach:** a measure above its threshold (`is_breach = 1`).

---

## Economic Terms

### Unemployment Rate
The percentage of people looking for work who don't have a job. Defaults usually rise with it.

### Fed Funds Rate
The interest rate set by the US Federal Reserve. It was near 0% from 2009 to 2015.

### Inflation / CPI
- **CPI (Consumer Price Index):** the average price of a fixed basket of everyday goods.
- **Inflation:** CPI growth compared with the same month a year earlier.
