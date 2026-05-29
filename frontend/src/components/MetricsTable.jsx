const RAG_LABEL = { GREEN: 'On Track', AMBER: 'At Risk', RED: 'Off Track' };

function formatValue(k) {
  if (!k) return '—';
  const v = String(k.VALUE ?? '');
  if (k.UNIT === '%')       return `${v}%`;
  if (k.UNIT === 'days')    return `${v} days`;
  if (k.UNIT === 'breaches') return `${v} breaches`;
  return v || '—';
}

function TrendCell({ trend }) {
  if (!trend || trend.direction === 'flat') return <span className="mt-cell-trend flat">—</span>;
  const isUp = trend.direction === 'up';
  return (
    <span className={`mt-cell-trend ${isUp ? 'up' : 'down'}`}>
      {isUp ? '▲' : '▼'} {trend.delta ?? ''}
    </span>
  );
}

const ROWS = [
  { key: 'staffing_coverage',     name: 'Staffing Coverage'   },
  { key: 'day1_readiness',        name: 'Day-1 Readiness'     },
  { key: 'retention_rate',        name: 'Retention Rate'      },
  { key: 'security_notification', name: 'Security Notif. SLA' },
  { key: 'invoice_submission',    name: 'Invoice Submission'  },
  { key: 'replacement_timeline',  name: 'Replacement Timeline'},
];

export default function MetricsTable({ kpis, trends = {} }) {
  const rows = ROWS.map(r => ({ ...r, kpi: kpis.find(k => k.METRIC_KEY === r.key) }));

  return (
    <div className="metrics-table">
      <div className="mt-head">
        <div>Metric</div>
        <div>Current</div>
        <div>Target</div>
        <div>MoM</div>
        <div>Status</div>
      </div>
      {rows.map(r => {
        const rag = (r.kpi?.RAG_STATUS || 'GREEN').toUpperCase();
        return (
          <div key={r.key} className="mt-row">
            <div className="mt-cell-name">{r.name}</div>
            <div className="mt-cell-current">{formatValue(r.kpi)}</div>
            <div className="mt-cell-target">{r.kpi?.TARGET || '—'}</div>
            <div><TrendCell trend={trends[r.key]} /></div>
            <div>
              <span className={`rag-pill is-${rag.toLowerCase()}`}>
                {RAG_LABEL[rag] || rag}
              </span>
            </div>
          </div>
        );
      })}
    </div>
  );
}
