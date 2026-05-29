/**
 * Dashboard API routes
 */

const express = require('express');
const router = express.Router();

const sf = require('../snowflake');
const cache = require('../cache');

/* ---------- Helper ---------- */

async function cachedQuery(cacheKey, sql, res) {
  try {
    const hit = cache.get(cacheKey);

    if (hit) {
      res.set('X-Cache', 'HIT');
      return res.json(hit);
    }

    const rows = await sf.query(sql);

    cache.set(cacheKey, rows);

    res.set('X-Cache', 'MISS');

    res.json(rows);

  } catch (err) {
    console.error(`[API] ${cacheKey} error:`, err.message);

    res.status(500).json({
      error: 'Query failed',
      detail: err.message,
    });
  }
}

/* ---------- KPI Summary ---------- */

router.get('/kpi-summary', (req, res) =>
  cachedQuery(
    'kpi-summary',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_KPI_SUMMARY',
    res
  )
);

/* ---------- Trend ---------- */

router.get('/trend', (req, res) =>
  cachedQuery(
    'trend',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_TREND_12MONTH ORDER BY PERIOD_MONTH',
    res
  )
);

/* ---------- Exceptions ---------- */

router.get('/exceptions', (req, res) =>
  cachedQuery(
    'exceptions',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_FLAGGED_EXCEPTIONS',
    res
  )
);

/* ---------- Staffing ---------- */

router.get('/staffing', (req, res) =>
  cachedQuery(
    'staffing',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_STAFFING_DETAIL',
    res
  )
);

/* ---------- Onboarding ---------- */

router.get('/onboarding', (req, res) =>
  cachedQuery(
    'onboarding',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_ONBOARDING_DETAIL LIMIT 200',
    res
  )
);

/* ---------- Incidents ---------- */

router.get('/incidents', (req, res) =>
  cachedQuery(
    'incidents',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_INCIDENTS_DETAIL',
    res
  )
);

/* ---------- Attrition ---------- */

router.get('/attrition', (req, res) =>
  cachedQuery(
    'attrition',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_ATTRITION_DETAIL',
    res
  )
);

/* ---------- Finance ---------- */

router.get('/finance', (req, res) =>
  cachedQuery(
    'finance',
    'SELECT * FROM GCC_ODYSSEY.GOLD.VW_FINANCE_DETAIL',
    res
  )
);

/* ---------- Overview ---------- */

router.get('/overview', async (req, res) => {
  try {
    const cacheKey = 'overview';

    const hit = cache.get(cacheKey);

    if (hit) {
      res.set('X-Cache', 'HIT');
      return res.json(hit);
    }

    const [kpis, trend, exceptions] = await Promise.all([
      sf.query('SELECT * FROM GCC_ODYSSEY.GOLD.VW_KPI_SUMMARY'),

      sf.query(
        'SELECT * FROM GCC_ODYSSEY.GOLD.VW_TREND_12MONTH ORDER BY PERIOD_MONTH'
      ),

      sf.query(
        'SELECT * FROM GCC_ODYSSEY.GOLD.VW_FLAGGED_EXCEPTIONS'
      ),
    ]);

    const payload = {
      kpis,
      trend,
      exceptions,
      refreshedAt: new Date().toISOString(),
    };

    cache.set(cacheKey, payload);

    res.set('X-Cache', 'MISS');

    res.json(payload);

  } catch (err) {
    console.error('[API] overview error:', err.message);

    res.status(500).json({
      error: 'Query failed',
      detail: err.message,
    });
  }
});

/* ---------- Refresh ---------- */

router.post('/refresh', (req, res) => {
  cache.invalidate('');

  res.json({
    ok: true,
    message: 'Cache cleared',
  });
});

module.exports = router;