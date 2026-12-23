# HTTP, input, errors and config

Docs: `routing.md`, `handlers.md`, `middleware.md`, `requests.md`, `responses.md`, `validation.md`, `errors.md`, `configuration.md`.

## Routes and handlers

- Keep one handler module for each resource. Use `index`, `create`, `store`, `show`, `edit`, `update` and `destroy`.
- For a verb that is not one of the seven, add a sub-resource module. Examples: `project_archives::store`, `invitation_resends::store`, `invoice_exports::show`.
- A handler validates input, calls an action or a query, and answers. Put SQL in `src/actions/` (writes) or `src/queries/` (reads), not in the handler.
- `actions`, `services` and `queries` never import `crate::http`. Mothtrap had an action that imported a handler to build a URL. The fix moved the URL builder to a service.
- After a `POST`, `PUT`, `PATCH` or `DELETE`, return a redirect: `redirect!(posts::show, &post)` or `Redirect::back()`. Laravel turns `302` into `303` after `PUT`, `PATCH` and `DELETE`.
- End `src/routes/web.rs` with `route.fallback(async || laravel::abort(404))`. An unmatched URL does not run route middleware, so without the fallback the 404 skips your Inertia error page.
- `inertia::render` on a route without `HandleInertiaRequests` (an `api` route) returns a server error.
- Use `StatusCode` constants, not bare numbers. Answer `413` only for a size limit. Any other body read error is `400`.

## Input and validation

- Body: `Valid<T>` with `#[laravel::input]`. Query string: `Query<T>` with `#[laravel::query]`. The two never mix. `Valid<T>` reads only the body, and `Query<T>` reads only the query string.
- Put `Valid<T>` last, because it consumes the body. Use `ValidRequest<T>` when you also need the request.
- Declare the submitter on every input struct: `#[validate(anyone)]`, `#[validate(authenticated)]`, or `impl ValidatesRequest` with `authorize`.
- Validation is not authorization. A valid form from the wrong user is still a 403 or a 404.
- Use `fills = Model` for any struct that writes a model. Then `create!(Post { user: &user, ..input })` fills only the declared fields.
- Use `Option<T>` for a nullable field. Empty text becomes `null` through the default middleware.
- Use `Sometimes<T>` for `PATCH`. A missing field keeps the stored value. `Sometimes<Option<T>>` lets the client clear a field with `null`.
- Use `laravel::numeric::Decimal` for money. Never use `f64`.
- Use `laravel::hash::Password` for password fields. It redacts debug output and rejects input over 72 bytes.
- Add `#[transform(lowercase)]` to email fields. PostgreSQL and SQLite compare text with case.
- Read enums as enums. A form field for a platform or a role is the Rust enum, not a `String` that you compare later.
- Query structs with `Option<T>` or `#[default]` fields are lenient. A bad parameter falls back to the default. If a filter value is not valid, redirect to the default list and flash a message that names the filter. Do not drop it silently.
- Check `upgrade.md` for rule syntax changes. In the release after 0.3.0, `one_of("a", "b")` became `one_of(["a", "b"])`.

## Errors

- Map errors to statuses in one place: `with_errors` in `src/app.rs`.
- Never put SQL, file paths or internal error text in a response body.
- A record of another tenant and a missing record give the same `404` body. Mothtrap once sent an empty 404 for one case and "No query results" for the other. A client then can find which ids exist from the difference.
- Keep secret fields out of old input:

```rust
Application::configure()
    .with_errors(|errors, _| {
        errors.dont_flash(["token", "code", "recovery_code", "api_key", "webhook_url"]);
    })
```

- `dont_flash` matches the field name. Use dot notation for nested fields. Add a test that sends each secret field in an invalid form and then reads the session.
- A CSRF failure is `403` with the header `X-CSRF-Error: token-mismatch`. It is not `419` as in Laravel PHP. If the frontend checks for `419`, change the frontend or add a renderer.

## Config

- Read env values only in `src/config/`. Other code gets a typed `Section`.
- Give each value its real type, so that a bad value stops the start with a list of all problems:

```rust
#[derive(Clone, Section)]
pub struct Mail {
    #[env("MAIL_PORT", default = 2525)]
    pub port: u16,
    #[env("MAIL_TIMEOUT", seconds, default = 10)]
    pub timeout: ExactDuration,
}
```

- The docs show `String`, `Option<String>`, `ExactDuration` and `Vec<String>` fields. Mothtrap also used `bool` and `u16` fields. Read `configuration.md` of your version for the field types that it supports.
- Never parse a value as text and then call `unwrap_or(default)`. Mothtrap read `MAIL_PORT=abc` as 2525 with no error, and a rate limit of `0` became `1`. Refuse such values at start. Use `NonZeroU32` for a limit that cannot be zero.
- Use `checked_mul` when you turn megabytes into bytes.
- List every key that `src/config` reads in `.env.example`, with its default. A review found 17 keys that only the code knew.
- Do not call `std::env::set_var`. It is `unsafe` in edition 2024.
- Production minimum: `APP_ENV=production`, `APP_DEBUG=false`, `APP_KEY=base64:...`, `APP_URL`, `DATABASE_URL`. In production, Laravel answers only the host of `APP_URL` and its subdomains.
- Behind a proxy, call `middleware.trust_proxies([...])` with the proxy addresses. If you do not, every client has the IP of the proxy, and each per-IP rate limit becomes one global limit. Never trust `*` on an exposed port.

## Health check

`/up` returns `200` after boot and `503` if boot failed. It runs before middleware and does not touch the database. To fail the boot when the database is down, run `db::query!("SELECT 1")` in a `booted` callback.
