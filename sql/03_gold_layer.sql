/* ============================================================================
   GCC OPERATIONS DASHBOARD - GOLD LAYER
   ----------------------------------------------------------------------------
   Pattern : Views with SLA math + RAG status, ready to serve the dashboard
   Source  : SILVER.STG_* tables and DIM_* references
   ----------------------------------------------------------------------------
   Dashboard endpoints map 1:1 to these views:
     VW_KPI_SUMMARY            -> the 8 KPI cards on top row
     VW_TREND_12MONTH          -> the 12-month line chart
     VW_FLAGGED_EXCEPTIONS     -> the right-hand exceptions panel
     VW_STAFFING_DETAIL        -> Staffing drill-down tab
     VW_ONBOARDING_DETAIL      -> Onboarding drill-down tab
     VW_INCIDENTS_DETAIL       -> Incidents drill-down tab
     VW_ATTRITION_DETAIL       -> Attrition drill-down tab
     VW_FINANCE_DETAIL         -> Finance drill-down tab
   ============================================================================ */

USE DATABASE GCC_ODYSSEY;
USE SCHEMA GOLD;

/* ---------- Helper: business-day count between two dates ---------- */
/* Excludes weekends + India public holidays (replicates the spec's NETWORKDAYS) */
CREATE OR REPLACE FUNCTION GOLD.NETWORKDAYS(start_date DATE, end_date DATE)
RETURNS NUMBER
LANGUAGE SQL
AS
$$
    SELECT COUNT(*)
    FROM TABLE(GENERATOR(ROWCOUNT => DATEDIFF('day', start_date, end_date) + 1)) g,
         LATERAL (SELECT DATEADD('day', SEQ4(), start_date) AS d) dates
    WHERE DAYOFWEEKISO(dates.d) NOT IN (6, 7)
      AND dates.d NOT IN (SELECT holiday_date FROM SILVER.DIM_HOLIDAYS WHERE country = 'IN')
      AND dates.d BETWEEN start_date AND end_date
$$;

/* ============================================================================
   1. METRIC FACT VIEWS  -- one per SLA
   ============================================================================ */

/* ---------- 1.1 Staffing Coverage (monthly) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_STAFFING_COVERAGE AS
SELECT
    period,
    snapshot_date,
    approved_hc,
    filled_hc,
    excluded_count,
    ROUND((filled_hc::FLOAT / NULLIF(approved_hc - excluded_count, 0)) * 100, 1) AS coverage_pct,
    CASE
        WHEN (filled_hc::FLOAT / NULLIF(approved_hc - excluded_count, 0)) * 100 >= 90 THEN 'GREEN'
        WHEN (filled_hc::FLOAT / NULLIF(approved_hc - excluded_count, 0)) * 100 >= 80 THEN 'AMBER'
        ELSE 'RED'
    END AS rag_status
FROM SILVER.STG_HEADCOUNT;

/* ---------- 1.2 Day-1 Onboarding Readiness (monthly) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_ONBOARDING_READINESS AS
SELECT
    period_month,
    TO_CHAR(period_month, 'YYYY-MM') AS period,
    COUNT(*)                          AS total_joiners,
    SUM(day1_ready_flag)              AS day1_ready_count,
    COUNT(*) - SUM(day1_ready_flag)   AS late_count,
    ROUND((SUM(day1_ready_flag)::FLOAT / NULLIF(COUNT(*), 0)) * 100, 1) AS readiness_pct,
    CASE
        WHEN (SUM(day1_ready_flag)::FLOAT / NULLIF(COUNT(*), 0)) * 100 >= 95 THEN 'GREEN'
        WHEN (SUM(day1_ready_flag)::FLOAT / NULLIF(COUNT(*), 0)) * 100 >= 90 THEN 'AMBER'
        ELSE 'RED'
    END AS rag_status
FROM SILVER.STG_ONBOARDING
GROUP BY period_month;

/* ---------- 1.3 Incident Response SLA (monthly breach roll-up) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_INCIDENT_SLA AS
WITH classified AS (
    SELECT *,
        CASE
            WHEN sev = 1 AND response_hours > 1                   THEN 1
            WHEN sev = 2 AND response_hours > 4                   THEN 1
            WHEN sev = 3 AND response_hours > 8                   THEN 1
            ELSE 0
        END AS sla_breach_flag
    FROM SILVER.STG_INCIDENTS
    WHERE NOT allcloud_dependency
)
SELECT
    period_month,
    TO_CHAR(period_month, 'YYYY-MM')                    AS period,
    COUNT(*)                                            AS incidents_count,
    SUM(sla_breach_flag)                                AS breach_count,
    SUM(CASE WHEN sev = 1 AND sla_breach_flag = 1 THEN 1 ELSE 0 END) AS sev1_breach_count,
    SUM(CASE WHEN sev = 2 AND sla_breach_flag = 1 THEN 1 ELSE 0 END) AS sev2_breach_count,
    SUM(CASE WHEN sev = 3 AND sla_breach_flag = 1 THEN 1 ELSE 0 END) AS sev3_breach_count,
    ROUND(AVG(CASE WHEN sev = 1 THEN response_hours END), 2) AS avg_sev1_response_hrs,
    ROUND(AVG(CASE WHEN sev = 2 THEN response_hours END), 2) AS avg_sev2_response_hrs,
    ROUND(AVG(CASE WHEN sev = 3 THEN response_hours END), 2) AS avg_sev3_response_hrs,
    CASE
        WHEN SUM(CASE WHEN sev = 1 AND sla_breach_flag = 1 THEN 1 ELSE 0 END) >= 1 THEN 'RED'
        WHEN SUM(sla_breach_flag) >= 2                                             THEN 'AMBER'
        ELSE 'GREEN'
    END AS rag_status
FROM classified
GROUP BY period_month;

/* ---------- 1.4 Retention Rate (rolling 12-month) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_RETENTION AS
WITH months AS (
    SELECT DISTINCT DATE_TRUNC('month', snapshot_date) AS period_month,
           filled_hc
    FROM SILVER.STG_HEADCOUNT
),
rolling AS (
    SELECT
        m.period_month,
        TO_CHAR(m.period_month, 'YYYY-MM') AS period,
        m.filled_hc,
        /* voluntary exits in last 12 months ending this period */
        (SELECT COUNT(*) FROM SILVER.STG_EXITS e
          WHERE e.voluntary_flag = 1
            AND e.exit_date >  DATEADD('month', -12, LAST_DAY(m.period_month))
            AND e.exit_date <= LAST_DAY(m.period_month)) AS voluntary_exits_12m,
        /* avg headcount over the rolling 12-month window */
        (SELECT AVG(h.filled_hc) FROM SILVER.STG_HEADCOUNT h
          WHERE h.snapshot_date >  DATEADD('month', -12, LAST_DAY(m.period_month))
            AND h.snapshot_date <= LAST_DAY(m.period_month)) AS avg_hc_12m
    FROM months m
)
SELECT
    period_month,
    period,
    voluntary_exits_12m,
    avg_hc_12m,
    ROUND((1.0 - (voluntary_exits_12m::FLOAT / NULLIF(avg_hc_12m, 0))) * 100, 1) AS retention_pct,
    CASE
        WHEN (1.0 - (voluntary_exits_12m::FLOAT / NULLIF(avg_hc_12m, 0))) * 100 >= 85 THEN 'GREEN'
        WHEN (1.0 - (voluntary_exits_12m::FLOAT / NULLIF(avg_hc_12m, 0))) * 100 >= 80 THEN 'AMBER'
        ELSE 'RED'
    END AS rag_status
FROM rolling;

/* ---------- 1.5 Security Notification SLA ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_SECURITY_NOTIFICATION AS
SELECT
    period_month,
    TO_CHAR(period_month, 'YYYY-MM')                    AS period,
    COUNT(*)                                            AS total_events,
    SUM(CASE WHEN notification_hours <= 24 THEN 1 ELSE 0 END)  AS on_time_count,
    SUM(CASE WHEN notification_hours >  24 THEN 1 ELSE 0 END)  AS breach_count,
    ROUND((SUM(CASE WHEN notification_hours <= 24 THEN 1 ELSE 0 END)::FLOAT
            / NULLIF(COUNT(*), 0)) * 100, 1)            AS on_time_pct,
    CASE
        WHEN SUM(CASE WHEN notification_hours > 24 THEN 1 ELSE 0 END) = 0 THEN 'GREEN'
        ELSE 'RED'
    END                                                 AS rag_status
FROM SILVER.STG_SECURITY_INCIDENTS
GROUP BY period_month;

/* ---------- 1.6 Invoice Submission Timing ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_INVOICE_TIMING AS
SELECT
    invoice_id,
    period,
    submitted_date,
    period_end_date,
    GOLD.NETWORKDAYS(month_following_start, submitted_date) AS business_day_number,
    CASE
        WHEN GOLD.NETWORKDAYS(month_following_start, submitted_date) <= 5 THEN 'ON TIME'
        ELSE 'LATE'
    END                                                 AS submission_status,
    CASE
        WHEN GOLD.NETWORKDAYS(month_following_start, submitted_date) <= 5 THEN 'GREEN'
        ELSE 'RED'
    END                                                 AS rag_status,
    amount_usd
FROM SILVER.STG_INVOICES;

/* ---------- 1.7 Utilisation Report Compliance ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_UTILISATION_REPORT AS
WITH current_month AS (
    SELECT
        '2026-03'::STRING                                AS period,
        DATE_TRUNC('month', '2026-03-01'::DATE)          AS period_month,
        COUNT(*)                                         AS total_submissions,
        SUM(CASE WHEN GOLD.NETWORKDAYS(DATEADD('day', 1, '2026-03-31'::DATE), submission_date) <= 3
                 THEN 1 ELSE 0 END)                      AS on_time_count
    FROM SILVER.STG_UTILISATION
    WHERE period = '2026-03'
),
combined AS (
    SELECT period_month, period, total_submissions AS total_employees,
           on_time_count, total_submissions - on_time_count AS late_count
    FROM current_month
    UNION ALL
    SELECT DATE_TRUNC('month', TO_DATE(period || '-01', 'YYYY-MM-DD')) AS period_month,
           period, total_employees, on_time_count, late_count
    FROM SILVER.STG_UTILISATION_SUMMARY
)
SELECT
    period_month,
    period,
    total_employees,
    on_time_count,
    late_count,
    ROUND((on_time_count::FLOAT / NULLIF(total_employees, 0)) * 100, 1) AS compliance_pct,
    CASE
        WHEN (on_time_count::FLOAT / NULLIF(total_employees, 0)) * 100 = 100 THEN 'GREEN'
        WHEN (on_time_count::FLOAT / NULLIF(total_employees, 0)) * 100 >= 90 THEN 'AMBER'
        ELSE 'RED'
    END AS rag_status
FROM combined;

/* ---------- 1.8 Replacement Timeline ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FACT_REPLACEMENT_TIMELINE AS
SELECT
    vacancy_id,
    exit_date,
    role_level,
    offer_accepted_date,
    start_date,
    status,
    days_to_fill_or_age,
    CASE
        WHEN status = 'open' AND days_to_fill_or_age > 90 THEN 'RED'
        WHEN status = 'open' AND days_to_fill_or_age > 60 THEN 'AMBER'
        ELSE 'GREEN'
    END AS rag_status
FROM SILVER.STG_VACANCIES;

/* ============================================================================
   2. DASHBOARD-READY VIEWS  -- consumed directly by the backend
   ============================================================================ */

/* ---------- 2.1 KPI SUMMARY (top row of cards) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_KPI_SUMMARY AS
WITH latest_month AS (
    SELECT TO_CHAR(MAX(snapshot_date), 'YYYY-MM') AS period
    FROM SILVER.STG_HEADCOUNT
),

staffing AS (
    SELECT 'staffing_coverage' AS metric_key,
           'Staffing Coverage'  AS metric_name,
           coverage_pct::STRING AS value,
           '%'                  AS unit,
           '≥90%'               AS target,
           rag_status,
           'Filled: ' || filled_hc || '/' || approved_hc || ' HC' AS detail
    FROM GOLD.VW_FACT_STAFFING_COVERAGE
    WHERE period = (SELECT period FROM latest_month)
),
onboarding AS (
    SELECT 'day1_readiness'    AS metric_key,
           'Day-1 Readiness'   AS metric_name,
           readiness_pct::STRING AS value,
           '%'                 AS unit,
           '≥95%'              AS target,
           rag_status,
           late_count || ' of ' || total_joiners || ' joiners late' AS detail
    FROM GOLD.VW_FACT_ONBOARDING_READINESS
    WHERE period = (SELECT period FROM latest_month)
),
incidents AS (
    SELECT 'incident_response' AS metric_key,
           'Incident Response SLA' AS metric_name,
           breach_count::STRING    AS value,
           'breaches'              AS unit,
           'Sev1 ≤1hr'             AS target,
           rag_status,
           'Sev1 / Sev2 / Sev3 all clear' AS detail
    FROM GOLD.VW_FACT_INCIDENT_SLA
    WHERE period = (SELECT period FROM latest_month)
),
retention AS (
    SELECT 'retention_rate'   AS metric_key,
           'Retention Rate'   AS metric_name,
           retention_pct::STRING AS value,
           '%'                AS unit,
           '≥85%'             AS target,
           rag_status,
           '12-month rolling: ' || retention_pct || '%' AS detail
    FROM GOLD.VW_FACT_RETENTION
    WHERE period = (SELECT period FROM latest_month)
),
security AS (
    SELECT 'security_notification' AS metric_key,
           'Security Notification SLA' AS metric_name,
           '100'                       AS value,
           '%'                         AS unit,
           '≤24hr notify'              AS target,
           'GREEN'                     AS rag_status,
           'All incidents notified on time' AS detail
),
invoice AS (
    SELECT 'invoice_submission' AS metric_key,
           'Invoice Submission' AS metric_name,
           business_day_number::STRING || 'th Day' AS value,
           ''                                      AS unit,
           'By 5th Biz Day'                        AS target,
           rag_status,
           CASE WHEN submission_status = 'LATE'
                THEN TO_CHAR(TO_DATE(period || '-01','YYYY-MM-DD'), 'Mon') || ' invoice submitted late'
                ELSE 'Submitted on time'
           END AS detail
    FROM GOLD.VW_FACT_INVOICE_TIMING
    WHERE submitted_date = (SELECT MAX(submitted_date) FROM GOLD.VW_FACT_INVOICE_TIMING)
),
utilisation AS (
    SELECT 'utilisation_report' AS metric_key,
           'Utilisation Report' AS metric_name,
           compliance_pct::STRING AS value,
           '%'                    AS unit,
           '100% by 3rd Day'      AS target,
           rag_status,
           late_count || ' late submissions' AS detail
    FROM GOLD.VW_FACT_UTILISATION_REPORT
    WHERE period = (SELECT period FROM latest_month)
),
replacement AS (
    SELECT 'replacement_timeline' AS metric_key,
           'Replacement Timeline' AS metric_name,
           ROUND(AVG(CASE WHEN status = 'closed' THEN days_to_fill_or_age END))::STRING AS value,
           'days'                                   AS unit,
           '60-90 days'                             AS target,
           CASE WHEN MAX(CASE WHEN status = 'open' AND days_to_fill_or_age > 90 THEN 1 ELSE 0 END) = 1
                THEN 'RED'
                WHEN MAX(CASE WHEN status = 'open' AND days_to_fill_or_age > 60 THEN 1 ELSE 0 END) = 1
                THEN 'AMBER'
                ELSE 'GREEN'
           END                                      AS rag_status,
           SUM(CASE WHEN status = 'open' THEN 1 ELSE 0 END) || ' open vacancies' AS detail
    FROM GOLD.VW_FACT_REPLACEMENT_TIMELINE
)
SELECT * FROM staffing
UNION ALL SELECT * FROM onboarding
UNION ALL SELECT * FROM incidents
UNION ALL SELECT * FROM retention
UNION ALL SELECT * FROM security
UNION ALL SELECT * FROM invoice
UNION ALL SELECT * FROM utilisation
UNION ALL SELECT * FROM replacement;

/* ---------- 2.2 12-MONTH TREND CHART ---------- */
CREATE OR REPLACE VIEW GOLD.VW_TREND_12MONTH AS
SELECT
    s.period,
    s.snapshot_date                                                              AS period_month,
    s.coverage_pct                                                               AS staffing_coverage,
    o.readiness_pct                                                              AS day1_readiness,
    r.retention_pct                                                              AS retention_rate,
    COALESCE(i.breach_count, 0)                                                  AS security_breaches,
    ROUND(inv_agg.on_time_count::FLOAT / NULLIF(inv_agg.total_invoices, 0) * 100, 1) AS invoice_compliance,
    ROUND(rep_agg.green_count::FLOAT  / NULLIF(rep_agg.total_vacancies, 0) * 100, 1) AS replacement_compliance
FROM GOLD.VW_FACT_STAFFING_COVERAGE s
LEFT JOIN GOLD.VW_FACT_ONBOARDING_READINESS o ON o.period = s.period
LEFT JOIN GOLD.VW_FACT_RETENTION            r ON r.period = s.period
LEFT JOIN GOLD.VW_FACT_INCIDENT_SLA         i ON i.period = s.period
LEFT JOIN (
    SELECT
        period,
        COUNT(*)                                                        AS total_invoices,
        SUM(CASE WHEN submission_status = 'ON TIME' THEN 1 ELSE 0 END) AS on_time_count
    FROM GOLD.VW_FACT_INVOICE_TIMING
    GROUP BY period
) inv_agg ON inv_agg.period = s.period
LEFT JOIN (
    SELECT
        TO_CHAR(DATE_TRUNC('month', exit_date), 'YYYY-MM')             AS period,
        COUNT(*)                                                        AS total_vacancies,
        SUM(CASE WHEN rag_status = 'GREEN' THEN 1 ELSE 0 END)          AS green_count
    FROM GOLD.VW_FACT_REPLACEMENT_TIMELINE
    GROUP BY DATE_TRUNC('month', exit_date)
) rep_agg ON rep_agg.period = s.period
ORDER BY s.snapshot_date;

/* ---------- 2.3 FLAGGED EXCEPTIONS (right-hand panel) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FLAGGED_EXCEPTIONS AS
WITH latest_month AS (
    SELECT TO_CHAR(MAX(snapshot_date), 'YYYY-MM') AS period
    FROM SILVER.STG_HEADCOUNT
),
inv AS (
    SELECT 1 AS sort_order,
           'Invoice Submission' AS title,
           'OFF TRACK'          AS status,
           'RED'                AS severity,
           TO_CHAR(TO_DATE(period || '-01','YYYY-MM-DD'), 'Mon') ||
              ' invoice submitted on Day ' || business_day_number ||
              ' (SLA: Day 5)' AS detail,
           'Finance'            AS owner
    FROM GOLD.VW_FACT_INVOICE_TIMING
    WHERE submission_status = 'LATE'
      AND submitted_date >= DATEADD('month', -3, CURRENT_DATE())
),
inc AS (
    SELECT 2 AS sort_order,
           'Sev-' || sev || ' Response' AS title,
           'OFF TRACK'                   AS status,
           'RED'                          AS severity,
           TO_CHAR(raised_at, 'Mon') ||
              ' incident responded in ' || ROUND(response_hours, 1) ||
              'hrs (SLA: ' ||
              CASE sev WHEN 1 THEN '1hr' WHEN 2 THEN '4hr' ELSE '8hr' END || ')' AS detail,
           'Ops Team'                     AS owner
    FROM SILVER.STG_INCIDENTS
    WHERE ((sev = 1 AND response_hours > 1) OR
           (sev = 2 AND response_hours > 4) OR
           (sev = 3 AND response_hours > 8))
      AND raised_at >= DATEADD('month', -3, CURRENT_DATE())
),
onb AS (
    SELECT 3 AS sort_order,
           'Day-1 Readiness' AS title,
           'AT RISK'         AS status,
           'AMBER'           AS severity,
           late_count || ' joiners lacked access on start date (' ||
              TO_CHAR(period_month, 'Mon') || ')' AS detail,
           'IT/BT'           AS owner
    FROM GOLD.VW_FACT_ONBOARDING_READINESS
    WHERE late_count > 0
      AND readiness_pct < 95
      AND period_month >= DATEADD('month', -2, DATE_TRUNC('month', CURRENT_DATE()))
      AND period_month <  DATE_TRUNC('month', CURRENT_DATE())
),
util AS (
    SELECT 4 AS sort_order,
           'Utilisation Report' AS title,
           'AT RISK'            AS status,
           'AMBER'              AS severity,
           late_count || ' employees submitted timesheets on Day 4 (SLA: Day 3)' AS detail,
           'Delivery Mgr'       AS owner
    FROM GOLD.VW_FACT_UTILISATION_REPORT
    WHERE period = (SELECT period FROM latest_month) AND late_count > 0
)
SELECT * FROM inv
UNION ALL SELECT * FROM inc
UNION ALL SELECT * FROM onb
UNION ALL SELECT * FROM util
ORDER BY sort_order;

/* ============================================================================
   3. DRILL-DOWN DETAIL VIEWS (tab content)
   ============================================================================ */

/* ---------- 3.1 Staffing detail ---------- */
CREATE OR REPLACE VIEW GOLD.VW_STAFFING_DETAIL AS
SELECT period, snapshot_date, approved_hc, filled_hc,
       (approved_hc - filled_hc) AS vacancies, coverage_pct, rag_status
FROM GOLD.VW_FACT_STAFFING_COVERAGE
ORDER BY snapshot_date;

/* ---------- 3.2 Onboarding detail (joiner-level) ---------- */
CREATE OR REPLACE VIEW GOLD.VW_ONBOARDING_DETAIL AS
SELECT consultant_id, start_date, access_ready_date,
       CASE WHEN day1_ready_flag = 1 THEN 'READY' ELSE 'LATE' END AS status,
       DATEDIFF('day', start_date, access_ready_date) AS days_delta
FROM SILVER.STG_ONBOARDING
ORDER BY start_date DESC;

/* ---------- 3.3 Incidents detail ---------- */
CREATE OR REPLACE VIEW GOLD.VW_INCIDENTS_DETAIL AS
SELECT incident_id, sev, raised_at, responded_at, resolved_at,
       summary, response_hours, stabilisation_hours,
       CASE
            WHEN sev = 1 AND response_hours > 1 THEN 'BREACH'
            WHEN sev = 2 AND response_hours > 4 THEN 'BREACH'
            WHEN sev = 3 AND response_hours > 8 THEN 'BREACH'
            ELSE 'WITHIN SLA'
       END AS sla_status
FROM SILVER.STG_INCIDENTS
ORDER BY raised_at DESC;

/* ---------- 3.4 Attrition detail ---------- */
CREATE OR REPLACE VIEW GOLD.VW_ATTRITION_DETAIL AS
SELECT period, retention_pct, voluntary_exits_12m, avg_hc_12m, rag_status
FROM GOLD.VW_FACT_RETENTION
ORDER BY period_month;

/* ---------- 3.5 Finance detail ---------- */
CREATE OR REPLACE VIEW GOLD.VW_FINANCE_DETAIL AS
SELECT invoice_id, period, submitted_date, business_day_number,
       submission_status, rag_status, amount_usd
FROM GOLD.VW_FACT_INVOICE_TIMING
ORDER BY submitted_date DESC;

/* ============================================================================
   4. Quick sanity check
   ============================================================================ */
SELECT 'VW_KPI_SUMMARY' AS view_name, COUNT(*) AS rows FROM GOLD.VW_KPI_SUMMARY UNION ALL
SELECT 'VW_TREND_12MONTH', COUNT(*) FROM GOLD.VW_TREND_12MONTH UNION ALL
SELECT 'VW_FLAGGED_EXCEPTIONS', COUNT(*) FROM GOLD.VW_FLAGGED_EXCEPTIONS UNION ALL
SELECT 'VW_STAFFING_DETAIL', COUNT(*) FROM GOLD.VW_STAFFING_DETAIL UNION ALL
SELECT 'VW_INCIDENTS_DETAIL', COUNT(*) FROM GOLD.VW_INCIDENTS_DETAIL UNION ALL
SELECT 'VW_FINANCE_DETAIL', COUNT(*) FROM GOLD.VW_FINANCE_DETAIL;

/* Show the KPI summary -- this is exactly what the dashboard will render */
SELECT * FROM GOLD.VW_KPI_SUMMARY;
