import {
  LineChart, Line, XAxis, YAxis, CartesianGrid,
  Tooltip, Legend, ResponsiveContainer, ReferenceLine,
} from 'recharts';

const MONTH_NAMES = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

function shortLabel(period) {
  if (!period) return '';
  const [y, m] = String(period).split('-');
  const mo = MONTH_NAMES[(parseInt(m, 10) || 1) - 1];
  return `${mo} '${String(y).slice(-2)}`;
}

function ChartTooltip({ active, payload, label, unit }) {
  if (!active || !payload?.length) return null;
  return (
    <div className="chart-tooltip">
      <div className="chart-tooltip__label">{label}</div>
      {payload.map(p => (
        <div key={p.dataKey} className="chart-tooltip__row">
          <span className="dot" style={{ background: p.color }} />
          <span style={{ color: 'var(--text-2)' }}>{p.name}</span>
          <span className="mono" style={{ color: 'var(--text-1)', fontWeight: 600 }}>
            {p.value}{unit}
          </span>
        </div>
      ))}
    </div>
  );
}

export default function TrendChart({
  data,
  series  = [],
  yDomain = [70, 102],
  yTicks  = [70, 75, 80, 85, 90, 95, 100],
  unit    = '%',
}) {
  const chartData    = (data || []).map(d => ({ ...d, label: shortLabel(d.PERIOD) }));
  const isSinglePoint = chartData.length <= 1;

  return (
    <div className="trend-chart">
      <ResponsiveContainer width="100%" height={300}>
        <LineChart data={chartData} margin={{ top: 8, right: 16, left: -4, bottom: 4 }}>
          <CartesianGrid
            stroke="rgba(255,255,255,0.05)"
            strokeDasharray="0"
            vertical={false}
          />
          <XAxis
            dataKey="label"
            stroke="transparent"
            tickLine={false}
            axisLine={false}
            tick={{ fill: '#4e6278', fontFamily: 'Inter', fontSize: 11.5, fontWeight: 500 }}
            dy={6}
          />
          <YAxis
            stroke="transparent"
            domain={yDomain}
            ticks={yTicks}
            tickLine={false}
            axisLine={false}
            tick={{ fill: '#4e6278', fontFamily: 'JetBrains Mono', fontSize: 10.5 }}
            tickFormatter={v => unit === '%' ? `${v}%` : String(v)}
            width={36}
          />
          <Tooltip
            content={<ChartTooltip unit={unit} />}
            cursor={{ stroke: 'rgba(255,255,255,0.08)', strokeWidth: 1 }}
          />
          <Legend
            verticalAlign="bottom"
            iconType="circle"
            iconSize={8}
            wrapperStyle={{ paddingTop: 16, fontSize: 12, color: '#7a90ab', fontFamily: 'Inter' }}
          />
          {series.map((s, idx) => (
            <Line
              key={s.key}
              type="monotone"
              dataKey={s.key}
              name={s.name}
              stroke={s.color}
              strokeWidth={isSinglePoint ? 0 : 2}
              dot={{
                r: isSinglePoint ? 8 : 3.5,
                fill: s.color,
                stroke: 'var(--bg-1)',
                strokeWidth: 2,
              }}
              activeDot={{ r: 6, strokeWidth: 0, fill: s.color }}
              isAnimationActive
              animationDuration={500}
              animationEasing="ease-out"
              connectNulls
            />
          ))}
        </LineChart>
      </ResponsiveContainer>

      {isSinglePoint && (
        <p className="chart-single-point-hint mono">
          Select Rolling 3-Month or Last 12 Months for trend lines
        </p>
      )}
    </div>
  );
}
