# SQLite in production and in tests

Docs: `database.md`, `queries.md`, `testing.md`.

SQLite is a good default for a small self-hosted app. It has one writer at a time and no row locks. These rules come from "database is locked" errors that Mothtrap saw under load and in CI.

## Connection settings

Set WAL mode and a busy timeout in the URL:

```ini
DATABASE_URL=sqlite://storage/app/database.sqlite?mode=rwc&journal_mode=wal&synchronous=normal&busy_timeout=5000
```

- WAL lets reads continue while one connection writes.
- `busy_timeout` is in milliseconds. A writer waits up to this time for the lock.
- After a big prune, run a WAL checkpoint, or the `-wal` file stays large.

## The read-to-write trap

The framework starts a deferred transaction (`BEGIN`). The first read takes a snapshot. The first write must then get the write lock. If another connection wrote after that read, SQLite refuses the write at once with `SQLITE_BUSY` or `SQLITE_BUSY_SNAPSHOT`. It does not wait for the busy timeout.

Symptoms: random HTTP 500 errors with "database is locked" when a queue worker, a scheduler or a second process writes at the same time. Mothtrap saw them on invitation accepts, on status changes, and on the first install command in a new container.

The docs show no way to start a transaction with `BEGIN IMMEDIATE`. The fix is to make the first statement a write. Then SQLite takes the write lock at once, and the busy timeout applies:

```rust
use laravel::db::{self, Driver, Transaction};

pub const ATTEMPTS: u32 = 3;

/// Runs `callback` in a transaction that holds the SQLite write lock from its first statement.
/// Keep side effects that cannot run twice out of `callback`, or use `db::after_commit`.
pub async fn write<T, F>(callback: F) -> laravel::Result<T>
where
    F: AsyncFnOnce(&mut Transaction<'_>) -> laravel::Result<T> + Clone,
{
    db::transaction_with_attempts(ATTEMPTS, async move |tx| {
        take_write_lock(tx).await?;
        callback(tx).await
    })
    .await
}

pub async fn take_write_lock(tx: &mut Transaction<'_>) -> laravel::Result<()> {
    if db::default_connection()?.driver() == Driver::Postgres {
        return Ok(());
    }

    // A write that changes no row. It starts the SQLite write transaction.
    db::query!(tx, "UPDATE users SET id = id WHERE 1 = 0").update().await?;

    Ok(())
}
```

- Put this helper in `src/support/transaction.rs`.
- Use it for every app transaction that writes. Add a test that fails if app code calls `db::transaction` directly.
- Add a test that runs a background writer and the app writes in parallel on a SQLite file in WAL mode. Before the fix, most app writes failed in this test.

## Two processes, one file

- If two processes write the same file, both must take the write lock first.
- A process that keeps its own files next to the database (a spool, a cache) takes a lock file at start. A second process then fails at start with a clear error.
- Write files atomically: write a temp file in the same folder, then rename it.

## Tests on SQLite

- In CI, set `TEST_DATABASE_URL=sqlite::memory:` for the SQLite job. Mothtrap set it to an empty value, and the tests then used the SQLite file from `.env`.
- Treat an empty `TEST_DATABASE_URL` as unset in `src/testing.rs`.
- Laravel for Rust 0.3.0 can free a numbered SQLite test copy before the last test rolls back. The next test then fails at once with "database is locked". The framework repo fixed this after 0.3.0 ("Wait for the previous test's rollback before claiming a SQLite test database"). On 0.3.0, use in-memory SQLite in tests.
- Run the full suite on Postgres too, if you support it. Many bugs show on only one engine.
