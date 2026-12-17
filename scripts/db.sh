#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
assert_namespace
require sha256sum
umask 077

# The only database target for writes here is a newly created finance_restore_* DB.
db() { kn exec -i postgres-0 -- "$@"; }

describe_data() {
    local target=$1
    db sh -ec 'export PGPASSWORD="$POSTGRES_PASSWORD"
        exec psql -X -v ON_ERROR_STOP=1 -At -U "$POSTGRES_USER" -d "${1:-$POSTGRES_DB}"' sh "$target" <<'SQL'
SELECT 'alembic=' || version_num FROM alembic_version;
SELECT 'users=' || count(*) FROM users;
SELECT 'categories=' || count(*) FROM categories;
SELECT 'operations=' || count(*) FROM operations;
SELECT 'synthetic_operations=' || count(*) FROM operations
JOIN users ON users.id = operations.author
WHERE users.email LIKE 'course-%@example.com'
  AND operations.name LIKE 'course-operation-%';
SELECT 'synthetic_operations_digest=' || COALESCE(md5(string_agg(
    concat_ws('|', operations.id, operations.name, operations.date AT TIME ZONE 'UTC', operations.amount, operations.category_id),
    chr(10) ORDER BY operations.id)), md5(''))
FROM operations JOIN users ON users.id = operations.author
WHERE users.email LIKE 'course-%@example.com' AND operations.name LIKE 'course-operation-%';
SQL
}

case ${1:-} in
    backup)
        mkdir -p .kube/backups
        backup=$(mktemp -d "$ROOT/.kube/backups/backup.XXXXXX")
        evidence backup
        describe_data '' > "$backup/expected.txt"
        db sh -ec 'export PGPASSWORD="$POSTGRES_PASSWORD"
            exec pg_dump -Fc -U "$POSTGRES_USER" "$POSTGRES_DB"' > "$backup/finance.dump.part"
        mv "$backup/finance.dump.part" "$backup/finance.dump"
        (cd "$backup" && sha256sum finance.dump expected.txt > SHA256SUMS)
        db pg_restore --list < "$backup/finance.dump" > "$EVIDENCE/archive.txt"
        cp "$backup/expected.txt" "$EVIDENCE/source-counts.txt"
        printf 'PASS pg_dump and pg_restore --list\nBackup: %s\n' "$backup"
        ;;
    restore)
        [[ -n ${2:-} ]] || die 'Pass the directory created by scripts/db.sh backup'
        backup=$(cd "$2" && pwd -P)
        [[ $backup == "$ROOT/.kube/backups/"* ]] || die 'Use a backup created under .kube/backups.'
        (cd "$backup" && sha256sum --check --status SHA256SUMS)
        evidence restore
        target="finance_restore_$(date -u +%Y%m%d%H%M%S)_$RANDOM"
        db sh -ec 'export PGPASSWORD="$POSTGRES_PASSWORD"
            exec createdb -U "$POSTGRES_USER" "$1"' sh "$target"
        printf 'Restore target: %s\n' "$target" | tee "$EVIDENCE/database.txt"
        db sh -ec 'export PGPASSWORD="$POSTGRES_PASSWORD"
            exec pg_restore --exit-on-error --single-transaction --no-owner --no-acl -U "$POSTGRES_USER" -d "$1"' sh "$target" \
            < "$backup/finance.dump"
        describe_data "$target" > "$EVIDENCE/restored-counts.txt"
        diff -u "$backup/expected.txt" "$EVIDENCE/restored-counts.txt"
        printf 'PASS verified restored tables, revision and synthetic operation count\n' | tee "$EVIDENCE/result.txt"
        ;;
    count) describe_data '' ;;
    *) die 'Use backup, restore <backup-dir>, or count.' ;;
esac
