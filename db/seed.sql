-- Seed reference data

INSERT INTO sports (name) VALUES
    ('NFL'),
    ('NBA'),
    ('MLB'),
    ('NHL');

INSERT INTO bookmakers (name, region) VALUES
    ('DraftKings',    'us'),
    ('FanDuel',       'us'),
    ('BetMGM',        'us'),
    ('Caesars',       'us'),
    ('PointsBet',     'us'),
    ('BetRivers',     'us');

INSERT INTO markets (key, label) VALUES
    ('h2h',     'Moneyline'),
    ('spreads', 'Spread'),
    ('totals',  'Over/Under');

-- Sample events (relative to a fixed base so dashboards always show data)
INSERT INTO events (sport_id, home_team, away_team, starts_at, status) VALUES
    -- NFL
    (1, 'Kansas City Chiefs',   'San Francisco 49ers',   NOW() + INTERVAL '2 days',  'scheduled'),
    (1, 'Dallas Cowboys',       'Philadelphia Eagles',   NOW() + INTERVAL '3 days',  'scheduled'),
    (1, 'Buffalo Bills',        'Miami Dolphins',        NOW() - INTERVAL '1 day',   'completed'),
    -- NBA
    (2, 'Boston Celtics',       'Milwaukee Bucks',       NOW() + INTERVAL '1 day',   'scheduled'),
    (2, 'Los Angeles Lakers',   'Golden State Warriors', NOW() + INTERVAL '2 days',  'scheduled'),
    (2, 'Denver Nuggets',       'Phoenix Suns',          NOW() - INTERVAL '2 days',  'completed'),
    -- MLB
    (3, 'New York Yankees',     'Boston Red Sox',        NOW() + INTERVAL '4 days',  'scheduled'),
    (3, 'Los Angeles Dodgers',  'San Francisco Giants',  NOW() + INTERVAL '5 days',  'scheduled');

-- Generate odds history for the last 48 hours across bookmakers
-- We use a generate_series to simulate price movements
DO $$
DECLARE
    v_event      RECORD;
    v_book       RECORD;
    v_ts         TIMESTAMPTZ;
    v_home_open  NUMERIC;
    v_away_open  NUMERIC;
    v_spread     NUMERIC;
    v_total      NUMERIC;
    v_drift      NUMERIC;
BEGIN
    FOR v_event IN SELECT id, sport_id FROM events LOOP
        -- Pick random opening lines per event
        v_home_open := (ARRAY[-110,-120,-130,-140,-150,-160,-200,100,110,120,130,140,150,160,200])[floor(random()*15+1)::int];
        v_away_open := CASE WHEN v_home_open < 0 THEN ABS(v_home_open) + 10 ELSE -(ABS(v_home_open) + 10) END;
        v_spread    := (ARRAY[-3.5,-2.5,-1.5,1.5,2.5,3.5,6.5,7.5])[floor(random()*8+1)::int];
        v_total     := 43.5 + floor(random() * 20);

        FOR v_book IN SELECT id FROM bookmakers LOOP
            -- Insert snapshots every 2 hours for the past 48 hours
            FOR v_ts IN
                SELECT gs FROM generate_series(
                    NOW() - INTERVAL '48 hours',
                    NOW(),
                    INTERVAL '2 hours'
                ) gs
            LOOP
                v_drift := (random() - 0.5) * 10;  -- ±5 point drift per snapshot

                -- Moneyline home
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, recorded_at)
                VALUES (v_event.id, v_book.id, 1, 'home', v_home_open + v_drift, v_ts);

                -- Moneyline away
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, recorded_at)
                VALUES (v_event.id, v_book.id, 1, 'away', v_away_open - v_drift, v_ts);

                -- Spread home
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, point, recorded_at)
                VALUES (v_event.id, v_book.id, 2, 'home', -110 + floor(v_drift/2), v_spread, v_ts);

                -- Spread away
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, point, recorded_at)
                VALUES (v_event.id, v_book.id, 2, 'away', -110 + floor(v_drift/2), -v_spread, v_ts);

                -- Over
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, point, recorded_at)
                VALUES (v_event.id, v_book.id, 3, 'over', -110 + floor(v_drift/3), v_total, v_ts);

                -- Under
                INSERT INTO odds (event_id, bookmaker_id, market_id, outcome_label, price, point, recorded_at)
                VALUES (v_event.id, v_book.id, 3, 'under', -110 - floor(v_drift/3), v_total, v_ts);
            END LOOP;
        END LOOP;
    END LOOP;
END;
$$;
