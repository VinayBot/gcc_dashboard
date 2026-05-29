/* ============================================================================
   GCC OPERATIONS DASHBOARD - SILVER LAYER
   ----------------------------------------------------------------------------
   Pattern : One typed, cleansed table per metric domain
   Source  : BRONZE.RAW_EVENTS  (single landing table, VARIANT payload)
   Rule    : No business logic / RAG calculation here - just schema flattening
   ============================================================================ */

USE DATABASE GCC_ODYSSEY;
USE SCHEMA SILVER;

/* ---------- 1. Staffing (Headcount snapshots) ---------- */
CREATE OR REPLACE TABLE SILVER.STG_HEADCOUNT AS
SELECT
    event_date                                  AS snapshot_date,
    payload:period::STRING                      AS period,
    payload:sow_id::STRING                      AS sow_id,
    payload:approved_hc::NUMBER                 AS approved_hc,
    payload:filled_hc::NUMBER                   AS filled_hc,
    COALESCE(payload:excluded_count::NUMBER, 0) AS excluded_count,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'HRIS' AND event_type = 'headcount_snapshot';

/* ---------- 2. Onboarding (Day-1 Readiness) ---------- */
CREATE OR REPLACE TABLE SILVER.STG_ONBOARDING AS
SELECT
    payload:consultant_id::STRING               AS consultant_id,
    payload:start_date::DATE                    AS start_date,
    payload:access_ready_date::DATE             AS access_ready_date,
    payload:systems_checked                     AS systems_checked,
    CASE WHEN payload:access_ready_date::DATE <= payload:start_date::DATE
         THEN 1 ELSE 0 END                      AS day1_ready_flag,
    DATE_TRUNC('month', payload:start_date::DATE) AS period_month,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'IT_PROVISIONING' AND event_type = 'joiner_access';

/* ---------- 3. Incidents (Response & Stabilisation SLA) ---------- */
CREATE OR REPLACE TABLE SILVER.STG_INCIDENTS AS
SELECT
    payload:incident_id::STRING                 AS incident_id,
    payload:sev::NUMBER                         AS sev,
    payload:raised_at::TIMESTAMP_NTZ            AS raised_at,
    payload:responded_at::TIMESTAMP_NTZ         AS responded_at,
    payload:resolved_at::TIMESTAMP_NTZ          AS resolved_at,
    payload:summary::STRING                     AS summary,
    COALESCE(payload:allcloud_dependency::BOOLEAN, FALSE) AS allcloud_dependency,
    /* response time in hours */
    DATEDIFF('minute', payload:raised_at::TIMESTAMP_NTZ,
                       payload:responded_at::TIMESTAMP_NTZ) / 60.0
                                                AS response_hours,
    /* stabilisation time in hours */
    DATEDIFF('minute', payload:raised_at::TIMESTAMP_NTZ,
                       payload:resolved_at::TIMESTAMP_NTZ) / 60.0
                                                AS stabilisation_hours,
    DATE_TRUNC('month', event_date)             AS period_month,
    event_date,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'INCIDENT_MGMT' AND event_type = 'incident';

/* ---------- 4. Attrition (Exits) ---------- */
CREATE OR REPLACE TABLE SILVER.STG_EXITS AS
SELECT
    payload:employee_id::STRING                 AS employee_id,
    payload:join_date::DATE                     AS join_date,
    payload:exit_date::DATE                     AS exit_date,
    payload:exit_type::STRING                   AS exit_type,
    payload:role_level::STRING                  AS role_level,
    DATE_TRUNC('month', payload:exit_date::DATE) AS period_month,
    CASE WHEN payload:exit_type::STRING = 'voluntary' THEN 1 ELSE 0 END
                                                AS voluntary_flag,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'EXIT_MGMT' AND event_type = 'employee_exit';

/* ---------- 5. Security Notifications ---------- */
CREATE OR REPLACE TABLE SILVER.STG_SECURITY_INCIDENTS AS
SELECT
    payload:incident_id::STRING                 AS incident_id,
    payload:identified_at::TIMESTAMP_NTZ        AS identified_at,
    payload:notification_sent_at::TIMESTAMP_NTZ AS notification_sent_at,
    payload:notified_by::STRING                 AS notified_by,
    payload:category::STRING                    AS category,
    payload:confirmed::BOOLEAN                  AS confirmed,
    DATEDIFF('minute', payload:identified_at::TIMESTAMP_NTZ,
                       payload:notification_sent_at::TIMESTAMP_NTZ) / 60.0
                                                AS notification_hours,
    DATE_TRUNC('month', event_date)             AS period_month,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'SECURITY' AND event_type = 'security_incident';

/* ---------- 6. Invoices ---------- */
CREATE OR REPLACE TABLE SILVER.STG_INVOICES AS
SELECT
    payload:invoice_id::STRING                  AS invoice_id,
    payload:period::STRING                      AS period,
    payload:submitted_date::DATE                AS submitted_date,
    payload:amount_usd::NUMBER                  AS amount_usd,
    /* Convert period (e.g. "2026-02") to first day of NEXT month, then count business days */
    LAST_DAY(TO_DATE(payload:period::STRING || '-01', 'YYYY-MM-DD'))
        AS period_end_date,
    DATEADD('day', 1, LAST_DAY(TO_DATE(payload:period::STRING || '-01', 'YYYY-MM-DD')))
        AS month_following_start,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'FINANCE' AND event_type = 'invoice_submission';

/* ---------- 7. Timesheet / Utilisation ---------- */
CREATE OR REPLACE TABLE SILVER.STG_UTILISATION AS
SELECT
    payload:employee_id::STRING                 AS employee_id,
    payload:period::STRING                      AS period,
    payload:hours_logged::NUMBER                AS hours_logged,
    payload:submission_date::DATE               AS submission_date,
    event_date,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'TIMESHEET' AND event_type = 'utilisation_submission';

CREATE OR REPLACE TABLE SILVER.STG_UTILISATION_SUMMARY AS
SELECT
    payload:period::STRING                      AS period,
    payload:total_employees::NUMBER             AS total_employees,
    payload:on_time_count::NUMBER               AS on_time_count,
    payload:late_count::NUMBER                  AS late_count,
    event_date,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'TIMESHEET' AND event_type = 'utilisation_summary';

/* ---------- 8. Vacancies / Recruitment ---------- */
CREATE OR REPLACE TABLE SILVER.STG_VACANCIES AS
SELECT
    payload:vacancy_id::STRING                  AS vacancy_id,
    payload:exit_date::DATE                     AS exit_date,
    payload:role_level::STRING                  AS role_level,
    payload:offer_accepted_date::DATE           AS offer_accepted_date,
    payload:start_date::DATE                    AS start_date,
    payload:status::STRING                      AS status,
    CASE WHEN payload:offer_accepted_date::DATE IS NOT NULL
         THEN DATEDIFF('day', payload:exit_date::DATE,
                              payload:offer_accepted_date::DATE)
         ELSE DATEDIFF('day', payload:exit_date::DATE, CURRENT_DATE())
    END                                         AS days_to_fill_or_age,
    ingested_at
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'RECRUITMENT' AND event_type = 'vacancy';

/* ---------- 9. Reference dimensions ---------- */
CREATE OR REPLACE TABLE SILVER.DIM_HOLIDAYS AS
SELECT
    event_date                                  AS holiday_date,
    payload:country::STRING                     AS country,
    payload:holiday::STRING                     AS holiday_name
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'REFERENCE' AND event_type = 'public_holiday';

CREATE OR REPLACE TABLE SILVER.DIM_SLA_THRESHOLDS AS
SELECT
    payload:metric::STRING                      AS metric,
    payload:unit::STRING                        AS unit,
    payload:target::FLOAT                       AS target_value,
    payload:amber::FLOAT                        AS amber_threshold,
    payload:red::FLOAT                          AS red_threshold,
    payload:higher_is_better::BOOLEAN           AS higher_is_better
FROM BRONZE.RAW_EVENTS
WHERE source_system = 'REFERENCE' AND event_type = 'sla_threshold';

/* ---------- 10. Sanity checks ---------- */
SELECT 'STG_HEADCOUNT' AS table_name, COUNT(*) AS rows FROM SILVER.STG_HEADCOUNT UNION ALL
SELECT 'STG_ONBOARDING', COUNT(*) FROM SILVER.STG_ONBOARDING UNION ALL
SELECT 'STG_INCIDENTS', COUNT(*) FROM SILVER.STG_INCIDENTS UNION ALL
SELECT 'STG_EXITS', COUNT(*) FROM SILVER.STG_EXITS UNION ALL
SELECT 'STG_SECURITY_INCIDENTS', COUNT(*) FROM SILVER.STG_SECURITY_INCIDENTS UNION ALL
SELECT 'STG_INVOICES', COUNT(*) FROM SILVER.STG_INVOICES UNION ALL
SELECT 'STG_UTILISATION', COUNT(*) FROM SILVER.STG_UTILISATION UNION ALL
SELECT 'STG_UTILISATION_SUMMARY', COUNT(*) FROM SILVER.STG_UTILISATION_SUMMARY UNION ALL
SELECT 'STG_VACANCIES', COUNT(*) FROM SILVER.STG_VACANCIES UNION ALL
SELECT 'DIM_HOLIDAYS', COUNT(*) FROM SILVER.DIM_HOLIDAYS UNION ALL
SELECT 'DIM_SLA_THRESHOLDS', COUNT(*) FROM SILVER.DIM_SLA_THRESHOLDS;
