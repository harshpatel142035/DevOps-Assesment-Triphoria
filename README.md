# DevOps Assessment: Terraform + Database Reliability

Repository for the assessment covering AWS infrastructure design in Terraform
(plan-only, no real deployment) and local database backup/restore/query
optimization.

## Repo Structure

```
.
├── README.md
├── infra/
│   ├── modules/
│   │   ├── network/        # VPC, public/private subnets, NAT, ALB/ECS/RDS security groups
│   │   ├── ecs/             # ALB, ECS cluster, Fargate task + service
│   │   └── rds/             # Private RDS instance + Secrets Manager credentials
│   └── envs/
│       ├── dev/             # dev environment: small sizing, short retention, no deletion protection
│       │   ├── main.tf
│       │   ├── variables.tf
│       │   ├── dev.tfvars
│       │   └── backend.tf
│       └── prod/            # prod environment: larger sizing, longer retention, deletion protection on
│           ├── main.tf
│           ├── variables.tf
│           ├── prod.tfvars
│           └── backend.tf
├── db/
│   ├── docker-compose.yml
│   ├── init-run-order.sh    # drives migrations/ then seed/ on first container start
│   ├── .env.example
│   ├── migrations/
│   │   ├── 001_create_tables.sql
│   │   └── 002_indexes.sql
│   └── seed/
│       └── 001_seed_bookings.sql
├── scripts/
│   ├── backup.sh
│   └── restore.sh
└── .github/
    └── workflows/
        └── terraform.yml    # fmt / init / validate / plan on PRs, posts plan as PR comment + artifact
```

## Part 1–3: Terraform

Architecture: `Internet → ALB (public subnets) → ECS/Fargate (private subnets) → RDS (private subnets)`.

- RDS has **no public access** and its security group only allows inbound
  traffic from the ECS security group.
- ECS tasks run in private subnets with `assign_public_ip = false`; they are
  only reachable via the ALB security group.
- The ALB is the only component in a public subnet with an internet-facing
  security group.

### Environments

`infra/envs/dev` and `infra/envs/prod` each have their own `variables.tf`,
`.tfvars`, and `backend.tf` (separate state per environment). Differences:

| Setting | dev | prod |
|---|---|---|
| DB instance class | `db.t3.micro` | `db.r6g.large` |
| DB backup retention | 1 day | 30 days |
| DB deletion protection | `false` | `true` |
| Multi-AZ RDS | no | yes |
| NAT gateways | 1 (cost saving) | 2 (one per AZ, HA) |
| ECS task size | 256 CPU / 512 MB | 1024 CPU / 2048 MB |
| ECS desired count | 1 | 2 |

### Running locally (plan-only, no AWS deployment required)

```bash
cd infra/envs/dev
terraform fmt -check -recursive ../../
terraform init -backend=false      # skip remote backend for local review
terraform validate
terraform plan -var-file=dev.tfvars -refresh=false

# same for prod
cd ../prod
terraform init -backend=false
terraform validate
terraform plan -var-file=prod.tfvars -refresh=false
```

`backend.tf` in each environment points at an S3 bucket + DynamoDB lock
table placeholder — update those names to real resources you own if you
ever apply for real; they're intentionally left as placeholders since actual
AWS deployment is not required for this assessment.

### CI (Part 3, optional)

`.github/workflows/terraform.yml` runs on pull requests touching `infra/**`
and, for both `dev` and `prod`:
1. `terraform fmt -check`
2. `terraform init -backend=false`
3. `terraform validate`
4. `terraform plan -refresh=false`

The plan is posted as a PR comment (collapsed under a `<details>` block) and
uploaded as a workflow artifact (`terraform-plan-dev` / `terraform-plan-prod`).
No real AWS credentials are used — dummy credentials are enough to let the
AWS provider initialize for a plan against non-existent resources.

## Part 4–5: Local Database

### Setup

```bash
cd db
cp .env.example .env     # optional, defaults already work
docker compose up -d
docker compose ps        # wait for "healthy"
```

On first start (empty volume), Postgres automatically runs
`init-run-order.sh`, which applies everything in `migrations/` and then
`seed/` in filename order. This creates `hotel_bookings` and
`booking_events`, adds the query-optimization index, and inserts 300 seed
bookings (well over the required 100) across 5 cities, 4 organizations, and
4 statuses, with `booking_events` for roughly 40% of bookings.

To re-run the seed from scratch:

```bash
docker compose down -v   # drops the data volume
docker compose up -d
```

### Verify the seed

```bash
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT COUNT(*) FROM hotel_bookings;"
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT city, COUNT(*) FROM hotel_bookings GROUP BY city;"
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT COUNT(*) FROM booking_events;"
```

### Query optimization (Part 5)

Target query:

```sql
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi'
  AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;
```

Index added in `db/migrations/002_indexes.sql`:

```sql
CREATE INDEX idx_hotel_bookings_city_created_at
    ON hotel_bookings (city, created_at)
    INCLUDE (org_id, status, amount);
```

**Why this index:**
- `city` is an equality filter and `created_at` is a range filter, so putting
  them together as a composite btree key `(city, created_at)` lets Postgres
  seek directly to the matching rows instead of scanning the whole table —
  equality columns first, range column second, following the standard
  "equality, then range" composite index rule.
- `org_id`, `status`, and `amount` are added as `INCLUDE` columns rather than
  extra key columns. They aren't needed to locate rows, only to answer the
  `SELECT`/`GROUP BY`/`SUM`, so `INCLUDE` lets Postgres return them straight
  from the index (an **index-only scan**) without a second trip to the heap
  for every matching row, while keeping the index key itself narrow.

To confirm the plan is using the index:

```bash
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c \
"EXPLAIN ANALYZE
SELECT org_id, status, COUNT(*), SUM(amount)
FROM hotel_bookings
WHERE city = 'delhi' AND created_at >= NOW() - INTERVAL '30 days'
GROUP BY org_id, status;"
```

You should see `Index Only Scan using idx_hotel_bookings_city_created_at`
(possibly with a small `Heap Fetches` count if any rows were recently
updated) instead of a `Seq Scan` on `hotel_bookings`. If you want to see the
before/after difference directly, run the query with `EXPLAIN ANALYZE`
before applying `002_indexes.sql`, then again after.

## Part 6: Backup and Restore

```bash
# from repo root, with db/docker-compose.yml already up
./scripts/backup.sh
```

This creates `backups/hotelbook_backup_<timestamp>.dump` using `pg_dump`
in custom format (needed for `pg_restore`).

```bash
./scripts/restore.sh                                  # restores the latest backup
./scripts/restore.sh backups/hotelbook_backup_20260101_120000.dump   # or a specific file
```

`restore.sh` never touches the live `hotelbook` database — it drops and
recreates a separate database called `hotelbook_restore_test` inside the
same container and restores into that, so the restore can be verified
side-by-side with the original.

### Verify restore worked

```bash
# row counts should match the original database
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT COUNT(*) FROM hotel_bookings;"
docker exec -it hotelbook-db psql -U app_admin -d hotelbook_restore_test -c "SELECT COUNT(*) FROM hotel_bookings;"

docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT COUNT(*) FROM booking_events;"
docker exec -it hotelbook-db psql -U app_admin -d hotelbook_restore_test -c "SELECT COUNT(*) FROM booking_events;"

# spot-check a specific row exists with the same values in both databases
docker exec -it hotelbook-db psql -U app_admin -d hotelbook -c "SELECT * FROM hotel_bookings ORDER BY created_at LIMIT 1;"
docker exec -it hotelbook-db psql -U app_admin -d hotelbook_restore_test -c "SELECT * FROM hotel_bookings ORDER BY created_at LIMIT 1;"
```

If the row counts match and the sample row is identical, the restore is
verified.

## Review Checklist Mapping

| Requirement | Where |
|---|---|
| Terraform infra code | `infra/modules/*`, `infra/envs/*` |
| dev/prod environments | `infra/envs/dev`, `infra/envs/prod` |
| Docker Compose DB | `db/docker-compose.yml` |
| SQL migrations | `db/migrations/*.sql` |
| Seed data script | `db/seed/001_seed_bookings.sql` |
| Backup script | `scripts/backup.sh` |
| Restore script | `scripts/restore.sh` |
| README setup/verification | this file |
