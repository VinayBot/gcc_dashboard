const RAG_LABEL = {
  GREEN: 'On Track',
  AMBER: 'At Risk',
  RED:   'Off Track',
};

function TrendBadge({ trend }) {
  if (!trend || trend.direction === 'flat') {
    return <span className="kpi-trend flat">— —</span>;
  }
  const isUp   = trend.direction === 'up';
  const arrow  = isUp ? '▲' : '▼';
  const label  = trend.delta !== null ? `${isUp ? '+' : ''}${trend.delta}` : (isUp ? '▲' : '▼');
  return (
    <span className={`kpi-trend ${isUp ? 'up' : 'down'}`}>
      <span className="kpi-trend-arrow">{arrow}</span>
      {label}
    </span>
  );
}

export default function KpiCard({ kpi, loading = false, trend = null }) {
  if (loading) {
    return (
      <div className="kpi-card kpi-card--loading">
        <div className="kpi-bar" />
        <div className="kpi-skeleton" />
      </div>
    );
  }

  const rag      = (kpi.RAG_STATUS || 'GREEN').toUpperCase();
  const ragClass = `is-${rag.toLowerCase()}`;
  const value    = String(kpi.VALUE ?? '');
  const unit     = String(kpi.UNIT  ?? '');

  const isPureNumber = /^\d+(\.\d+)?$/.test(value);
  const isBreaches   = unit === 'breaches';

  return (
    <div className={`kpi-card ${ragClass}`}>
      <div className="kpi-bar" />

      <div className="kpi-header">
        <div className="kpi-title">{kpi.METRIC_NAME}</div>
        {trend && <TrendBadge trend={trend} />}
      </div>

      <div className="kpi-value-wrap">
        {isBreaches ? (
          <>
            <div className="kpi-value">{value}</div>
            <div className="kpi-value-sub">SLA breaches</div>
          </>
        ) : isPureNumber && (unit === '%' || unit === 'days') ? (
          <div className="kpi-value">
            {value}<span className="kpi-unit">{unit === '%' ? '%' : ' d'}</span>
          </div>
        ) : (
          <div className="kpi-value kpi-value--text">{value}</div>
        )}
      </div>

      <div className="kpi-target">Target <span>{kpi.TARGET}</span></div>

      <div className={`rag-pill ${ragClass}`}>
        {RAG_LABEL[rag] || rag}
      </div>

      <div className="kpi-detail">{kpi.DETAIL}</div>
    </div>
  );
}
