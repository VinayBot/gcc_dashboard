/* ============================================================================
   GCC OPERATIONS DASHBOARD - BRONZE LAYER
   ----------------------------------------------------------------------------
   Pattern   : Single raw landing table (one table for ALL source systems)
   Storage   : VARIANT payload preserves the source schema exactly as received
   Purpose   : Immutable, auditable, append-only landing zone
   ----------------------------------------------------------------------------
   Run order : 01_bronze_setup.sql  ->  02_silver_layer.sql  ->  03_gold_layer.sql
   ============================================================================ */

/* ---------- 1. Database + schemas ---------- */
CREATE DATABASE IF NOT EXISTS GCC_ODYSSEY;
USE DATABASE GCC_ODYSSEY;

CREATE SCHEMA IF NOT EXISTS BRONZE;
CREATE SCHEMA IF NOT EXISTS SILVER;
CREATE SCHEMA IF NOT EXISTS GOLD;

USE SCHEMA BRONZE;

/* ---------- 2. Single raw events landing table ---------- */
CREATE OR REPLACE TABLE BRONZE.RAW_EVENTS (
    event_id        NUMBER          AUTOINCREMENT START 1 INCREMENT 1,
    source_system   VARCHAR(50)     NOT NULL,   -- HRIS, IT_PROVISIONING, INCIDENT_MGMT, EXIT_MGMT, SECURITY, FINANCE, TIMESHEET, RECRUITMENT, REFERENCE
    event_type      VARCHAR(100)    NOT NULL,   -- domain-specific event type
    event_date      DATE            NOT NULL,   -- business date the event belongs to
    payload         VARIANT         NOT NULL,   -- raw, source-shaped JSON
    ingested_at     TIMESTAMP_NTZ   DEFAULT CURRENT_TIMESTAMP(),
    PRIMARY KEY (event_id)
);

/* Truncate so the script is idempotent */
TRUNCATE TABLE BRONZE.RAW_EVENTS;

/* ============================================================================
   3. DEMO DATA - one INSERT block per source system
   ----------------------------------------------------------------------------
   Numbers are calibrated to produce the dashboard mockup values:
     - Staffing Coverage     95% (38/40)        ON TRACK
     - Day-1 Readiness       89% (42/47)        AT RISK
     - Incident Response     0 breaches in Mar  ON TRACK (Jan Sev-1 breached)
     - Retention             88% (rolling 12m)  ON TRACK
     - Security Notif        100%               ON TRACK
     - Invoice Submission    Feb on Day 6       OFF TRACK
     - Utilisation Report    92% (35/38)        AT RISK
     - Replacement Timeline  74 days, 2 open    ON TRACK
   ============================================================================ */

/* ---------- 3.1 HRIS - monthly headcount snapshots (Apr 2025 -> Mar 2026) ---------- */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'HRIS', 'headcount_snapshot', column1::DATE,
       PARSE_JSON(column2)
FROM VALUES
  ('2025-04-30', '{"period":"2025-04","sow_id":"SOW-001","approved_hc":35,"filled_hc":30,"excluded_count":0}'),
  ('2025-05-31', '{"period":"2025-05","sow_id":"SOW-001","approved_hc":36,"filled_hc":32,"excluded_count":0}'),
  ('2025-06-30', '{"period":"2025-06","sow_id":"SOW-001","approved_hc":37,"filled_hc":33,"excluded_count":0}'),
  ('2025-07-31', '{"period":"2025-07","sow_id":"SOW-001","approved_hc":38,"filled_hc":35,"excluded_count":0}'),
  ('2025-08-31', '{"period":"2025-08","sow_id":"SOW-001","approved_hc":38,"filled_hc":33,"excluded_count":1}'),
  ('2025-09-30', '{"period":"2025-09","sow_id":"SOW-001","approved_hc":38,"filled_hc":34,"excluded_count":0}'),
  ('2025-10-31', '{"period":"2025-10","sow_id":"SOW-001","approved_hc":39,"filled_hc":34,"excluded_count":0}'),  -- 87% -> ~88
  ('2025-11-30', '{"period":"2025-11","sow_id":"SOW-001","approved_hc":40,"filled_hc":33,"excluded_count":1}'),  -- 82%
  ('2025-12-31', '{"period":"2025-12","sow_id":"SOW-001","approved_hc":40,"filled_hc":37,"excluded_count":0}'),  -- 92%
  ('2026-01-31', '{"period":"2026-01","sow_id":"SOW-001","approved_hc":40,"filled_hc":35,"excluded_count":0}'),  -- 87%
  ('2026-02-28', '{"period":"2026-02","sow_id":"SOW-001","approved_hc":40,"filled_hc":34,"excluded_count":0}'),  -- 85%
  ('2026-03-31', '{"period":"2026-03","sow_id":"SOW-001","approved_hc":40,"filled_hc":38,"excluded_count":0}'); -- 95% CURRENT

/* ---------- 3.2 IT_PROVISIONING - joiner access events ----------
   Day-1 ready = access_ready_date <= start_date
   Trend     :   Oct 91 / Nov 88 / Dec 95 / Jan 89 / Feb 87 / Mar 89
   Current   :   Mar 2026 = 42/47 ready = 89.36%
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'IT_PROVISIONING', 'joiner_access', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  /* Oct 2025 : 11 joiners, 10 ready (90.9%) */
  ('2025-10-06', '{"consultant_id":"C-1001","start_date":"2025-10-06","access_ready_date":"2025-10-05","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-13', '{"consultant_id":"C-1002","start_date":"2025-10-13","access_ready_date":"2025-10-13","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-13', '{"consultant_id":"C-1003","start_date":"2025-10-13","access_ready_date":"2025-10-15","systems_checked":["AD"]}'),
  ('2025-10-20', '{"consultant_id":"C-1004","start_date":"2025-10-20","access_ready_date":"2025-10-19","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-20', '{"consultant_id":"C-1005","start_date":"2025-10-20","access_ready_date":"2025-10-20","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-20', '{"consultant_id":"C-1006","start_date":"2025-10-20","access_ready_date":"2025-10-19","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-27', '{"consultant_id":"C-1007","start_date":"2025-10-27","access_ready_date":"2025-10-27","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-27', '{"consultant_id":"C-1008","start_date":"2025-10-27","access_ready_date":"2025-10-26","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-27', '{"consultant_id":"C-1009","start_date":"2025-10-27","access_ready_date":"2025-10-27","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-27', '{"consultant_id":"C-1010","start_date":"2025-10-27","access_ready_date":"2025-10-26","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-10-27', '{"consultant_id":"C-1011","start_date":"2025-10-27","access_ready_date":"2025-10-26","systems_checked":["AD","VPN","JIRA"]}'),
  /* Nov 2025 : 8 joiners, 7 ready (87.5%) */
  ('2025-11-03', '{"consultant_id":"C-1101","start_date":"2025-11-03","access_ready_date":"2025-11-02","systems_checked":["AD","VPN"]}'),
  ('2025-11-03', '{"consultant_id":"C-1102","start_date":"2025-11-03","access_ready_date":"2025-11-05","systems_checked":["AD"]}'),
  ('2025-11-10', '{"consultant_id":"C-1103","start_date":"2025-11-10","access_ready_date":"2025-11-09","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-11-10', '{"consultant_id":"C-1104","start_date":"2025-11-10","access_ready_date":"2025-11-10","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-11-17', '{"consultant_id":"C-1105","start_date":"2025-11-17","access_ready_date":"2025-11-16","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-11-17', '{"consultant_id":"C-1106","start_date":"2025-11-17","access_ready_date":"2025-11-16","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-11-24', '{"consultant_id":"C-1107","start_date":"2025-11-24","access_ready_date":"2025-11-23","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-11-24', '{"consultant_id":"C-1108","start_date":"2025-11-24","access_ready_date":"2025-11-24","systems_checked":["AD","VPN","JIRA"]}'),
  /* Dec 2025 : 19 joiners, 18 ready (94.7%) */
  ('2025-12-01', '{"consultant_id":"C-1201","start_date":"2025-12-01","access_ready_date":"2025-11-30","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-01', '{"consultant_id":"C-1202","start_date":"2025-12-01","access_ready_date":"2025-12-01","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-01', '{"consultant_id":"C-1203","start_date":"2025-12-01","access_ready_date":"2025-12-03","systems_checked":["AD"]}'),
  ('2025-12-08', '{"consultant_id":"C-1204","start_date":"2025-12-08","access_ready_date":"2025-12-07","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-08', '{"consultant_id":"C-1205","start_date":"2025-12-08","access_ready_date":"2025-12-08","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-08', '{"consultant_id":"C-1206","start_date":"2025-12-08","access_ready_date":"2025-12-08","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-08', '{"consultant_id":"C-1207","start_date":"2025-12-08","access_ready_date":"2025-12-07","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1208","start_date":"2025-12-15","access_ready_date":"2025-12-14","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1209","start_date":"2025-12-15","access_ready_date":"2025-12-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1210","start_date":"2025-12-15","access_ready_date":"2025-12-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1211","start_date":"2025-12-15","access_ready_date":"2025-12-14","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1212","start_date":"2025-12-15","access_ready_date":"2025-12-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-15', '{"consultant_id":"C-1213","start_date":"2025-12-15","access_ready_date":"2025-12-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-22', '{"consultant_id":"C-1214","start_date":"2025-12-22","access_ready_date":"2025-12-21","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-22', '{"consultant_id":"C-1215","start_date":"2025-12-22","access_ready_date":"2025-12-22","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-22', '{"consultant_id":"C-1216","start_date":"2025-12-22","access_ready_date":"2025-12-21","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-29', '{"consultant_id":"C-1217","start_date":"2025-12-29","access_ready_date":"2025-12-28","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-29', '{"consultant_id":"C-1218","start_date":"2025-12-29","access_ready_date":"2025-12-29","systems_checked":["AD","VPN","JIRA"]}'),
  ('2025-12-29', '{"consultant_id":"C-1219","start_date":"2025-12-29","access_ready_date":"2025-12-29","systems_checked":["AD","VPN","JIRA"]}'),
  /* Jan 2026 : 9 joiners, 8 ready (88.9%) */
  ('2026-01-05', '{"consultant_id":"C-2001","start_date":"2026-01-05","access_ready_date":"2026-01-04","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-05', '{"consultant_id":"C-2002","start_date":"2026-01-05","access_ready_date":"2026-01-05","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-05', '{"consultant_id":"C-2003","start_date":"2026-01-05","access_ready_date":"2026-01-07","systems_checked":["AD"]}'),
  ('2026-01-12', '{"consultant_id":"C-2004","start_date":"2026-01-12","access_ready_date":"2026-01-11","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-12', '{"consultant_id":"C-2005","start_date":"2026-01-12","access_ready_date":"2026-01-12","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-19', '{"consultant_id":"C-2006","start_date":"2026-01-19","access_ready_date":"2026-01-18","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-19', '{"consultant_id":"C-2007","start_date":"2026-01-19","access_ready_date":"2026-01-19","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-26', '{"consultant_id":"C-2008","start_date":"2026-01-26","access_ready_date":"2026-01-25","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-01-26', '{"consultant_id":"C-2009","start_date":"2026-01-26","access_ready_date":"2026-01-26","systems_checked":["AD","VPN","JIRA"]}'),
  /* Feb 2026 : 15 joiners, 13 ready (86.7%) - 2 LATE feeds the flagged exception */
  ('2026-02-02', '{"consultant_id":"C-2101","start_date":"2026-02-02","access_ready_date":"2026-02-01","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-02', '{"consultant_id":"C-2102","start_date":"2026-02-02","access_ready_date":"2026-02-04","systems_checked":["AD"]}'),
  ('2026-02-09', '{"consultant_id":"C-2103","start_date":"2026-02-09","access_ready_date":"2026-02-08","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-09', '{"consultant_id":"C-2104","start_date":"2026-02-09","access_ready_date":"2026-02-09","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-09', '{"consultant_id":"C-2105","start_date":"2026-02-09","access_ready_date":"2026-02-11","systems_checked":["AD"]}'),
  ('2026-02-16', '{"consultant_id":"C-2106","start_date":"2026-02-16","access_ready_date":"2026-02-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-16', '{"consultant_id":"C-2107","start_date":"2026-02-16","access_ready_date":"2026-02-16","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-16', '{"consultant_id":"C-2108","start_date":"2026-02-16","access_ready_date":"2026-02-15","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2109","start_date":"2026-02-23","access_ready_date":"2026-02-22","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2110","start_date":"2026-02-23","access_ready_date":"2026-02-23","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2111","start_date":"2026-02-23","access_ready_date":"2026-02-22","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2112","start_date":"2026-02-23","access_ready_date":"2026-02-23","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2113","start_date":"2026-02-23","access_ready_date":"2026-02-22","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2114","start_date":"2026-02-23","access_ready_date":"2026-02-23","systems_checked":["AD","VPN","JIRA"]}'),
  ('2026-02-23', '{"consultant_id":"C-2115","start_date":"2026-02-23","access_ready_date":"2026-02-23","systems_checked":["AD","VPN","JIRA"]}');

/* Mar 2026 : 47 joiners, 42 ready (89.36%) — generated programmatically */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'IT_PROVISIONING', 'joiner_access',
       DATEADD(day, (seq4() % 28), '2026-03-01'::DATE),
       OBJECT_CONSTRUCT(
         'consultant_id', 'C-22' || LPAD(seq4()::STRING, 3, '0'),
         'start_date',    DATEADD(day, (seq4() % 28), '2026-03-01'::DATE)::STRING,
         'access_ready_date',
            CASE WHEN seq4() < 42
                 THEN DATEADD(day, (seq4() % 28) - 1, '2026-03-01'::DATE)::STRING
                 ELSE DATEADD(day, (seq4() % 28) + 2, '2026-03-01'::DATE)::STRING
            END,
         'systems_checked', ARRAY_CONSTRUCT('AD','VPN','JIRA')
       )
FROM TABLE(GENERATOR(ROWCOUNT => 47));

/* ---------- 3.3 INCIDENT_MGMT - response & stabilisation events ----------
   Sev1: response <= 1hr   Sev2: <= 4hr   Sev3: <= 8 business hours
   Demo : Jan 2026 Sev-1 BREACH (2.1hrs) — feeds flagged exception
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'INCIDENT_MGMT', 'incident', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-10-08', '{"incident_id":"INC-1001","sev":2,"raised_at":"2025-10-08 10:00:00","responded_at":"2025-10-08 11:30:00","resolved_at":"2025-10-08 16:00:00","summary":"VPN access outage","allcloud_dependency":false}'),
  ('2025-10-22', '{"incident_id":"INC-1002","sev":3,"raised_at":"2025-10-22 09:00:00","responded_at":"2025-10-22 11:15:00","resolved_at":"2025-10-23 12:00:00","summary":"User permission request","allcloud_dependency":false}'),
  ('2025-11-05', '{"incident_id":"INC-1101","sev":2,"raised_at":"2025-11-05 14:00:00","responded_at":"2025-11-05 15:30:00","resolved_at":"2025-11-06 10:00:00","summary":"Email DL not provisioning","allcloud_dependency":false}'),
  ('2025-11-18', '{"incident_id":"INC-1102","sev":3,"raised_at":"2025-11-18 11:00:00","responded_at":"2025-11-18 14:00:00","resolved_at":"2025-11-19 11:00:00","summary":"Laptop replacement request","allcloud_dependency":false}'),
  ('2025-12-03', '{"incident_id":"INC-1201","sev":1,"raised_at":"2025-12-03 22:00:00","responded_at":"2025-12-03 22:35:00","resolved_at":"2025-12-04 01:00:00","summary":"Suspected unauthorized access attempt","allcloud_dependency":false}'),
  ('2025-12-12', '{"incident_id":"INC-1202","sev":3,"raised_at":"2025-12-12 10:00:00","responded_at":"2025-12-12 13:00:00","resolved_at":"2025-12-13 11:00:00","summary":"Jira workflow issue","allcloud_dependency":false}'),
  /* Jan 2026 - the BREACH */
  ('2026-01-09', '{"incident_id":"INC-2001","sev":1,"raised_at":"2026-01-09 02:00:00","responded_at":"2026-01-09 04:06:00","resolved_at":"2026-01-09 06:30:00","summary":"Production database failover triggered","allcloud_dependency":false,"breach_reason":"On-call paging delay"}'),
  ('2026-01-15', '{"incident_id":"INC-2002","sev":2,"raised_at":"2026-01-15 09:00:00","responded_at":"2026-01-15 10:45:00","resolved_at":"2026-01-15 17:00:00","summary":"GitHub Enterprise SSO outage","allcloud_dependency":true}'),
  ('2026-01-28', '{"incident_id":"INC-2003","sev":3,"raised_at":"2026-01-28 11:00:00","responded_at":"2026-01-28 16:00:00","resolved_at":"2026-01-29 14:00:00","summary":"MFA enrollment issue","allcloud_dependency":false}'),
  ('2026-02-04', '{"incident_id":"INC-2101","sev":2,"raised_at":"2026-02-04 13:00:00","responded_at":"2026-02-04 14:30:00","resolved_at":"2026-02-04 19:00:00","summary":"VPN dropping for India users","allcloud_dependency":false}'),
  ('2026-02-19', '{"incident_id":"INC-2102","sev":3,"raised_at":"2026-02-19 08:00:00","responded_at":"2026-02-19 12:00:00","resolved_at":"2026-02-20 09:00:00","summary":"Shared drive permission","allcloud_dependency":false}'),
  /* Mar 2026 - all clear, 0 breaches */
  ('2026-03-04', '{"incident_id":"INC-2201","sev":2,"raised_at":"2026-03-04 11:00:00","responded_at":"2026-03-04 12:15:00","resolved_at":"2026-03-04 18:00:00","summary":"SSO certificate refresh","allcloud_dependency":false}'),
  ('2026-03-11', '{"incident_id":"INC-2202","sev":3,"raised_at":"2026-03-11 10:00:00","responded_at":"2026-03-11 14:30:00","resolved_at":"2026-03-12 11:00:00","summary":"Slack channel access","allcloud_dependency":false}'),
  ('2026-03-17', '{"incident_id":"INC-2203","sev":3,"raised_at":"2026-03-17 09:00:00","responded_at":"2026-03-17 13:00:00","resolved_at":"2026-03-18 10:00:00","summary":"Email DL request","allcloud_dependency":false}');

/* ---------- 3.4 EXIT_MGMT - employee exits ----------
   ~4 voluntary exits over rolling 12 months -> 88% retention against avg HC of ~35
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'EXIT_MGMT', 'employee_exit', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-05-15', '{"employee_id":"E-501","join_date":"2024-01-15","exit_date":"2025-05-15","exit_type":"voluntary","role_level":"intermediate"}'),
  ('2025-08-20', '{"employee_id":"E-502","join_date":"2023-09-01","exit_date":"2025-08-20","exit_type":"voluntary","role_level":"senior"}'),
  ('2025-09-10', '{"employee_id":"E-503","join_date":"2024-06-10","exit_date":"2025-09-10","exit_type":"involuntary","role_level":"associate"}'),
  ('2025-11-25', '{"employee_id":"E-504","join_date":"2024-03-01","exit_date":"2025-11-25","exit_type":"voluntary","role_level":"intermediate"}'),
  ('2025-12-30', '{"employee_id":"E-505","join_date":"2024-08-15","exit_date":"2025-12-30","exit_type":"transfer","role_level":"senior"}'),
  ('2026-01-18', '{"employee_id":"E-506","join_date":"2024-11-04","exit_date":"2026-01-18","exit_type":"voluntary","role_level":"associate"}'),
  ('2026-02-22', '{"employee_id":"E-507","join_date":"2025-02-10","exit_date":"2026-02-22","exit_type":"involuntary","role_level":"intermediate"}');

/* ---------- 3.5 SECURITY - security incidents with notifications ---------- */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'SECURITY', 'security_incident', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-07-12', '{"incident_id":"SEC-001","identified_at":"2025-07-12 08:00:00","notification_sent_at":"2025-07-12 11:30:00","notified_by":"sec-ops@bot.com","category":"phishing_attempt","confirmed":true}'),
  ('2025-10-18', '{"incident_id":"SEC-002","identified_at":"2025-10-18 14:00:00","notification_sent_at":"2025-10-18 20:15:00","notified_by":"sec-ops@bot.com","category":"failed_brute_force","confirmed":true}'),
  ('2026-01-09', '{"incident_id":"SEC-003","identified_at":"2026-01-09 02:00:00","notification_sent_at":"2026-01-09 14:00:00","notified_by":"ciso@bot.com","category":"suspected_intrusion","confirmed":true}'),
  ('2026-02-14', '{"incident_id":"SEC-004","identified_at":"2026-02-14 11:00:00","notification_sent_at":"2026-02-14 22:00:00","notified_by":"sec-ops@bot.com","category":"data_loss_alert","confirmed":true}');

/* ---------- 3.6 FINANCE - monthly invoice submissions ----------
   SLA: by 5th business day of following month. Feb 2026 LATE on Day 6.
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'FINANCE', 'invoice_submission', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-05-05', '{"invoice_id":"INV-202504","period":"2025-04","submitted_date":"2025-05-05","amount_usd":185000}'),
  ('2025-06-04', '{"invoice_id":"INV-202505","period":"2025-05","submitted_date":"2025-06-04","amount_usd":192000}'),
  ('2025-07-03', '{"invoice_id":"INV-202506","period":"2025-06","submitted_date":"2025-07-03","amount_usd":201000}'),
  ('2025-08-05', '{"invoice_id":"INV-202507","period":"2025-07","submitted_date":"2025-08-05","amount_usd":208000}'),
  ('2025-09-04', '{"invoice_id":"INV-202508","period":"2025-08","submitted_date":"2025-09-04","amount_usd":204000}'),
  ('2025-10-03', '{"invoice_id":"INV-202509","period":"2025-09","submitted_date":"2025-10-03","amount_usd":215000}'),
  ('2025-11-05', '{"invoice_id":"INV-202510","period":"2025-10","submitted_date":"2025-11-05","amount_usd":219000}'),
  ('2025-12-03', '{"invoice_id":"INV-202511","period":"2025-11","submitted_date":"2025-12-03","amount_usd":221000}'),
  ('2026-01-06', '{"invoice_id":"INV-202512","period":"2025-12","submitted_date":"2026-01-06","amount_usd":231000}'),
  ('2026-02-05', '{"invoice_id":"INV-202601","period":"2026-01","submitted_date":"2026-02-05","amount_usd":228000}'),
  ('2026-03-09', '{"invoice_id":"INV-202602","period":"2026-02","submitted_date":"2026-03-09","amount_usd":234000}');  -- Day 6 LATE

/* ---------- 3.7 TIMESHEET - utilisation report submissions ----------
   SLA: 100% submitted by 3rd business day. Mar 2026 = 35/38 on time (92%).
*/
/* On-time submissions (Days 1-3) for March */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'TIMESHEET', 'utilisation_submission',
       DATEADD(day, ((seq4() % 3) + 1), '2026-03-31'::DATE),
       OBJECT_CONSTRUCT(
          'employee_id',    'E-7' || LPAD((seq4() + 100)::STRING, 3, '0'),
          'period',         '2026-03',
          'hours_logged',   160 + (seq4() % 12),
          'submission_date', DATEADD(day, ((seq4() % 3) + 1), '2026-03-31'::DATE)::STRING
       )
FROM TABLE(GENERATOR(ROWCOUNT => 35));

/* 3 LATE submissions (Day 4) for March - matches flagged exception */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'TIMESHEET', 'utilisation_submission',
       '2026-04-06'::DATE,
       OBJECT_CONSTRUCT(
          'employee_id',    'E-LATE-' || (seq4() + 1)::STRING,
          'period',         '2026-03',
          'hours_logged',   160,
          'submission_date', '2026-04-06'
       )
FROM TABLE(GENERATOR(ROWCOUNT => 3));

/* Historical months — all 100% on time */
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'TIMESHEET', 'utilisation_summary', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-11-04', '{"period":"2025-10","total_employees":34,"on_time_count":34,"late_count":0}'),
  ('2025-12-03', '{"period":"2025-11","total_employees":33,"on_time_count":33,"late_count":0}'),
  ('2026-01-05', '{"period":"2025-12","total_employees":37,"on_time_count":36,"late_count":1}'),
  ('2026-02-04', '{"period":"2026-01","total_employees":35,"on_time_count":35,"late_count":0}'),
  ('2026-03-04', '{"period":"2026-02","total_employees":34,"on_time_count":33,"late_count":1}');

/* ---------- 3.8 RECRUITMENT - vacancies / replacement timeline ----------
   Current : 2 OPEN. Closed vacancies avg ~74 days to fill.
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'RECRUITMENT', 'vacancy', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2025-05-15', '{"vacancy_id":"V-001","exit_date":"2025-05-15","role_level":"intermediate","offer_accepted_date":"2025-07-20","start_date":"2025-08-04","status":"closed"}'),    -- 66 days
  ('2025-08-20', '{"vacancy_id":"V-002","exit_date":"2025-08-20","role_level":"senior","offer_accepted_date":"2025-11-05","start_date":"2025-11-20","status":"closed"}'),       -- 77 days
  ('2025-09-10', '{"vacancy_id":"V-003","exit_date":"2025-09-10","role_level":"associate","offer_accepted_date":"2025-11-18","start_date":"2025-12-01","status":"closed"}'),    -- 69 days
  ('2025-11-25', '{"vacancy_id":"V-004","exit_date":"2025-11-25","role_level":"intermediate","offer_accepted_date":"2026-02-10","start_date":"2026-02-23","status":"closed"}'), -- 77 days
  ('2025-12-30', '{"vacancy_id":"V-005","exit_date":"2025-12-30","role_level":"senior","offer_accepted_date":"2026-03-15","start_date":"2026-03-30","status":"closed"}'),       -- 75 days
  ('2026-01-18', '{"vacancy_id":"V-006","exit_date":"2026-01-18","role_level":"associate","offer_accepted_date":null,"start_date":null,"status":"open"}'),
  ('2026-02-22', '{"vacancy_id":"V-007","exit_date":"2026-02-22","role_level":"intermediate","offer_accepted_date":null,"start_date":null,"status":"open"}');

/* ---------- 3.9 REFERENCE - holiday calendar + SLA thresholds ----------
   These dimensional rows also land in bronze so silver can derive dim tables.
*/
INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'REFERENCE', 'public_holiday', column1::DATE, PARSE_JSON(column2)
FROM VALUES
  ('2026-01-01', '{"country":"IN","holiday":"New Year''s Day"}'),
  ('2026-01-26', '{"country":"IN","holiday":"Republic Day"}'),
  ('2026-03-17', '{"country":"IN","holiday":"Holi"}'),
  ('2026-08-15', '{"country":"IN","holiday":"Independence Day"}'),
  ('2026-10-02', '{"country":"IN","holiday":"Gandhi Jayanti"}'),
  ('2026-12-25', '{"country":"IN","holiday":"Christmas Day"}'),
  ('2026-01-01', '{"country":"SG","holiday":"New Year''s Day"}'),
  ('2026-02-17', '{"country":"SG","holiday":"Chinese New Year"}'),
  ('2026-08-09', '{"country":"SG","holiday":"National Day"}'),
  ('2026-12-25', '{"country":"SG","holiday":"Christmas Day"}');

INSERT INTO BRONZE.RAW_EVENTS (source_system, event_type, event_date, payload)
SELECT 'REFERENCE', 'sla_threshold', CURRENT_DATE(), PARSE_JSON(column1)
FROM VALUES
  ('{"metric":"staffing_coverage","unit":"pct","target":90,"amber":80,"red":0,"higher_is_better":true}'),
  ('{"metric":"day1_readiness","unit":"pct","target":95,"amber":90,"red":0,"higher_is_better":true}'),
  ('{"metric":"retention_rate","unit":"pct","target":85,"amber":80,"red":0,"higher_is_better":true}'),
  ('{"metric":"utilisation_report","unit":"pct","target":100,"amber":90,"red":0,"higher_is_better":true}'),
  ('{"metric":"invoice_submission","unit":"biz_day","target":5,"amber":5,"red":99,"higher_is_better":false}'),
  ('{"metric":"security_notification","unit":"hours","target":24,"amber":24,"red":99,"higher_is_better":false}'),
  ('{"metric":"replacement_timeline","unit":"days","target":90,"amber":90,"red":120,"higher_is_better":false}');

/* ---------- 4. Sanity checks ---------- */
SELECT source_system, COUNT(*) AS row_count
FROM BRONZE.RAW_EVENTS
GROUP BY source_system
ORDER BY source_system;
