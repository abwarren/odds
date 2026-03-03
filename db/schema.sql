-- Sports Odds Database Schema

CREATE TABLE sports (
    id          SERIAL PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE,  -- e.g. 'NFL', 'NBA', 'MLB'
    created_at  TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE events (
    id           SERIAL PRIMARY KEY,
    sport_id     INT NOT NULL REFERENCES sports(id),
    home_team    TEXT NOT NULL,
    away_team    TEXT NOT NULL,
    starts_at    TIMESTAMPTZ NOT NULL,
    status       TEXT NOT NULL DEFAULT 'scheduled',  -- scheduled | live | completed
    home_score   INT,
    away_score   INT,
    created_at   TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_events_starts_at ON events(starts_at);
CREATE INDEX idx_events_sport_id  ON events(sport_id);
CREATE INDEX idx_events_status    ON events(status);

CREATE TABLE bookmakers (
    id         SERIAL PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE,  -- e.g. 'DraftKings', 'FanDuel', 'BetMGM'
    region     TEXT NOT NULL DEFAULT 'us',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE markets (
    id          SERIAL PRIMARY KEY,
    key         TEXT NOT NULL UNIQUE,  -- e.g. 'h2h', 'spreads', 'totals'
    label       TEXT NOT NULL,         -- e.g. 'Moneyline', 'Spread', 'Over/Under'
    created_at  TIMESTAMPTZ DEFAULT NOW()
);

-- Core odds table — one row per price snapshot
CREATE TABLE odds (
    id            BIGSERIAL PRIMARY KEY,
    event_id      INT NOT NULL REFERENCES events(id),
    bookmaker_id  INT NOT NULL REFERENCES bookmakers(id),
    market_id     INT NOT NULL REFERENCES markets(id),
    -- For h2h/spreads: home_price & away_price; for totals: over_price & under_price
    outcome_label TEXT NOT NULL,  -- 'home' | 'away' | 'over' | 'under' | 'draw'
    price         NUMERIC(8, 2) NOT NULL,  -- American odds (e.g. -110, +250)
    point         NUMERIC(6, 1),           -- Spread/total point value, null for moneyline
    recorded_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_odds_event_id     ON odds(event_id);
CREATE INDEX idx_odds_bookmaker_id ON odds(bookmaker_id);
CREATE INDEX idx_odds_market_id    ON odds(market_id);
CREATE INDEX idx_odds_recorded_at  ON odds(recorded_at);
CREATE INDEX idx_odds_event_market ON odds(event_id, market_id, outcome_label, recorded_at);

-- Convenience view: latest odds per event/book/market/outcome
CREATE VIEW latest_odds AS
SELECT DISTINCT ON (event_id, bookmaker_id, market_id, outcome_label)
    o.id,
    o.event_id,
    o.bookmaker_id,
    o.market_id,
    o.outcome_label,
    o.price,
    o.point,
    o.recorded_at,
    e.home_team,
    e.away_team,
    e.starts_at,
    b.name  AS bookmaker,
    m.label AS market,
    s.name  AS sport
FROM odds o
JOIN events     e ON e.id = o.event_id
JOIN bookmakers b ON b.id = o.bookmaker_id
JOIN markets    m ON m.id = o.market_id
JOIN sports     s ON s.id = e.sport_id
ORDER BY event_id, bookmaker_id, market_id, outcome_label, recorded_at DESC;

-- View: best available price per event/market/outcome across all books
CREATE VIEW best_odds AS
SELECT
    event_id,
    market_id,
    outcome_label,
    home_team,
    away_team,
    starts_at,
    sport,
    market,
    MAX(price) AS best_price,
    MAX(recorded_at) AS last_seen
FROM latest_odds
GROUP BY event_id, market_id, outcome_label, home_team, away_team, starts_at, sport, market;
