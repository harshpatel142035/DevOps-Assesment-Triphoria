#!/bin/bash
# postgres's docker-entrypoint-initdb.d only auto-runs top-level scripts,
# not files inside subdirectories - so this script drives migrations/ and
# seed/ in the right order the first time the container initializes.
set -euo pipefail

echo ">> Running migrations..."
for f in /docker-entrypoint-initdb.d/migrations/*.sql; do
  echo "   applying $f"
  psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$f"
done

echo ">> Running seed data..."
for f in /docker-entrypoint-initdb.d/seed/*.sql; do
  echo "   applying $f"
  psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f "$f"
done

echo ">> Done."
