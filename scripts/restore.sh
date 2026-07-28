#!/bin/bash
# restore.sh
# Restores a backup created by backup.sh into a FRESH database inside the
# same running Postgres container, so it never overwrites live data by
# accident. Point at a specific dump file, or omit to use the latest one
# in backups/.
#
# Usage:
#   ./scripts/restore.sh [path/to/backup.dump]
#
# The restored data lands in a new database named hotelbook_restore_test
# (override with RESTORE_DB_NAME). See README.md "Verify restore worked"
# for how to check it.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_DIR="$ROOT_DIR/backups"

CONTAINER_NAME="${DB_CONTAINER:-hotelbook-db}"
DB_USER="${POSTGRES_USER:-app_admin}"
RESTORE_DB_NAME="${RESTORE_DB_NAME:-hotelbook_restore_test}"

BACKUP_FILE="${1:-}"

if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "Error: container '$CONTAINER_NAME' is not running. Start it with:"
    echo "    docker compose -f db/docker-compose.yml up -d"
    exit 1
fi

if [ -z "$BACKUP_FILE" ]; then
    BACKUP_FILE="$(ls -t "$BACKUP_DIR"/hotelbook_backup_*.dump 2>/dev/null | head -n1 || true)"
    if [ -z "$BACKUP_FILE" ]; then
        echo "Error: no backup file given and none found in $BACKUP_DIR"
        echo "Usage: ./scripts/restore.sh [path/to/backup.dump]"
        exit 1
    fi
    echo ">> No file specified, using latest backup: $BACKUP_FILE"
fi

if [ ! -f "$BACKUP_FILE" ]; then
    echo "Error: backup file not found: $BACKUP_FILE"
    exit 1
fi

echo ">> Dropping and recreating fresh database: $RESTORE_DB_NAME"
docker exec -i "$CONTAINER_NAME" psql -U "$DB_USER" -d postgres -v ON_ERROR_STOP=1 \
    -c "DROP DATABASE IF EXISTS ${RESTORE_DB_NAME};" \
    -c "CREATE DATABASE ${RESTORE_DB_NAME};"

echo ">> Restoring $BACKUP_FILE into $RESTORE_DB_NAME ..."
docker exec -i "$CONTAINER_NAME" pg_restore \
    -U "$DB_USER" \
    -d "$RESTORE_DB_NAME" \
    --no-owner \
    --no-privileges \
    < "$BACKUP_FILE"

echo ">> Restore complete."
echo ">> Verify with:"
echo "   docker exec -it $CONTAINER_NAME psql -U $DB_USER -d $RESTORE_DB_NAME -c \"SELECT COUNT(*) FROM hotel_bookings;\""
echo "   docker exec -it $CONTAINER_NAME psql -U $DB_USER -d $RESTORE_DB_NAME -c \"SELECT COUNT(*) FROM booking_events;\""
