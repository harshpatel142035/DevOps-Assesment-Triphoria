-- 002_indexes.sql
-- Index to optimize:
--   SELECT org_id, status, COUNT(*), SUM(amount)
--   FROM hotel_bookings
--   WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days'
--   GROUP BY org_id, status;
--
-- city is filtered by equality and created_at by a range, so a composite
-- btree index on (city, created_at) lets Postgres seek straight to the
-- matching rows instead of scanning the whole table. org_id, status, and
-- amount are added as INCLUDE columns (not part of the search key) so the
-- planner can satisfy the whole query from the index alone
-- (index-only scan) without a second lookup into the heap for every row.
-- See README.md for the EXPLAIN ANALYZE comparison.

CREATE INDEX IF NOT EXISTS idx_hotel_bookings_city_created_at
    ON hotel_bookings (city, created_at)
    INCLUDE (org_id, status, amount);
