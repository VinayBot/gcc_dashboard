const demoData = {
  kpis: [
    {
      METRIC_KEY: 'staffing_coverage',
      METRIC_NAME: 'Staffing Coverage',
      VALUE: '95',
      UNIT: '%',
      TARGET: '≥90%',
      RAG_STATUS: 'GREEN',
      DETAIL: 'Filled: 38/40 HC'
    },
    {
      METRIC_KEY: 'day1_readiness',
      METRIC_NAME: 'Day-1 Readiness',
      VALUE: '89',
      UNIT: '%',
      TARGET: '≥95%',
      RAG_STATUS: 'AMBER',
      DETAIL: '5 of 47 joiners late'
    },
    {
      METRIC_KEY: 'retention_rate',
      METRIC_NAME: 'Retention Rate',
      VALUE: '91',
      UNIT: '%',
      TARGET: '≥90%',
      RAG_STATUS: 'GREEN',
      DETAIL: '4 exits in rolling 90 days'
    },
    {
      METRIC_KEY: 'security_notification',
      METRIC_NAME: 'Security Notif. SLA',
      VALUE: '2',
      UNIT: 'breaches',
      TARGET: '0 breaches',
      RAG_STATUS: 'RED',
      DETAIL: '2 alerts exceeded 4-hr SLA'
    },
    {
      METRIC_KEY: 'invoice_submission',
      METRIC_NAME: 'Invoice Submission',
      VALUE: '6th Day',
      UNIT: '',
      TARGET: '≤5th Day',
      RAG_STATUS: 'AMBER',
      DETAIL: 'Feb invoice submitted late'
    },
    {
      METRIC_KEY: 'replacement_timeline',
      METRIC_NAME: 'Replacement Timeline',
      VALUE: '28',
      UNIT: 'days',
      TARGET: '≤30 days',
      RAG_STATUS: 'GREEN',
      DETAIL: 'Avg across 3 replacements'
    }
  ],

  trend: [
    {
      PERIOD: '2025-10',
      STAFFING_COVERAGE: 91,
      DAY1_READINESS: 86,
      RETENTION_RATE: 88,
      SECURITY_BREACHES: 4,
      INVOICE_COMPLIANCE: 82,
      REPLACEMENT_COMPLIANCE: 87
    },
    {
      PERIOD: '2025-11',
      STAFFING_COVERAGE: 92,
      DAY1_READINESS: 87,
      RETENTION_RATE: 89,
      SECURITY_BREACHES: 3,
      INVOICE_COMPLIANCE: 88,
      REPLACEMENT_COMPLIANCE: 90
    },
    {
      PERIOD: '2025-12',
      STAFFING_COVERAGE: 93,
      DAY1_READINESS: 88,
      RETENTION_RATE: 90,
      SECURITY_BREACHES: 1,
      INVOICE_COMPLIANCE: 95,
      REPLACEMENT_COMPLIANCE: 93
    },
    {
      PERIOD: '2026-01',
      STAFFING_COVERAGE: 92,
      DAY1_READINESS: 91,
      RETENTION_RATE: 90,
      SECURITY_BREACHES: 2,
      INVOICE_COMPLIANCE: 93,
      REPLACEMENT_COMPLIANCE: 93
    },
    {
      PERIOD: '2026-02',
      STAFFING_COVERAGE: 94,
      DAY1_READINESS: 88,
      RETENTION_RATE: 91,
      SECURITY_BREACHES: 3,
      INVOICE_COMPLIANCE: 82,
      REPLACEMENT_COMPLIANCE: 90
    },
    {
      PERIOD: '2026-03',
      STAFFING_COVERAGE: 95,
      DAY1_READINESS: 89,
      RETENTION_RATE: 91,
      SECURITY_BREACHES: 2,
      INVOICE_COMPLIANCE: 88,
      REPLACEMENT_COMPLIANCE: 93
    }
  ],

  exceptions: [
    {
      SORT_ORDER: 1,
      TITLE: 'Security Notif. SLA',
      STATUS: 'OFF TRACK',
      SEVERITY: 'RED',
      DETAIL: '2 alerts exceeded the 4-hour SLA',
      OWNER: 'Security'
    },
    {
      SORT_ORDER: 2,
      TITLE: 'Invoice Submission',
      STATUS: 'OFF TRACK',
      SEVERITY: 'AMBER',
      DETAIL: 'Feb invoice submitted on 6th — target ≤5th',
      OWNER: 'Finance'
    },
    {
      SORT_ORDER: 3,
      TITLE: 'Day-1 Readiness',
      STATUS: 'AT RISK',
      SEVERITY: 'AMBER',
      DETAIL: '5 of 47 joiners completed late',
      OWNER: 'HR Ops'
    }
  ]
};

export default demoData;
