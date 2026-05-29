export default function Header({ refreshLabel, live, reportPeriod }) {
  return (
    <header className="dash-header">
      <div className="brand">
        <div className="brand-logo">G</div>
        <div className="brand-text">
          <div className="brand-name">GCC Operations</div>
          <div className="brand-platform">Odyssey · Performance Intelligence</div>
        </div>
        <div className="brand-divider" />
        <div className="brand-report">
          <div className="brand-report-label">Reporting Period</div>
          <div className="brand-report-period">{reportPeriod}</div>
        </div>
      </div>

      <h1 className="dash-title">SLA &amp; Performance Overview</h1>

      <div className="header-right">
        <div className={`live-badge ${live ? 'is-live' : 'is-stale'}`}>
          <span className="live-dot" />
          <span className="live-text">{live ? 'LIVE' : 'STALE'}</span>
        </div>
        <div className="last-refresh mono">Updated {refreshLabel}</div>
      </div>
    </header>
  );
}
