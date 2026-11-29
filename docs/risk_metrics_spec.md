# Risk Metrics

The risk metrics are SQL views in the `analytics` schema, built on the warehouse. Power BI reads these views, so every report uses the same numbers.

```
warehouse (star schema)  ─┐
                          ├─>  analytics views  ─>  Power BI
warehouse.Macro_Monthly  ─┘
```

The data ends on **2019-03-01** (the latest payment date). "Today" below means that date.

## Run order

| Step | File | What it does |
|---|---|---|
| 1 | `python/stage_macro_data.py` | Loads `data/macro_fred_combined.csv` into `staging.stg_macro_fred` |
| 2 | `sql/08_load_macro.sql` | Builds `warehouse.Macro_Monthly` (156 months, 2007–2019) |
| 3 | `sql/09_analytics_schema.sql` | Creates the `analytics` schema and `analytics.risk_thresholds` |
| 4 | `sql/09a` to `09h` | Create the eight views |
| 5 | `sql/10_validate_analytics.sql` | Runs the checks. All rows must say PASS |

The views read the warehouse every time they are queried, so reloading the warehouse (`05`–`06`) updates them automatically.

## Closed and open loans

| | Meaning | `is_default` | Used for |
|---|---|---|---|
| Closed | Paid off or defaulted | 0 or 1 | Default rates |
| Open | Still paying, or late | NULL | Money owed today, delinquency |

Default rates only use closed loans. An open loan hasn't defaulted *yet*, so counting it as "not defaulted" would make the rate too low.

Every rate is calculated as total ÷ total, never as an average of percentages. The views write `100e0 * a / b` because SQL Server divides whole numbers as whole numbers (`1 / 4` = `0`).

## 1. Default rates: `vw_default_rates`

One row per dimension and segment: `overall`, `grade`, `sub_grade`, `term_months`, `purpose`, `home_ownership`.

| Column | Formula |
|---|---|
| `default_rate_count_pct` | defaulted loans ÷ closed loans |
| `default_rate_dollar_pct` | amount lent on defaulted loans ÷ amount lent on closed loans |
| `maturity_rate_pct` | closed loans ÷ all loans |

A low maturity rate means most loans in that group are still open, so its default rate will probably go up.

| | Count | Dollar | Maturity |
|---|---:|---:|---:|
| All loans | 19.98% | 21.56% | 59.63% |
| 36-month loans | 16.02% | 16.09% | 63.56% |
| 60-month loans | 32.45% | 32.22% | 49.91% |
| Grade A → G | 6.04% → 49.67% | 5.98% → 49.61% | |

## 2. Delinquency buckets: `vw_delinquency_buckets`

Open loans only, one row per `loan_status`. The balance is `out_prncp`, the principal still owed.

| `loan_status` | Risk tier | Loans | Balance | Share of balance |
|---|---|---:|---:|---:|
| Current | Performing | 878,317 | $9.13B | 95.96% |
| In Grace Period | Early warning (1–15 days) | 8,436 | $92.0M | 0.97% |
| Late (16-30 days) | Moderate delinquency | 4,349 | $47.9M | 0.50% |
| Late (31-120 days) | Severe delinquency | 21,467 | $244.2M | 2.57% |

## 3. Delinquency funnel: `vw_delinquency_funnel`

One row for all open loans.

| Column | Formula | Today |
|---|---|---:|
| `delinquency_rate_pct` | grace + late balance ÷ open balance | 4.04% |
| `dpd_31_plus_rate_pct` | 31–120 days late balance ÷ open balance | 2.57% |
| `severe_to_total_delinquency_pct` | 31–120 days late balance ÷ grace + late balance | 63.57% |
| `ratio_16_30_to_grace`, `ratio_31_120_to_16_30` | each bucket's balance ÷ the one before | |

Banks usually track **roll rates** (how many late loans get later the next month). That needs a monthly history of each loan, and our data has one row per loan, so the funnel is used instead. The two ratios are not roll rates: the buckets cover 15, 15 and 90 days, so the last one is bigger partly because it is longer.

## 4. Vintage cohorts: `vw_vintage_cohorts`

Loans grouped by issue quarter and grade, with loans, amount lent, maturity, default rates, average FICO and average interest rate. Counts and amounts can be added across grades; averages need to be weighted by `originated_loans`.

| Issue year | Loans | Maturity | Default rate |
|---|---:|---:|---:|
| 2012 | 53,367 | 100.0% | 16.20% |
| 2015 | 421,095 | 89.2% | 20.19% |
| 2017 | 443,579 | 38.2% | 23.13% |
| 2018 | 495,242 | 11.4% | 15.76% |

The 2018 rate looks low only because 89% of those loans are still open.

## 5. Vintage curves: `vw_vintage_curves`

For each issue year, the share of all its loans that had defaulted by each month after issue (0 to 72). This compares years at the same age, which is fairer than comparing a 6-year-old group with a 1-year-old one.

Example: 24 months after issue, 11.55% of 2012 loans had defaulted, against 13.65% of 2016 loans.

Limits:
- There is no default date in the data, so the last payment date is used (month 0 if the borrower never paid). The real charge-off is a few months later, but every year is shifted the same way.
- A month is only shown when every loan of that year is at least that old on 2019-03-01. So 2017 stops at month 15 and 2018 at month 3.

## 6. Exposure and loss: `vw_exposure_loss`

One row per issue year and grade.

| Column | Meaning | Today |
|---|---|---:|
| `originated_exposure` | All money lent (`funded_amnt`) | $34.00B |
| `active_exposure` | Still owed on open loans (`out_prncp`) | $9.51B |
| `exposure_at_default` | Still owed when a loan defaulted (`funded_amnt − total_rec_prncp`) | $3.00B |
| `recoveries` | Collected after default | $325M |
| `net_principal_loss` | `exposure_at_default − recoveries` | $2.68B |
| `lgd_pct` | `net_principal_loss ÷ exposure_at_default` | 89.18% |
| `loss_rate_on_originated_pct` | `net_principal_loss ÷ amount lent on defaulted loans` | |

LGD divides by what was still owed, not the original loan, because borrowers repay part of the loan before defaulting. An LGD of 89% means the lender gets back about 11 cents per dollar owed, which is normal for unsecured loans.

Notes:
- Recoveries include collection fees, so the real LGD is a bit higher.
- On 996 defaulted loans, recoveries are larger than the amount owed, so they show a small negative loss. Left as in the source.
- The 40 loans with status `Default` are not written off yet. Their balance ($383K) is counted as loss.

## 7. Concentration risk: `vw_concentration_risk`

The share of the book in each `addr_state`, `grade`, `grade_group` (A-D or E-G), `purpose` and `home_ownership`. Shares add up to 100% within each dimension.

| Column | Formula |
|---|---|
| `funded_share_pct` | segment amount lent ÷ total amount lent |
| `active_share_pct` | segment open balance ÷ total open balance |
| `is_breach` | 1 when `active_share_pct` is above the limit in `analytics.risk_thresholds` |

The limits are set 1.5–2 points above today's level, so a breach means concentration is growing. They are a first guess, to be agreed in Phase 5.

| Rule | Breach when | Today | Breach |
|---|---|---:|---|
| `STATE_SINGLE` | Any state above 15% | CA 13.28% | No |
| `PURPOSE_SINGLE` | Any purpose above 60% | debt_consolidation 58.42% | No |
| `GRADE_EFG` | Grades E + F + G above 8% | 6.47% | No |

## 8. Vintages and the economy: `vw_vintage_macro`

One row per issue quarter: the default rates and maturity from the cohorts view, next to the average unemployment rate, Fed funds rate and inflation in that quarter. The same maturity warning applies to 2017–2018.

## Checks

`sql/10_validate_analytics.sql` recalculates the numbers from `filtered.loans`, which the views don't use, and prints PASS or FAIL.

**A. Totals add up**
- Bucket balances and counts = all open loans
- Concentration shares = 100% in each dimension
- Cohorts = 2,260,668 loans and $34,004,208,600 lent
- Exposure totals = amount lent and bucket balances
- Closed loans in the default rates = 1,348,099, so no open loans are included
- For 2007–2012 (all closed), the curve at month 72 = all defaults of that year

**B. Hand check: Grade G loans issued in 2015**

| Item | Value |
|---|---:|
| Loans | 2,167 |
| Defaulted / paid off / still open | 1,027 / 869 / 271 |
| Default rate, count | 54.1667% |
| Default rate, dollar | 54.0137% |
| Amount lent | $44,267,125.00 |
| Recoveries | $2,127,014.44 |
| Net principal loss | $15,521,707.87 |
| LGD | 87.9481% |
| Loss rate on originated | 74.6101% |

**Result (2026-11-19):** 36 of 36 checks pass. Amounts and counts match exactly; percentages differ by at most 0.0002 from rounding.

## Known limits

| Limit | Effect | Handling |
|---|---|---|
| One row per loan, at one date | No roll rates, no default dates | Delinquency funnel; last payment date as default date |
| 40% of loans still open | Default rates not final for recent and 60-month loans | `maturity_rate_pct` next to every rate; vintage curves |
| Recoveries include fees | LGD slightly low | Noted |
| Limits are a first guess | Flags may need changing | Stored in `analytics.risk_thresholds`, agreed in Phase 5 |

Terms are explained in `docs/project_glossary.md`.
