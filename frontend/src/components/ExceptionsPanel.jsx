const STATUS_LABEL = { GREEN: 'On Track', AMBER: 'At Risk', RED: 'Off Track' };

export default function ExceptionsPanel({ items }) {
  const criticalCount = items.filter(i => i.SEVERITY === 'RED').length;

  return (
    <div className="card exceptions-panel">
      <div className="ex-header">
        <div className="ex-title">
          <span className="ex-icon">⚑</span>
          Action Items
        </div>
        {items.length > 0 && (
          <span className="ex-badge">{items.length} flagged</span>
        )}
      </div>

      <div className="ex-list">
        {items.length === 0 && (
          <div className="ex-empty">No exceptions — all metrics on track</div>
        )}
        {items.map((ex, i) => {
          const sev = (ex.SEVERITY || 'AMBER').toUpperCase();
          const cls = sev.toLowerCase();
          return (
            <div key={`${ex.TITLE}-${i}`} className="ex-item">
              <div className="ex-row1">
                <span className={`ex-priority is-${cls}`}>{ex.SORT_ORDER ?? i + 1}</span>
                <span className="ex-name">{ex.TITLE}</span>
                <span className={`rag-pill is-${cls}`}>
                  {STATUS_LABEL[sev] || ex.STATUS}
                </span>
              </div>
              <div className="ex-detail">{ex.DETAIL}</div>
              <div className="ex-meta">
                <div className="ex-owner">Owner: <strong>{ex.OWNER}</strong></div>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
