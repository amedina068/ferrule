---
name: schema-change
description: Plan and write a database migration that is safe on live production data in a Laravel for Rust app (forward-only migrations, SQLite, PostgreSQL, MySQL). Use when you add, rename, drop or change a column, table, index or constraint, backfill data, change a key format, or ship a release with migrations. Think in production row counts, not the local database.
---

# Safe schema changes

Laravel for Rust migrations are Rust files that compile into the binary. They are forward-only: there is no `down` and no rollback command. A bad migration on production data has no undo. Plan each change for the production row count and for the old code that still runs during the deploy.

Read `migrations.md` and `schema.md` of the installed version first (see the `laravel-rust` skill for the docs path).

## Procedure

1. Write down the change, the tables, and the production row count of each table. If you do not know the count, ask, or assume millions.
2. Find every reader and writer of the table: handlers, queries, jobs, a second binary or worker, the API, the CLI, reports. Old code keeps running while the new code deploys.
3. Classify the change (table below). If it is not "safe in one step", split it into releases.
4. Write the migration. Use the schema builder, so that the SQL is right for each engine.
5. Test on each engine that you ship: `cargo test` on SQLite and with `TEST_DATABASE_URL` on Postgres.
6. Test the upgrade: start the previous release on a volume, write data, stop it, start the new release on the same volume. Mothtrap runs this for each earlier release in CI.
7. Update the schema document (for example `docs/schema.md`) in the same pull request.
8. Write the upgrade note: back up first, the migration time on a big table, and any manual step.

## Classify the change

| Change | One step? | How |
|---|---|---|
| Add a table | Yes | |
| Add a nullable column, or a column with a constant default | Yes | On MySQL and MariaDB, chain `.instant()` |
| Add an index on a big table | Yes, with care | PostgreSQL: `.online()` in a migration that takes `&Connection` |
| Add `NOT NULL` to an existing column | No | Add nullable, backfill, then enforce in a later release |
| Rename a column or table | No | Add the new one, write both, backfill, read the new one, then drop the old one |
| Drop a column or table | No | Stop all reads and writes in release N, drop in release N+1 |
| Change a column type | No | New column, backfill, switch, drop |
| Change a key format (case, length) | No | Update the keys and all columns that reference them in one migration, with the foreign keys dropped and added again |
| Change a table that queued jobs use | No | Drain the queue first |

## Rules

- Never edit or rename a migration that ran in a shared database. An edited file does not run again. A renamed file runs a second time. Before the first deploy of a migration, you can edit it and run `migrate:fresh` locally.
- Take `&mut Transaction<'_>` by default. On PostgreSQL and SQLite, a failed migration then rolls back with its record.
- On MySQL and MariaDB, DDL commits at once. Keep one table change in each migration file.
- Take `db: &Connection` only when a statement cannot run in a transaction: a concurrent index, or a backfill that commits in batches. Such a migration runs again from the top after a failure, so make each statement safe to repeat (`IF EXISTS`, `IF NOT EXISTS`, `WHERE new_col IS NULL`).

```rust
use laravel::db::Connection;

pub async fn migrate(db: &Connection) -> laravel::Result<()> {
    // A failed concurrent build leaves an invalid index, so drop it before you try again...
    db.query("DROP INDEX CONCURRENTLY IF EXISTS events_received_at_index").statement().await?;

    db.schema()
        .alter("events", |table| {
            table.index("received_at").online();
        })
        .await
}
```

- Backfill in batches of a fixed size, each in its own short transaction, ordered by the primary key. Never update millions of rows in one statement on a live table.
- On MySQL and MariaDB, `.lock(Lock::None)` makes a statement fail instead of locking the table. Use it on big tables.
- Write portable SQL if you ship more than one engine. If you must branch, match on `tx.driver()`.
- Use the framework macros for framework tables: `laravel::queue::tables!()`, `laravel::session::table!()`, `laravel::cache::tables!()`.
- Check the time precision. Laravel for Rust stores 6 fractional digits by default. If another writer or an old app shares the table, set `DB_TIME_PRECISION` (or `time_precision` on the connection) to match, in config code, not only in `.env`.

## Deploys

- `migrate` has no distributed lock. Run `./app migrate --force` from one server, then restart the servers and the workers.
- In production, `migrate` asks for confirmation unless you pass `--force`.
- If another process reads the schema (a worker, an ingest, a second binary), give it the name of the newest migration that it needs. It waits, or refuses to start, until that migration ran. Change that name in the same pull request as the migration.
- Queued jobs can hold the only copy of work that users wait for. Before a migration that changes the job tables, drain the queue with `queue:work --stop-when-empty`. Rename old tables to `legacy_*` and print their counts instead of dropping them.
- Password reset tokens live in the cache store. A change of the cache store breaks open reset links. Say so in the release note.

## Review questions

Ask these before you approve a migration:

1. How many rows does each table have in production, and how long does this take on them?
2. Does any statement lock writes on a big table? For how long?
3. Can the old code run against the new schema during the deploy?
4. Is a failed run safe to run again?
5. Is there a backup step in the upgrade note?
6. Did the upgrade test run from the previous release, with real data on the volume?
7. Did the schema document change in the same pull request?
