# Models, queries, transactions and migrations

Docs: `models.md`, `model-relationships.md`, `queries.md`, `database.md`, `pagination.md`, `migrations.md`, `schema.md`, `factories.md`.

For a migration on a table with live data, also use the `schema-change` skill.

## Models

- `#[model]` derives `Clone`, `Debug` and `Serialize`. Do not derive them again.
- Mark a column with a database default as `#[default]`. Use `Option<T>` for a nullable column.
- Keep the model, its enums, its policy and its factory in one file: `src/models/<model>.rs`, in that order.
- Model queries always select all columns. For a subset, use `db::table(...)`.
- Relationships are never loaded lazily. Eager load with `.with((Post::user, Post::comments))`. Count with `with_count`, not by loading the rows.
- Bulk query writes skip model hooks and events.
- A model is not a page payload. Build a struct with the fields that the page needs.

## Queries

- Use typed columns: `Post::votes.gt(100) & Post::published_at.is_not_null()`. The compiler then checks the names and the types.
- Raw SQL binds captures as parameters: `db::query!("SELECT id FROM users WHERE active = {active}")`. Never build SQL with `format!`.
- If the user picks a sort column, map an enum to a fixed column. Never pass the user text to `order_by`.
- Every list has a limit and pagination. Pair pagination with a deterministic order, with a unique last key: `.order_by(Post::created_at.desc()).order_by(Post::id.desc())`.
- Do not run a query inside a loop over rows. Use `is_in`, a join or eager loading.
- A new query on a big table comes with an index migration. Check the plan with `EXPLAIN` on each engine that you support.
- Use `try_get` and handle the error when you decode a raw row. A type mismatch must not panic.

## Tenancy

- Scope each query on tenant data to the organization of the user.
- A record of another organization answers `404`, the same as a missing record. In a policy, return `Access::deny_as_not_found()`.
- Use one helper for "find this record for this user, or 404". Use it in the web handlers, the API and any MCP tool. Mothtrap had three copies of this check, and they did not agree.
- Use newtypes for ids that are easy to swap: `OrganizationId`, `ProjectId`. A swapped `i64` argument is a tenant leak.

## Transactions

- `db::transaction(async |tx| { ... })` commits on `Ok` and rolls back on an error. A nested call makes a savepoint.
- Keep transactions short. Never call a webhook, SMTP or another HTTP service inside one.
- Run side effects after the commit with `db::after_commit(async move || { ... })`. Jobs dispatched inside a transaction already wait for the commit.
- `db::transaction_with_attempts(3, async |tx| { ... })` runs the closure again on a deadlock. The closure must be `Clone`, and it must not have side effects that cannot run twice.
- A query from `task::spawn` inside a transaction fails.
- Use constraints for invariants: `UNIQUE`, foreign keys, `NOT NULL`. For a racy insert, use an upsert, not a check followed by an insert.
- Lock the parent row when two requests can race on its children. Mothtrap locked the organization row before a project create and before an invite, and locked the membership row before an assignee check.
- For a single-use token (a login link, an invitation), the consume step must be atomic: `DELETE ... RETURNING`, or an `UPDATE` with the old state in its `WHERE`. A cache "get, then forget" lets two parallel requests use the same token.
- SQLite has no row locks and one writer. Read [sqlite.md](sqlite.md).

## Time columns

- Read the time with `laravel::now()`.
- Check the framework default for time precision. Laravel for Rust writes fractional seconds by default. Mothtrap shares tables with another writer that writes whole seconds. It set the precision to 0 in `src/config/database.rs`, not only in `.env`.
- On SQLite, a `Timestamp` field writes `2026-12-14T10:00:00+00:00`, and a raw `strftime` writes `2026-12-14 10:00:00`. Do not compare two formats as text.
- Convert to UTC text in one helper at the database boundary.

## Migrations

- Make a migration with `laravel make:migration create_posts_table`. The file compiles into the binary.
- The signature is `pub async fn migrate(tx: &mut Transaction<'_>) -> laravel::Result<()>`. Versions before 0.3.0 used `AnyTransaction`. Read `migrations.md` of your version.
- Take `db: &Connection` only for a statement that cannot run in a transaction, for example `.online()` (a concurrent index on PostgreSQL). Such a migration must be safe to run again.
- Migrations are forward-only. There is no `down`. Never edit or rename a migration that ran in a shared database: an edited file does not run again, and a renamed file runs twice.
- On MySQL and MariaDB, DDL commits at once. Keep one table change in each migration.
- Use the framework table macros: `laravel::cache::tables!()`, `laravel::queue::tables!()`, `laravel::session::table!()`, `laravel::feature::table!()`, `laravel::workflow::tables!()`.
- Keep portable SQL if you support more than one engine. If you must branch, match on `tx.driver()`.
- Another process can read the schema (a worker, a second binary). Give it the name of the newest migration that it needs. It waits, or refuses to start, until that migration ran.
