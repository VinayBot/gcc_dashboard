const INFRA_ITEMS = [
  'Holiday Calendar Reference Table',
  'NETWORKDAYS Business Logic',
  'dim_sla_thresholds (RAG config)',
  'Automated SLA breach alerts',
  'Snowpipe → dbt → Snowflake',
];

export default function InfrastructurePanel() {
  return (
    <div className="card infra-panel">
      <div className="infra-header">
        <span style={{ fontSize: 14, color: 'var(--accent-2)' }}>❄</span>
        <div className="infra-title">Data Infrastructure</div>
      </div>
      <ul className="infra-list">
        {INFRA_ITEMS.map(label => (
          <li key={label} className="infra-item">
            <span className="infra-dot" />
            <span className="infra-label">{label}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}
