# Zippto Night Owl \| Midnight Delivery Analytics

A data analytics project exploring the operational performance, customer
behaviour, unit economics, and free-delivery experiment of **Zippto
Night Owl**, a midnight grocery delivery service.

> **Project period:** 28 September 2026 -- 22 November 2026\
> **Operating window:** 12:00 AM--4:00 AM (IST)\
> **Cities:** Bengaluru, Mumbai, Gurugram, and Hyderabad
>
> **Note - My PowerBI Live Dashboard link is not working. I have uploaded my dashboard to my github. Please look the dashboard from there. Please Accept my project. My Power-BI Service is not publishing to web unable to get link for sharing.**

------------------------------------------------------------------------

## 1. Business Problem

Zippto introduced a midnight-to-4 AM grocery delivery service in four
cities. The service also tested a free-delivery offer, randomly
assigning eligible users to a treatment group or a control group.

Two different business views emerged:

-   **Finance:** Night-time orders may be losing money because of rider,
    packaging, and store operating costs.
-   **Growth:** Night-time availability and free delivery may increase
    customer engagement and ordering frequency.

The objective of this project was to use SQL and Power BI to evaluate
demand, service performance, customer behaviour, contribution economics,
and the free-delivery experiment.

## 2. Project Objectives

-   Prepare and clean the source data, documenting data-quality issues
    and treatments.
-   Measure order volume, GMV, revenue, average order value, and
    delivery performance.
-   Compare night-time and daytime operations.
-   Calculate contribution before and after fixed night-store costs.
-   Compare unit economics across cities and time bands.
-   Evaluate the free-delivery experiment using user-level measures.
-   Build an interactive Power BI report to communicate the findings.

## 3. Tools & Technologies

  -----------------------------------------------------------------------
  Tool                                Usage
  ----------------------------------- -----------------------------------
  **MySQL 8.0**                       Data cleaning, transformations,
                                      joins, business analysis, and
                                      experiment calculations

  **Microsoft Power BI**              Data modelling, DAX measures, KPI
                                      cards, charts, and interactive
                                      dashboards

  **Microsoft Excel**                 Supporting data inspection and
                                      analysis
  -----------------------------------------------------------------------

## 4. Data Overview

The analysis uses the following project tables:

-   `orders` -- order-level transaction data.
-   `customers` -- customer information.
-   `riders` -- rider information.
-   `stores` -- store and city information.
-   `experiment_assignment` -- treatment and control group assignments.
-   `cost_rider_by_hour` -- rider cost assumptions by hour.

The SQL workflow creates cleaned and analysis-ready tables from the
imported source tables. The script assumes the source tables have
already been loaded into the `zippto_night_owl` database.

## 5. Data Preparation

The preparation workflow covers:

1.  Inspecting source tables, data types, row counts, and order
    statuses.
2.  Identifying duplicate order records and retaining one record per
    order.
3.  Standardising city names.
4.  Converting legacy UTC timestamps to IST while retaining app
    timestamps in local time.
5.  Identifying and excluding test orders from the analysis.
6.  Separating delivered orders and refund records.
7.  Linking refunds to their original orders.
8.  Applying rider, packaging, gross-margin, and fixed-store cost
    assumptions.
9.  Creating analysis-ready order and cost tables.

**Data-quality counts recorded during preparation:**

  Check                                Rows
  ------------------------------- ---------
  Raw order rows                    340,249
  Duplicate rows removed              3,702
  Rows after deduplication          336,547
  UTC timestamp rows                102,224
  Test rows in raw data                 917
  Test rows after deduplication         900

## 6. Business Metrics & Key Findings

The figures below reflect the project analysis for the post-launch
period unless stated otherwise.

  Metric                                       Result
  ----------------------------------------- ---------
  Delivered orders                            173,726
  Night orders                                 29,343
  Day orders                                  144,383
  Night order share                            16.89%
  Night average order value (AOV)             ₹462.16
  Net revenue                                 ₹23.40M
  Night on-time delivery rate                  80.31%
  Day on-time delivery rate                    66.58%
  Overall on-time delivery rate                68.90%
  Night repeat-customer rate                   85.72%
  Average night orders per night customer        3.27
  Night refund rate                             2.72%
  Day refund rate                               1.81%

### Night-time Unit Economics

Night contribution was positive before fixed night-store costs, but
negative after those costs were included.

  Measure                                                            Result
  ----------------------------------------------------- -------------------
  Night contribution before fixed store cost                  ₹14,29,286.57
  Fixed night-store cost                                      ₹20,60,800.00
  Night contribution after fixed store cost               **-₹6,31,513.43**
  Night contribution per order after fixed store cost           **-₹21.52**
  Day contribution per order                                         ₹97.17

This indicates that night operations generated demand, but the
contribution in the analysed period did not cover the allocated fixed
night-store costs.

### City-Level Night Contribution

  City          Night contribution per order
  ----------- ------------------------------
  Bengaluru                           -₹1.77
  Mumbai                              -₹9.41
  Gurugram                           -₹50.65
  Hyderabad                          -₹52.14

Bengaluru was closest to night-time contribution break-even among the
four cities. Gurugram and Hyderabad had the most negative contribution
per order in this analysis.

## 7. Free-Delivery Experiment

The experiment compared users assigned to free delivery (treatment) with
users assigned to the control group.

  Measure                                     Treatment   Control
  ----------------------------------------- ----------- ---------
  Assigned users                                 21,098    20,902
  Converted users                                 4,542     4,426
  Conversion rate                                21.53%    21.18%
  Night orders                                   15,754    13,589
  Orders per assigned user                       0.7467    0.6501
  AOV                                           ₹475.54   ₹474.54
  Variable contribution per order                ₹37.26    ₹61.99
  Variable contribution per assigned user        ₹27.82    ₹40.30

**Main experiment observations:**

-   Orders per assigned user were approximately **14.85% higher** in the
    treatment group.
-   The conversion-rate difference was relatively small: approximately
    **0.35 percentage points**.
-   Average order value was similar between the groups.
-   Variable contribution per assigned user was lower in the treatment
    group by approximately **₹12.48**.
-   The weekly order-frequency lift declined over the eight observed
    weeks, reaching approximately **-0.12% in Week 8**.

The experiment therefore showed higher ordering frequency with free
delivery, but the additional order activity did not translate into
higher variable contribution per assigned user in the observed data. The
weekly pattern suggests that the initial lift faded; it does not, by
itself, establish why it faded.

## 8. Power BI Dashboard

The Power BI report is organised into four pages:

1.  **Executive Overview** -- headline KPIs and overall business
    performance.
2.  **Night Operations & Profitability** -- night/day operations,
    service levels, costs, and city-level contribution.
3.  **Experiment Analysis** -- treatment versus control performance and
    weekly trend.
4.  **Customer Behaviour** -- repeat customers, order frequency, and
    customer trends.

The report is intended to help business stakeholders explore demand,
profitability, service performance, and customer engagement from
different perspectives.

## 9. SQL Analysis

The MySQL script contains the data preparation workflow and business
analysis queries, including:

-   Source data inspection and cleaning.
-   Duplicate handling and city standardisation.
-   Timestamp normalisation and test-order exclusion.
-   Refund mapping and revenue calculations.
-   Rider, packaging, and store cost calculations.
-   Business questions covering demand, order value, refunds, delivery
    performance, customer behaviour, and profitability.
-   City and hour-band contribution analysis.
-   Experiment assignment, conversion, frequency, contribution,
    statistical comparison, and weekly trend analysis.

### Running the SQL Script

1.  Install MySQL 8.0 and open MySQL Workbench.

2.  Create or select the database:

    ``` sql
    CREATE DATABASE IF NOT EXISTS zippto_night_owl;
    USE zippto_night_owl;
    ```

3.  Import the six source tables listed in the Data Overview section.

4.  Open the project SQL file in MySQL Workbench.

5.  Review the source column names and data types against your imported
    tables.

6.  Execute the script section by section, in order.

7.  Review query outputs and investigate any errors before using the
    results in Power BI.

**Important:** The SQL script is designed around the source table and
column names used in this project. If your imported files use different
names or data types, update the relevant SQL references before
execution. The script does not include a final
reconciliation/check-query section.

## 10. Repository Structure

A suggested GitHub repository structure:

``` text
zippto-night-owl-analytics/
│
├── README.md
│
├── SQL/
│   └── Zippto_Night_Owl_MySQL_Workbench_Final.sql
│
├── PowerBI/
│   └── <add your Power BI report file>
│
├── Data/
│   └── <add data files only if you are permitted to share them>
│
└── Images/
    └── <add dashboard screenshots>
```

Replace the placeholders with the files you choose to publish. Do not
upload confidential, personal, or restricted business data.

## 11. Business Recommendations

Based on the observed results:

-   Review night operations by city rather than expanding all cities
    equally.
-   Prioritise cost and operational improvements in Gurugram and
    Hyderabad, where night contribution per order was most negative.
-   Investigate whether Bengaluru can reach break-even through targeted
    improvements, since its night contribution per order was closest to
    zero.
-   Evaluate free delivery against contribution per assigned user, not
    only order growth.
-   Consider targeted or conditional incentives rather than applying
    free delivery universally.
-   Continue monitoring weekly order frequency to understand whether the
    observed decline in treatment lift persists.
-   Review the higher night refund rate and identify the main
    operational reasons behind it.

These are recommendations based on the analysed period and assumptions.
They should be reassessed with updated operating data before
implementation.

## 12. Limitations & Assumptions

-   Results depend on the quality and completeness of the supplied
    project data.
-   Cost and gross-margin calculations use the assumptions provided for
    this assessment.
-   Night-store costs are allocated using the project's active
    store-night approach.
-   Experiment findings apply to the observed assignment groups and
    analysis period.
-   A declining weekly treatment lift is an observed trend, not proof of
    a specific cause.
-   The report describes the analysed period; results may change with
    different dates, costs, or operating conditions.

## 13. Project Outcome

This project brings together SQL-based data preparation and business
analysis with Power BI reporting. It evaluates whether night-time
demand, customer engagement, delivery performance, and promotional
activity are supported by sustainable contribution economics.

------------------------------------------------------------------------

## Author

**Mohd Shakir**

**Skills demonstrated:** SQL, MySQL, Power BI, DAX, Data Cleaning, Data
Modelling, KPI Development, Unit Economics, A/B Testing, Experiment
Analysis, and Business Reporting.
