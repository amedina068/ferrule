# Feature tests, fakes and the test database

Docs: `testing.md`, and the "Testing" section of `queues.md`, `mail.md`, `events.md`, `notifications.md`, `http-client.md`, `filesystem.md`, `inertia.md`.

## Shape

- Test the app, not the framework. Do not test routing, built-in rules or `schedule:run`.
- Lead with HTTP feature tests in `tests/`, one file for each resource. Use `#[laravel::test]` and `laravel::testing::prelude::*`.
- Test jobs, listeners and scheduled actions directly, in their own files: `app.job(SendWebhook { delivery_id }).await.assert_succeeded()`.
- Write the failing test first. Each bug fix gets a regression test that failed before the fix.

```rust
use app::models::{Project, User};
use laravel::testing::prelude::*;

#[laravel::test]
async fn a_user_of_another_org_gets_404(app: Application) -> laravel::Result<()> {
    let project = Project::factory().create().await?;
    let stranger = User::factory().create().await?;

    app.get(&format!("/projects/{}", project.id))
        .acting_as(&stranger)
        .await
        .assert_not_found();

    Ok(())
}
```

## The checklist for each endpoint

1. A guest: a redirect to login (web) or `401` (API).
2. A user of another tenant: `404`, with the same body as a missing record.
3. A user with a low role: `403`, or the action is not in the props.
4. Bad input: a validation error on the expected field.
5. The happy path: the response, the stored rows and the dispatched work.
6. Limits: `413` for a big body, `429` after the rate limit.

## Database

- Keep `refresh_database()` in `src/testing.rs`. Each test runs in a transaction that never commits.
- Auto-increment ids do not reset. Never assert a fixed id such as `1`. Use the id of the created record.
- Make records with factories and named states: `User::factory().unverified().create().await?`.
- Use `seed_once(...)` only for reference data that almost every test needs.
- On SQLite CI jobs, set `TEST_DATABASE_URL=sqlite::memory:`. See [sqlite.md](sqlite.md).
- Run the suite on each engine that you ship.

## Fakes

Bind each fake to a named variable. `let _ = mail::fake();` drops the guard at once, and the fake is off.

| Subsystem | Fake |
|---|---|
| Queues | `let queue = queue::fake();` |
| Mail | `let mail = mail::fake();` |
| Notifications | `let notifications = notification::fake();` |
| Events | `let events = event::fake();` |
| HTTP client | `let http = client::fake();` |
| Storage | `let disk = storage::fake("public")?;` |
| Feature flags | `feature::fake(features::new_api, true);` |

For your own services, use `app.swap(MyService::fake())`.

## Time

Use `app.travel(25.hours())`, `app.travel_to(...)` or `app.freeze_time()`. Never sleep in a test. For your own Tokio loops, use `#[tokio::test(start_paused = true)]` and `tokio::time::Instant`, not `std::time::Instant`. Mothtrap had a real 2-second sleep in a test because a worker used `std::time::Instant`.

## Isolation

- No `std::env::set_var` in tests. It is undefined behavior when other threads run, and tests in one binary share threads. If a test needs another env, run a child process with `Command::env`.
- Use a `TempDir` for each test, never a fixed `/tmp` path or a path built from the process id.
- Use port 0 for servers in tests.
- Give tests with timing bounds a wide margin (5 seconds or more), and assert counters, not times.

## Contract tests that pay off

- Walk every `GET` route of the `web` group as each role. Scan the props and the deferred props for banned key names (`password`, `token`, `secret`, `key`) and for the stored secret values.
- Send each secret field in an invalid form, then make sure that the session has no copy of it.
- Snapshot the JSON shapes that clients depend on (the API, the CLI `--json` output), with redactions for ids and times.
- Use `.assert_inertia().component("Posts/Index").has("posts")`. `component(...)` also checks that the page file exists.

## Running

```sh
cargo test
cargo test a_user_of_another_org_gets_404
cargo nextest run --workspace
```

nextest runs each test in its own process, but it does not run doctests. Also run `cargo test --doc`.
