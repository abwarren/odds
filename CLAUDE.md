# CLAUDE.md — Sports Odds Analytics

This project is a **sports odds analytics stack** backed by PostgreSQL and visualised with Grafana.
It tracks moneyline, spread, and over/under odds across multiple bookmakers in real time.

---

## Project Structure

```
odds/
├── docker-compose.yml              # Runs PostgreSQL + Grafana
├── db/
│   ├── schema.sql                  # Table definitions, indexes, views
│   └── seed.sql                    # Reference data + generated sample odds
└── grafana/
    ├── provisioning/
    │   ├── datasources/
    │   │   └── postgres.yml        # Auto-wires OddsDB datasource
    │   └── dashboards/
    │       └── dashboards.yml      # Points Grafana at /var/lib/grafana/dashboards
    └── dashboards/
        ├── odds_overview.json      # High-level stats: counts, best odds, pie charts
        └── odds_line_movement.json # Drill-down: line movement per event/market
```

---

## Stack

| Component  | Version     | Purpose                        |
|------------|-------------|--------------------------------|
| PostgreSQL | 16-alpine   | Primary data store             |
| Grafana    | 10.4.0      | Dashboards & visualisation     |

---

## Quick Start

```bash
docker compose up -d
```

- Grafana: http://localhost:3000  (admin / admin)
- PostgreSQL: localhost:5432 (odds_user / odds_pass / db: odds)

The database is initialised automatically on first run via the scripts in `db/`.

---

## Database Schema

### Core tables

| Table        | Purpose                                              |
|--------------|------------------------------------------------------|
| `sports`     | Sport reference data (NFL, NBA, MLB, NHL)            |
| `events`     | Games/matches with teams, start time, status         |
| `bookmakers` | Sportsbook reference data                            |
| `markets`    | Market types: Moneyline (`h2h`), Spread, Over/Under  |
| `odds`       | Time-series price snapshots (one row per tick)       |

### Convenience views

| View          | Purpose                                              |
|---------------|------------------------------------------------------|
| `latest_odds` | Most recent price per event/book/market/outcome      |
| `best_odds`   | Best price across all books per event/market/outcome |

### Key conventions

- **American odds** are stored in the `price` column as a `NUMERIC(8,2)`.
  Negative = favourite, positive = underdog (e.g. `-110`, `+250`).
- `outcome_label` values: `'home'` | `'away'` | `'over'` | `'under'` | `'draw'`.
- `point` is only populated for spread and totals markets (e.g. `-3.5`, `47.0`).
- All timestamps use `TIMESTAMPTZ` (UTC).

---

## Adding Real Odds Data

Replace or extend `db/seed.sql`, or insert directly:

```sql
-- Insert a new odds snapshot
INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, recorded_at)
VALUES (
    (SELECT id FROM events WHERE home_team = 'Kansas City Chiefs' LIMIT 1),
    (SELECT id FROM bookmakers WHERE name = 'DraftKings'),
    (SELECT id FROM markets WHERE key = 'h2h'),
    'home',
    -165,
    NOW()
);
```

For ingesting from an external odds API (e.g. The Odds API), write a script that:
1. Fetches `/v4/sports/{sport}/odds` with your API key.
2. Upserts into `events` and `bookmakers`.
3. Inserts a new row into `odds` for each price snapshot — **do not update existing rows**,
   always insert to preserve the time series.

---

## Grafana Dashboards

### Sports Odds Overview (`odds_overview.json`)
- Stat panels: total snapshots, active events, bookmakers tracked
- Time series: moneyline home price over time (first event)
- Table: best available moneyline across all events
- Pie charts: volume by bookmaker, events by sport
- Histogram: spread point distribution

### Line Movement (`odds_line_movement.json`)
- Template variables: **Sport → Event → Market** (cascading dropdowns)
- Time series: all bookmakers + sides on one chart, with legend showing open/mean/last
- Table: opening vs current price and movement per bookmaker/side

---

## Development Workflows

### Resetting the database

```bash
docker compose down -v        # removes postgres_data volume
docker compose up -d          # re-initialises from schema.sql + seed.sql
```

### Modifying the schema

Edit `db/schema.sql`. For migrations in a live environment, apply changes manually
then document them in a `db/migrations/` directory using sequential numbered files
(e.g. `001_add_vig_column.sql`).

### Adding a new dashboard

1. Create or edit a dashboard in the Grafana UI.
2. Export it: Dashboard settings → JSON Model → Copy to clipboard.
3. Save as `grafana/dashboards/<name>.json`.
4. Grafana reloads dashboards from disk every 30 seconds (no restart needed).

### Grafana datasource

The datasource UID is `odds_postgres`. All dashboard queries must reference this UID.
Do not rename it without updating every dashboard JSON file.

---

## Environment Variables

Credentials are embedded in `docker-compose.yml` for local development only.
For production, use Docker secrets or a `.env` file:

```env
POSTGRES_USER=odds_user
POSTGRES_PASSWORD=<secret>
POSTGRES_DB=odds
GF_SECURITY_ADMIN_PASSWORD=<secret>
```

---

## Common Grafana SQL Patterns

### Time-filtered query
```sql
WHERE recorded_at BETWEEN $__timeFrom() AND $__timeTo()
```

### Time-series format (requires `time` and `metric` columns)
```sql
SELECT recorded_at AS time, bookmaker_name AS metric, price AS value
FROM ...
ORDER BY time, metric
```

### Using template variables
```sql
WHERE s.name = '$sport'
  AND m.label = '$market'
```
