#!/bin/bash
# backup.sh
# Creates a timestamped pg_dump of the local database running in
# Docker Compose (see db/docker-compose.yml).
#
# Usage:
#   ./scripts/backup.sh
#
# Output:
#   backups/hotelbook_backup_YYYYmmdd_HHMMSS.dump  (custom format, for pg_restore)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
BACKUP_DIR="$ROOT_DIR/backups"

CONTAINER_NAME="${DB_CONTAINER:-hotelbook-db}"
DB_USER="${POSTGRES_USER:-app_admin}"
DB_NAME="${POSTGRES_DB:-hotelbook}"

mkdir -p "$BACKUP_DIR"

TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
BACKUP_FILE="$BACKUP_DIR/hotelbook_backup_${TIMESTAMP}.dump"

echo ">> Checking that container '$CONTAINER_NAME' is running..."
if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "Error: container '$CONTAINER_NAME' is not running. Start it with:"
    echo "    docker compose -f db/docker-compose.yml up -d"
    exit 1
fi

echo ">> Creating backup: $BACKUP_FILE"
docker exec -i "$CONTAINER_NAME" pg_dump \
    -U "$DB_USER" \
    -d "$DB_NAME" \
    --format=custom \
    --no-owner \
    --no-privileges \
    > "$BACKUP_FILE"

echo ">> Backup complete: $BACKUP_FILE"
echo ">> Size: $(du -h "$BACKUP_FILE" | cut -f1)"
