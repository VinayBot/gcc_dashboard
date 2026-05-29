# GCC Operations Dashboard — Odyssey Platform

Real-time SLA & Performance dashboard for BOT Consulting's GCC engagement with AllCloud. Implements the full **Bronze → Silver → Gold** Snowflake architecture from the spec, plus a Node/Express backend and React/Vite frontend that reads live data from the Gold layer views.

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│  SNOWFLAKE  (GCC_ODYSSEY database)                              │
│                                                                 │
│  BRONZE                SILVER                  GOLD             │
│  ─────────             ─────────               ────────         │
│  RAW_EVENTS    →       STG_HEADCOUNT     →     VW_KPI_SUMMARY   │
│  (single table,        STG_ONBOARDING          VW_TREND_12MONTH │
│   VARIANT payload,     STG_INCIDENTS           VW_FLAGGED_EXC.. │
│   9 source systems)    STG_EXITS               + drill-down vws │
│                        STG_SECURITY_INC..      + NETWORKDAYS UDF│
│                        STG_INVOICES                             │
│                        STG_UTILISATION                          │
│                        STG_VACANCIES                            │
│                        DIM_HOLIDAYS                             │
│                        DIM_SLA_THRESHOLDS                       │
└────────────────────────┬────────────────────────────────────────┘
                         │ snowflake-sdk
                ┌────────▼─────────┐
                │  Node/Express    │  ← 30s in-memory cache
                │  backend :4000   │  ← /api/overview, /api/kpi-summary,
                └────────┬─────────┘    /api/trend, /api/exceptions, etc.
                         │ fetch
                ┌────────▼─────────┐
                │  React + Vite    │  ← Auto-refresh every 60s
                │  frontend :5173  │  ← Dark theme, recharts, RAG cards
                └──────────────────┘
```

---

## Project Structure

```
gcc-dashboard/
├── snowflake/
│   ├── 01_bronze_setup.sql      ← DB + BRONZE.RAW_EVENTS + all demo data
│   ├── 02_silver_layer.sql      ← 11 staging tables (flatten VARIANT)
│   └── 03_gold_layer.sql        ← Fact views + KPI summary + trend + exceptions
├── backend/
│   ├── server.js                ← Express app entry
│   ├── snowflake.js             ← SDK connection singleton
│   ├── cache.js                 ← TTL cache
│   ├── demoData.js              ← /api/demo fallback (no Snowflake needed)
│   ├── routes/dashboard.js      ← All /api/* endpoints
│   ├── package.json
│   └── .env.example
├── frontend/
│   ├── src/
│   │   ├── App.jsx              ← Main shell, fetch + state
│   │   ├── components/          ← Header, KpiCard, TrendChart, etc.
│   │   └── styles/              ← Design tokens + dashboard layout
│   ├── index.html
│   ├── vite.config.js           ← Proxies /api → backend
│   └── package.json
└── README.md
```

---

## Setup

### Step 1 — Snowflake

Run the three SQL files **in order** in a Snowflake worksheet (any role with `CREATE DATABASE` privilege, e.g. `SYSADMIN`):

1. `snowflake/01_bronze_setup.sql` — creates `GCC_ODYSSEY` database, three schemas, the single `BRONZE.RAW_EVENTS` table, and inserts demo data for all 9 source systems (12 months of headcount, 47 Mar joiners, 14 incidents with one Jan Sev-1 breach, 7 exits, security log, 11 invoices, timesheets, 7 vacancies, holidays + SLA thresholds).
2. `snowflake/02_silver_layer.sql` — creates 11 staging tables that flatten the VARIANT payloads. No business logic — just casting and renaming.
3. `snowflake/03_gold_layer.sql` — creates the `NETWORKDAYS` UDF, 8 fact views with RAG status, and the three dashboard-ready views (`VW_KPI_SUMMARY`, `VW_TREND_12MONTH`, `VW_FLAGGED_EXCEPTIONS`) plus 5 drill-down views.

After running, sanity-check with:
```sql
SELECT * FROM GCC_ODYSSEY.GOLD.VW_KPI_SUMMARY;
SELECT * FROM GCC_ODYSSEY.GOLD.VW_TREND_12MONTH ORDER BY month_start;
SELECT * FROM GCC_ODYSSEY.GOLD.VW_FLAGGED_EXCEPTIONS;
```

You should see 8 KPI rows, 12 trend rows, and 4 flagged exceptions matching the mockup.

### Step 2 — Backend

```bash
cd backend
npm install
cp .env.example .env
# Edit .env with your Snowflake account, user, password, warehouse, role
npm start
```

Server runs at **http://localhost:4000**. Endpoints:

| Endpoint | Returns |
|---|---|
| `GET /api/overview` | KPI summary + trend + exceptions in one payload (first-paint) |
| `GET /api/kpi-summary` | 8 KPI cards |
| `GET /api/trend` | 12-month trend for chart |
| `GET /api/exceptions` | Flagged exceptions list |
| `GET /api/staffing` | Drill-down: staffing detail |
| `GET /api/onboarding` | Drill-down: joiner list |
| `GET /api/incidents` | Drill-down: incident log |
| `GET /api/attrition` | Drill-down: exits |
| `GET /api/finance` | Drill-down: invoices |
| `POST /api/refresh` | Clear cache, force re-query |
| `GET /api/demo` | Static fallback (works without Snowflake) |
| `GET /api/health` | Health check + config status |

Cache TTL is 30 seconds (configurable via `CACHE_TTL` env var).

### Step 3 — Frontend

```bash
cd frontend
npm install
npm run dev
```

Dashboard opens at **http://localhost:5173**. Vite proxies `/api/*` to `localhost:4000`, so the backend must be running.

The frontend auto-refreshes every 60 seconds and falls back to `/api/demo` if `/api/overview` fails — meaning **you can run the frontend without Snowflake credentials** for design/dev work.

---

## Demo Data Calibration

The bronze data is calibrated to produce these exact KPI values for Mar 2026 (matching the mockup):

| Metric | Value | Status | Detail |
|---|---|---|---|
| Staffing Coverage | 95% | GREEN | 38/40 HC filled |
| Day-1 Readiness | 89% | AMBER | 5 of 47 joiners late |
| Incident Response | 0 breaches | GREEN | Sev1/2/3 all clear (current month) |
| Retention Rate | 88% | GREEN | 12-month rolling |
| Security Notification | 100% | GREEN | All on time |
| Invoice Submission | 6th Day | RED | Feb invoice on Day 6 (SLA: Day 5) |
| Utilisation Report | 92% | AMBER | 3 late submissions |
| Replacement Timeline | 74 days | GREEN | 2 open vacancies |

The 4 flagged exceptions panel pulls live from `VW_FLAGGED_EXCEPTIONS` — invoice breach, January Sev-1 response breach (2.1hr vs 1hr SLA), Day-1 readiness, and utilisation report.

---

## Customisation Notes

- **SLA thresholds** are in `BRONZE.RAW_EVENTS` as `source_system='REFERENCE'`, surfaced via `SILVER.DIM_SLA_THRESHOLDS`. Update in-place — no code change needed.
- **Holidays** for India + Singapore are in `DIM_HOLIDAYS` and used by the `NETWORKDAYS` UDF for business-day calculations (invoice & utilisation timing).
- **RAG colors / branding** are CSS variables in `frontend/src/styles/global.css` (`--green`, `--amber`, `--red`, `--accent-blue`).

---

## Production Considerations

- Replace the in-memory cache with Redis if running multi-instance.
- Use a Snowflake key-pair auth instead of password for production (`snowflake-sdk` supports it).
- Add auth (e.g. JWT, OIDC) to the backend before exposing publicly.
- Move drill-down views to materialised tables if dashboard load grows.
- Wire SLA breach alerts in `VW_FLAGGED_EXCEPTIONS` to a notification channel (Slack, email) via Snowflake Tasks or an external scheduler.
