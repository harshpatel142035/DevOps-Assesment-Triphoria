-- 001_seed_bookings.sql
-- Seeds hotel_bookings (300 rows, well above the required 100) across
-- multiple cities, orgs, and statuses, plus booking_events for a subset
-- of bookings.
--
-- NOTE: org_id/city/status are picked using array-indexing with a
-- volatile random() call, e.g. (ARRAY[...])[floor(random()*n+1)],
-- rather than `(SELECT ... FROM tmp_table ORDER BY random() LIMIT 1)`.
-- The subquery form is *uncorrelated* (doesn't reference anything from
-- the outer row), so Postgres can legally hoist it out and evaluate it
-- only ONCE for the whole INSERT ... SELECT instead of once per row -
-- which is exactly what happened here (every row got the same city).
-- Array-indexing with random() avoids that because the expression is
-- volatile and inline, so it re-evaluates for every row.

INSERT INTO hotel_bookings (
    id, org_id, hotel_id, city, checkin_date, checkout_date, amount, status, created_at
)
SELECT
    gen_random_uuid(),
    (ARRAY[
        '11111111-1111-1111-1111-111111111111',
        '22222222-2222-2222-2222-222222222222',
        '33333333-3333-3333-3333-333333333333',
        '44444444-4444-4444-4444-444444444444'
    ]::uuid[])[floor(random() * 4 + 1)],
    'HOTEL-' || lpad((floor(random() * 50) + 1)::text, 4, '0'),
    (ARRAY['delhi', 'mumbai', 'bengaluru', 'hyderabad', 'pune'])[floor(random() * 5 + 1)],
    d.checkin,
    d.checkin + (1 + floor(random() * 5))::int, -- 1-5 night stay
    round((2000 + random() * 18000)::numeric, 2),
    (ARRAY['confirmed', 'cancelled', 'pending', 'completed'])[floor(random() * 4 + 1)],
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
