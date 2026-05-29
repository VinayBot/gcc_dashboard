import { useCallback, useEffect, useMemo, useState } from 'react';

import Header from './components/Header.jsx';
import KpiCard from './components/KpiCard.jsx';
import TrendChart from './components/TrendChart.jsx';
import MetricsTable from './components/MetricsTable.jsx';
import ExceptionsPanel from './components/ExceptionsPanel.jsx';
import InfrastructurePanel from './components/InfrastructurePanel.jsx';
import demoData from './data/demoData.js';

import './styles/dashboard.css';

/* =========================================
   TABS
========================================= */

const PERIOD_TABS = ['Current Month', 'Rolling 3-Month', 'Last 12 Months'];
const DRILL_TABS  = ['Staffing', 'Onboarding', 'Incidents', 'Attrition', 'Finance'];

/* =========================================
   TREND KEY MAP (KPI → trend column)
========================================= */

const TREND_KEY_MAP = {
  staffing_coverage:    'STAFFING_COVERAGE',
  day1_readiness:       'DAY1_READINESS',
  retention_rate:       'RETENTION_RATE',
  security_notification:'SECURITY_BREACHES',
  invoice_submission:   'INVOICE_COMPLIANCE',
  replacement_timeline: 'REPLACEMENT_COMPLIANCE',
};

/* =========================================
   SERIES CONFIG PER DRILL TAB
========================================= */

const DRILL_CONFIG = {
  Staffing: {
    series: [
      { key: 'STAFFING_COVERAGE', name: 'Staffing Coverage', color: '#3b82f6' },
      { key: 'DAY1_READINESS',    name: 'Day-1 Readiness',   color: '#10b981' },
      { key: 'RETENTION_RATE',    name: 'Retention Rate',    color: '#f59e0b' },
    ],
    yDomain: [70, 102],
    yTicks:  [70, 75, 80, 85, 90, 95, 100],
    unit: '%',
  },
  Onboarding: {
    series: [
      { key: 'DAY1_READINESS', name: 'Day-1 Readiness', color: '#10b981' },
      { key: 'RETENTION_RATE', name: 'Retention Rate',  color: '#f59e0b' },
    ],
    yDomain: [70, 102],
    yTicks:  [70, 75, 80, 85, 90, 95, 100],
    unit: '%',
  },
  Incidents: {
    series: [
      { key: 'SECURITY_BREACHES', name: 'Security SLA Breaches', color: '#f43f5e' },
    ],
    yDomain: [0, 8],
    yTicks:  [0, 2, 4, 6, 8],
    unit: '',
  },
  Attrition: {
    series: [
      { key: 'RETENTION_RATE', name: 'Retention Rate', color: '#f59e0b' },
    ],
    yDomain: [70, 102],
    yTicks:  [70, 75, 80, 85, 90, 95, 100],
    unit: '%',
  },
  Finance: {
    series: [
      { key: 'INVOICE_COMPLIANCE',     name: 'Invoice Compliance',    color: '#a78bfa' },
      { key: 'REPLACEMENT_COMPLIANCE', name: 'Replacement Timeliness', color: '#fb923c' },
    ],
    yDomain: [70, 102],
    yTicks:  [70, 75, 80, 85, 90, 95, 100],
    unit: '%',
  },
};

/* =========================================
   API
========================================= */

async function fetchOverview() {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 15000);
  try {
    const response = await fetch('/api/overview', { signal: controller.signal });
    clearTimeout(timeout);
    if (!response.ok) throw new Error('Overview API failed');
    return await response.json();
  } catch {
    clearTimeout(timeout);
    console.info('API unavailable — using demo data');
    return demoData;
  }
}

/* =========================================
   HELPERS
========================================= */

function formatReportPeriod(trend) {
  if (!trend?.length) return '—';
  const last = trend[trend.length - 1]?.PERIOD;
  if (!last) return '—';
  const [y, m] = last.split('-');
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return `${months[(parseInt(m, 10) || 1) - 1]} ${y}`;
}

function computeTrend(trend, metricKey) {
  const col = TREND_KEY_MAP[metricKey];
  if (!col || trend.length < 2) return null;
  const prev = trend[trend.length - 2][col];
  const curr = trend[trend.length - 1][col];
  if (prev == null || curr == null) return null;
  const diff = parseFloat((curr - prev).toFixed(1));
  return {
    direction: diff > 0 ? 'up' : diff < 0 ? 'down' : 'flat',
    delta:     diff !== 0 ? (diff > 0 ? `+${diff}` : `${diff}`) : null,
  };
}

/* =========================================
   APP
========================================= */

export default function App() {
  const [data, setData]               = useState(null);
  const [periodTab, setPeriodTab]     = useState(PERIOD_TABS[0]);
  const [drillTab, setDrillTab]       = useState(DRILL_TABS[0]);
  const [lastRefresh, setLastRefresh] = useState(null);

  const load = useCallback(async () => {
    const payload = await fetchOverview();
    setData(payload);
    setLastRefresh(new Date());
  }, []);

  useEffect(() => {
    load();
    const id = setInterval(load, 300000);
    return () => clearInterval(id);
  }, [load]);

  const kpis       = data?.kpis       || [];
  const allTrend   = data?.trend      || [];
  const exceptions = data?.exceptions || [];

  /* Filter trend by selected period */
  const filteredTrend = useMemo(() => {
    if (!allTrend.length) return [];
    if (periodTab === 'Current Month')    return allTrend.slice(-1);
    if (periodTab === 'Rolling 3-Month') return allTrend.slice(-3);
    return allTrend;
  }, [allTrend, periodTab]);

  /* Trend direction per KPI (always from full dataset) */
  const kpiTrends = useMemo(() => {
    const map = {};
    kpis.forEach(k => { map[k.METRIC_KEY] = computeTrend(allTrend, k.METRIC_KEY); });
    return map;
  }, [kpis, allTrend]);

  const drillCfg = DRILL_CONFIG[drillTab] || DRILL_CONFIG.Staffing;

  const chartTitle = useMemo(() => {
    const p =
      periodTab === 'Current Month'   ? 'Current Month'   :
      periodTab === 'Rolling 3-Month' ? 'Rolling 3-Month' :
      'Last 12 Months';
    return `${drillTab} Performance`;
  }, [drillTab]);

  const chartSubtitle = useMemo(() => {
    if (periodTab === 'Current Month')    return 'Current month snapshot';
    if (periodTab === 'Rolling 3-Month') return 'Rolling 3-month view';
    return 'Full 12-month trend';
  }, [periodTab]);

  const refreshLabel = useMemo(() => {
    if (!lastRefresh) return '—';
    return lastRefresh.toLocaleTimeString('en-US', {
      hour: '2-digit', minute: '2-digit', hour12: false,
    }) + ' IST';
  }, [lastRefresh]);

  const reportPeriod = useMemo(() => formatReportPeriod(allTrend), [allTrend]);

  return (
    <div className="dashboard-shell">
      <Header refreshLabel={refreshLabel} live={!!data} reportPeriod={reportPeriod} />

      <main className="dashboard-main">

        {/* Period selector */}
        <div className="period-tabs">
          {PERIOD_TABS.map(t => (
            <button
              key={t}
              className={`period-tab ${periodTab === t ? 'is-active' : ''}`}
              onClick={() => setPeriodTab(t)}
            >
              {t}
            </button>
          ))}
        </div>

        {/* KPI Cards */}
        <section className="kpi-row">
          {kpis.length === 0
            ? Array.from({ length: 6 }).map((_, i) => <KpiCard key={i} loading />)
            : kpis.map(kpi => (
                <KpiCard
                  key={kpi.METRIC_KEY}
                  kpi={kpi}
                  trend={kpiTrends[kpi.METRIC_KEY] || null}
                />
              ))
          }
        </section>

        {/* Body */}
        <section className="body-grid">
          <div className="card body-card">

            {/* Drill tabs */}
            <div className="tab-bar--drill">
              {DRILL_TABS.map(t => (
                <button
                  key={t}
                  className={`tab ${drillTab === t ? 'is-active' : ''}`}
                  onClick={() => setDrillTab(t)}
                >
                  {t}
                </button>
              ))}
            </div>

            {/* Chart */}
            <div className="chart-wrap">
              <div className="chart-header">
                <div className="chart-title-group">
                  <div className="chart-title">{chartTitle}</div>
                  <div className="chart-subtitle">{chartSubtitle}</div>
                </div>
              </div>
              <TrendChart
                data={filteredTrend}
                series={drillCfg.series}
                yDomain={drillCfg.yDomain}
                yTicks={drillCfg.yTicks}
                unit={drillCfg.unit}
              />
            </div>

            {/* Summary table */}
            <MetricsTable kpis={kpis} trends={kpiTrends} />
          </div>

          <aside className="right-rail">
            <ExceptionsPanel items={exceptions} />
            <InfrastructurePanel />
          </aside>
        </section>

      </main>
    </div>
  );
}
