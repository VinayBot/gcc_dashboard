export default function TabBar({ tabs, active, onChange, variant = 'period' }) {
  return (
    <div className={`tab-bar tab-bar--${variant}`}>
      {tabs.map(t => (
        <button
          key={t}
          className={`tab ${active === t ? 'is-active' : ''}`}
          onClick={() => onChange(t)}
        >
          {t}
        </button>
      ))}
    </div>
  );
}
