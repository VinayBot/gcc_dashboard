require('dotenv').config();

const express = require('express');
const cors    = require('cors');
const helmet  = require('helmet');
const rateLimit = require('express-rate-limit');
const path    = require('path');

const dashboardRoutes = require('./routes/dashboard');
const demoData        = require('./demoData');

const app  = express();
const PORT = process.env.PORT || 4000;

/* -------- security headers -------- */

const behindHttps = process.env.USE_HTTPS === 'true';
app.use(helmet({
  strictTransportSecurity: behindHttps,
  crossOriginOpenerPolicy: behindHttps,
  crossOriginResourcePolicy: behindHttps ? { policy: 'same-origin' } : false,
}));

/* -------- CORS -------- */
const allowedOrigins = process.env.ALLOWED_ORIGINS
  ? process.env.ALLOWED_ORIGINS.split(',').map(o => o.trim())
  : ['http://localhost:5173', 'http://localhost:4000'];

app.use(cors({
  origin: (origin, cb) => {
    if (!origin || allowedOrigins.includes(origin)) return cb(null, true);
    cb(new Error('CORS not allowed'));
  },
}));

app.use(express.json());

/* -------- rate limiting -------- */
app.use('/api', rateLimit({
  windowMs: 60 * 1000,
  max: 120,
  standardHeaders: true,
  legacyHeaders: false,
}));

/* -------- routes -------- */
app.get('/api/health', (req, res) =>
  res.json({ status: 'ok', service: 'gcc-dashboard-backend', time: new Date().toISOString() })
);

app.get('/api/demo', (req, res) =>
  res.json({ ...demoData, refreshedAt: new Date().toISOString() })
);

app.use('/api', dashboardRoutes);

/* -------- serve built frontend -------- */
const frontendDist = path.resolve(__dirname, '../frontend/dist');
app.use(express.static(frontendDist));
app.get(/^\/(?!api).*/, (req, res, next) => {
  res.sendFile(path.join(frontendDist, 'index.html'), (err) => {
    if (err) next();
  });
});

app.listen(PORT, () => {
  const hasSnowflake = !!(process.env.SNOWFLAKE_ACCOUNT && process.env.SNOWFLAKE_USER);
  console.log(`\n  GCC Dashboard backend listening on http://localhost:${PORT}`);
  console.log(`  Snowflake configured: ${hasSnowflake ? 'YES' : 'NO  (use /api/demo for sample data)'}`);
  console.log(`  Endpoints:`);
  console.log(`    GET /api/overview`);
  console.log(`    GET /api/kpi-summary`);
  console.log(`    GET /api/trend`);
  console.log(`    GET /api/exceptions`);
  console.log(`    GET /api/demo\n`);
});
