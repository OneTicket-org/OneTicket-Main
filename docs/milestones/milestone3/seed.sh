#!/usr/bin/env bash
# Seeds demo data for the Milestone 3 flow (list events, hold a seat) into the
# databases of the running compose stack: venues and events in catalogue-db,
# the seats of those events in inventory-orders-db. Event ids are fixed so both
# services agree on them. Re-running resets the demo rows (and their holds).
#
#   docker compose up -d && docs/milestones/milestone3/seed.sh
set -euo pipefail
cd "$(dirname "$0")/../../.."   # repository root, where compose.yaml is

psql_in() { # <compose service> <user>; SQL on stdin
  docker compose exec -T "$1" psql -v ON_ERROR_STOP=1 -q -o /dev/null -U "$2" -d "$2"
}

# The services create their tables at startup (migrations): wait for them.
wait_table() { # <service> <user> <table>
  for _ in $(seq 60); do
    [ "$(docker compose exec -T "$1" psql -U "$2" -d "$2" -Atc "select to_regclass('$3') is not null" 2>/dev/null)" = t ] && return
    sleep 2
  done
  echo "table $3 not found in $1: is the service running?" >&2
  exit 1
}
wait_table catalogue-db catalogue events
wait_table inventory-orders-db inventory_orders seats

echo "Seeding catalogue..."
psql_in catalogue-db catalogue <<'SQL'
BEGIN;
DELETE FROM events WHERE id IN (1001, 1002, 1003);
DELETE FROM venues WHERE id IN (101, 102);
INSERT INTO venues (id, name, city, country, time_zone) VALUES
  (101, 'Teatro Regio', 'Torino', 'IT', 'Europe/Rome'),
  (102, 'Alcatraz', 'Milano', 'IT', 'Europe/Rome');
INSERT INTO events (id, title, genre, starts_at, sales_open_at, venue_id) VALUES
  (1001, 'La Traviata', 'Opera', '2027-03-12 20:00+01', '2026-11-01 10:00+01', 101),
  (1002, 'Rock Night', 'Rock', '2027-04-02 21:00+02', '2026-11-01 10:00+01', 102),
  (1003, 'Il Barbiere di Siviglia', 'Opera', '2027-05-20 20:30+02', '2026-11-01 10:00+01', 101);
-- Keep identity generation ahead of the fixed ids.
SELECT setval(pg_get_serial_sequence('venues', 'id'), GREATEST(102, (SELECT max(id) FROM venues)));
SELECT setval(pg_get_serial_sequence('events', 'id'), GREATEST(1003, (SELECT max(id) FROM events)));
COMMIT;
SQL

echo "Seeding inventory-orders..."
psql_in inventory-orders-db inventory_orders <<'SQL'
BEGIN;
DELETE FROM order_lines WHERE seat_id IN (SELECT id FROM seats WHERE event_id IN (1001, 1002, 1003));
DELETE FROM holds WHERE event_id IN (1001, 1002, 1003);
DELETE FROM seats WHERE event_id IN (1001, 1002, 1003);
-- Rows A-D, seats 1-10 per event; front rows cost more. Inserted in row order so seat ids follow labels.
INSERT INTO seats (event_id, label, sector, amount, currency)
SELECT e.id, r.row || n, CASE WHEN r.row IN ('A', 'B') THEN 'Stalls' ELSE 'Gallery' END,
       CASE WHEN r.row IN ('A', 'B') THEN e.price + 20 ELSE e.price END, 'EUR'
FROM (VALUES (1001, 45.10), (1002, 30.00), (1003, 40.00)) AS e(id, price)
CROSS JOIN (VALUES ('A'), ('B'), ('C'), ('D')) AS r(row)
CROSS JOIN generate_series(1, 10) AS n
ORDER BY e.id, r.row, n;
COMMIT;
SQL

echo "Done: 3 events, 40 seats each. Open http://localhost:5173"
