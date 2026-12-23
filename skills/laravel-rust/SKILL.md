---
name: laravel-rust
description: Build and change apps on Laravel for Rust, the `laravel-rust` crate on Axum and Tokio (beta 0.x). Use when Cargo.toml depends on `laravel-rust`, when the user names Laravel for Rust, or when you add handlers, routes, models, migrations, validation, auth, jobs, Inertia pages, config or tests in such an app. Not for Laravel PHP.
---

# Laravel for Rust

Laravel for Rust is the Laravel framework written in Rust. The crate is `laravel-rust`, the import name is `laravel`, and the library name of the app is always `app`. It is beta software. Releases before 1.0 can break APIs.

This skill holds the rules and the pitfalls that a real port found (Mothtrap, an error tracker, ported from Laravel PHP in December 2026). New apps also ship eight starter skills in `.agents/skills/`. If the project has them, use them for the basic API. Use this skill for the field lessons.

## Rule 1: read the docs of the installed version

The crate bundles the docs of its exact version. Read the guide before you use or change a framework API.

```sh
node <this-skill-dir>/scripts/docs-path.mjs
```

The script prints the docs folder. If Node is not installed, run `cargo metadata --format-version 1` and find the `manifest_path` of the `laravel-rust` package. The docs are in `docs/` next to that `Cargo.toml`.

- Start with `documentation.md` for the table of contents.
- Never guess an API from Laravel PHP. Many names are the same, but the behavior is not.
- If the docs do not show an API, say so. Do not invent one.

## Rule 2: pin the version and upgrade on purpose

- Pin an exact version: `laravel-rust = { version = "=0.3.0", features = ["database-sqlite"] }`.
- The database driver is a Cargo feature. Without a driver feature, `laravel::db` does not exist.
- To upgrade, follow [references/upgrade.md](references/upgrade.md).

## Where things live

| Thing | Location |
|---|---|
| App setup: migrations, auth guard, routes, middleware, error statuses | `src/app.rs` |
| Module list | `src/lib.rs` and each `mod.rs` |
| Routes | `src/routes/web.rs`, `api.rs`, `channels.rs` |
| Handlers, one module for each resource | `src/http/handlers/` |
| Middleware, with `HandleInertiaRequests` | `src/http/middleware/` |
| Write operations | `src/actions/` |
| Shared logic, API clients | `src/services/` |
| Read queries that do not fit one model | `src/queries/` |
| Model, its enums, its policy and its factory | `src/models/<model>.rs` |
| Config sections (the only place that reads env) | `src/config/` |
| Commands and the schedule | `src/console/` |
| Jobs, workflows, events, listeners | `src/jobs/`, `src/workflows/`, `src/events/`, `src/listeners/` |
| Migrations (flat folder, file name is the migration name) | `database/migrations/` |
| Inertia pages | `resources/js/pages/` |
| Feature tests | `tests/` |

## The pitfalls that cost the most time

1. **A file with no `mod` line does not compile, and Rust gives no warning.** Laravel finds `#[job]`, `#[command]`, `#[listener]`, `#[schedule::tasks]` and config sections by attribute. A missing `mod` line makes them disappear silently. After you add a file, add its `mod` line.
2. **Do not use the Axum `Form`, `Json` or `Query` extractors.** They skip the Laravel error handling. Use `Valid<T>` with `#[laravel::input]` for the body and `Query<T>` with `#[laravel::query]` for the query string.
3. **`Valid<T>` consumes the body, so it is the last argument.** If you also need the request, take `ValidRequest<T>`.
4. **Every input struct declares who can submit it:** `#[validate(anyone)]`, `#[validate(authenticated)]`, or a `ValidatesRequest::authorize` hook. It does not compile without one.
5. **An invalid form flashes its fields to the session as old input.** The framework leaves out only `password`, `password_confirmation` and `current_password`. Add every other secret field to `errors.dont_flash([...])` in `with_errors`: reset tokens, 2FA codes, API keys, webhook URLs, bot tokens. Mothtrap stored a reset token and channel secrets in plain text in the sessions table before this fix.
6. **Send a list of fields to a page, not a model.** A new column then cannot reach the browser. Put `#[serde(skip)]` on `PasswordHash` and `RememberToken`.
7. **Read the time with `laravel::now()`.** Then `app.travel(...)` controls it in tests.
8. **Unset env values have production defaults.** `APP_ENV` unset means `production`. `SESSION_DRIVER` unset means `cookie`. An unset cache store means `memory`. Rate limit counters and password reset tokens live in the default cache store. A `memory` store loses them on restart and does not share them between servers.
9. **`DB_CONNECTION` accepts `postgres`, not `pgsql`.** Map each env value that differs from Laravel PHP, not only the names.
10. **`queue:work` has no `--tries`, `--timeout` or `--memory` flags.** Put `tries`, `backoff` and `timeout` on `#[job(...)]`.
11. **A queued job stores its module path as its name.** If you move the module, old payloads cannot find the job. Set `#[job(name = "podcasts.process")]` for each job that can wait in a queue during a deploy.
12. **SQLite: a transaction that reads and then writes fails at once with "database is locked".** SQLite does not use the busy timeout for a read-to-write upgrade. Take the write lock with the first statement. See [references/sqlite.md](references/sqlite.md).
13. **`/up` does not check the database.** It returns `200` after boot. Add your own readiness check if the orchestrator needs one.
14. **`migrate` has no distributed lock.** Run it from one server, then restart the servers and the workers.

More pitfalls by area are in the references.

## Handler shape

A handler reads typed input, authorizes, does one action, and returns a response. Keep it short. Use the seven resource names: `index`, `create`, `store`, `show`, `edit`, `update`, `destroy`. For another verb, make a new resource: publishing a post is `published_posts::store`, not `posts::publish`.

```rust
use laravel::inertia::{self, Page, props};
use laravel::model::create;
use laravel::prelude::*;

use crate::models::{Post, User};

#[laravel::input(fills = Post)]
#[validate(authenticated)]
pub struct NewPost {
    #[validate(required, max_length(255))]
    pub title: String,
    #[validate(required)]
    pub body: String,
}

pub async fn show(post: Post) -> Page {
    inertia::render("Posts/Show", props! { post })
}

pub async fn store(
    Authenticated(user): Authenticated<User>,
    Valid(input): Valid<NewPost>,
) -> laravel::Result<Redirect> {
    let post = create!(Post { user: &user, ..input }).await?;

    Ok(redirect!(show, &post))
}
```

## Area references

Read the reference for the area of the change:

- [references/http-and-input.md](references/http-and-input.md): routes, handlers, validation, responses, errors, config.
- [references/data.md](references/data.md): models, queries, transactions, migrations, tenancy.
- [references/sqlite.md](references/sqlite.md): SQLite in production and in tests.
- [references/auth.md](references/auth.md): sessions, login, policies, tokens, CSRF.
- [references/background.md](references/background.md): jobs, workflows, events, the schedule, spawned tasks.
- [references/inertia.md](references/inertia.md): Inertia v3 with React, props, flash, errors.
- [references/testing.md](references/testing.md): feature tests, fakes, the test database.
- [references/upgrade.md](references/upgrade.md): the upgrade procedure.

Related ferrule skills: `harden-rust-service` (security), `rust-review` (code review), `schema-change` (migrations on live data), `ci-gates` (CI and releases), `inertia-dashboard-ux` (the dashboard UI), `rust-cli-dx` (commands and tools).

## Before you finish a change

1. Run `cargo fmt`.
2. Run `cargo clippy --workspace --all-targets -- -D warnings`.
3. Run `cargo test --workspace`. If the app supports Postgres, also run the tests with `TEST_DATABASE_URL` set to a Postgres URL.
4. If you changed the frontend, run `npm run check` and `npm run build`.
5. If you added a file, make sure that it has a `mod` line.
6. If you added a route, run `cargo run -- route:list` and find it in the output.
