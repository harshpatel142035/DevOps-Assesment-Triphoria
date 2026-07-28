-- 001_seed_bookings.sql
-- Seeds hotel_bookings (300 rows, well above the required 100) across
-- multiple cities, orgs, and statuses, plus booking_events for a subset
-- of bookings.

-- A small, fixed set of org ids so GROUP BY org_id produces meaningful
-- multi-row results.
CREATE TEMP TABLE tmp_orgs (org_id UUID);
INSERT INTO tmp_orgs (org_id) VALUES
    ('11111111-1111-1111-1111-111111111111'),
    ('22222222-2222-2222-2222-222222222222'),
    ('33333333-3333-3333-3333-333333333333'),
    ('44444444-4444-4444-4444-444444444444');

CREATE TEMP TABLE tmp_cities (city TEXT);
INSERT INTO tmp_cities (city) VALUES
    ('delhi'), ('mumbai'), ('bengaluru'), ('hyderabad'), ('pune');

CREATE TEMP TABLE tmp_statuses (status TEXT);
INSERT INTO tmp_statuses (status) VALUES
    ('confirmed'), ('cancelled'), ('pending'), ('completed');

INSERT INTO hotel_bookings (
    id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at
)
SELECT
    gen_random_uuid(),
    (SELECT org_id FROM tmp_orgs ORDER BY random() LIMIT 1),
    'HOTEL-' || lpad((floor(random() * 50) + 1)::text, 4, '0'),
    (SELECT city FROM tmp_cities ORDER BY random() LIMIT 1),
    d.checkin,
    d.checkin + (1 + floor(random() * 5))::int, -- 1-5 night stay
    round((2000 + random() * 18000)::numeric, 2),
    (SELECT status FROM tmp_statuses ORDER BY random() LIMIT 1),
    -- spread created_at across the last 90 days so the "last 30 days"
    -- filter in the target query only matches a subset of rows
    now() - (random() * interval '90 days')
FROM (
    SELECT gs AS seq,
           (CURRENT_DATE - (floor(random() * 60))::int) AS checkin
    FROM generate_series(1, 300) AS gs
) d;

-- booking_events for roughly 40% of bookings, 1-3 events each
INSERT INTO booking_events (booking_id, event_type, payload, created_at)
SELECT
    b.id,
    e.event_type,
    jsonb_build_object('note', e.event_type || ' via seed script', 'source', 'seed'),
    b.created_at + (random() * interval '2 days')
FROM hotel_bookings b
CROSS JOIN LATERAL (
    SELECT unnest(
        CASE floor(random() * 3)::int
            WHEN 0 THEN ARRAY['booking_created']
            WHEN 1 THEN ARRAY['booking_created', 'payment_received']
            ELSE ARRAY['booking_created', 'payment_received', 'booking_confirmed']
        END
    ) AS event_type
) e
WHERE random() < 0.4;

DROP TABLE tmp_orgs;
DROP TABLE tmp_cities;
DROP TABLE tmp_statuses;
