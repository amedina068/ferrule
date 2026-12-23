---
name: harden-rust-service
description: Harden a Rust web service (Laravel for Rust, Axum, Tokio) against real attacks - tenant leaks, secrets in props, logs and sessions, body-size and slow-client denial of service, brute force, CSRF and CORS mistakes, SSRF in webhooks, weak tokens, missing headers, and unsafe defaults behind a proxy. Use when you add auth, tokens, webhooks, uploads, public endpoints or an admin surface, before a release, or when the user asks for a security review of Rust service code.
---

# Harden a Rust service

These rules come from two security reviews and three QA rounds of Mothtrap, a self-hosted error tracker on Laravel for Rust (December 2026). Each rule names the bug that it prevents. For general Rust review, use `rust-review`. For the framework API, use `laravel-rust`.

## Procedure

1. List the entry points: web routes, API routes, ingest or webhook routes, MCP or agent tools, CLI commands, background jobs.
2. For each entry point, go through the sections below in order.
3. For each finding, write the severity, `path:line`, the problem, and the smallest fix.
4. For each fix, add a test that fails before the fix.
5. Run `cargo audit` and `npm audit --omit=dev`. Report the advisories.

## 1. Authorization and tenancy

- Authentication is not authorization. Validation is not authorization. Check a policy on each protected action.
- A record of another tenant answers `404`, with the same body as a missing record. Use `Access::deny_as_not_found()` in the policy.
- Use one "find for this user or 404" helper on every surface: web, API, MCP, bulk endpoints. Mothtrap had separate checks that gave different 404 bodies, so a client can find which ids exist.
- Scope child records to their parent. A comment on an issue checks that the issue is in the project of the route.
- A low role does not see the actions, and the server refuses them too. A UI promise such as "shown only once" needs a server rule. Check every endpoint that can return the value, also the vendor or scaffold endpoints.
- Do not let the last owner leave or delete the account.

## 2. Secrets

- **Props:** send an allowlist of fields, never a model. Write a test that walks each `GET` route of the `web` group as each role. The test scans the props and deferred props for banned key names and for the stored secret values. The members page of Mothtrap sent the emails of all members to every member, through a serializer that the API shared.
- **Old input:** add every secret field to `errors.dont_flash([...])`. Laravel for Rust leaves out only the password fields. A failed reset form stored the reset token in the sessions table. A failed channel form stored the webhook URL and the bot token.
- **URLs:** if a link carries a token, move it to the session on the first request and redirect to a clean URL. Redact tokens, nonces and signatures in the access log of the proxy, in the request line and in the `Referer`.
- **History:** on logout, call `inertia::clear_history()?` and send `Cache-Control: no-store` on signed-in HTML. Turn on history encryption for pages that show a token.
- **Debug output:** each type that holds a secret has a manual `Debug` that prints `[redacted]`, and no `Display` or `Serialize`. Check `#[derive(Debug)]` on settings structs, `#[instrument]` without `skip_all`, and panic messages.
- **Show once:** show a new token one time. Store only its hash. To show it again, ask for the password again.
- **Output of tools:** mask tokens in `doctor` output and in error messages. Show a hint only: a prefix and the last 4 characters.
- **Errors to users:** for a failed outbound call, show a fixed sentence and the status code. Never show the remote body, because it can hold secrets.

## 3. Tokens and passwords

- Make tokens from the OS random source (`getrandom`, or the framework helper) with at least 128 bits. A TOTP secret has 160 bits.
- Compare secrets in constant time (`subtle::ConstantTimeEq`), or look up a hash.
- A single-use token is consumed atomically (`DELETE ... RETURNING`, or an `UPDATE` with the old state in `WHERE`). Test 20 parallel uses: only one passes.
- A TOTP code works one time. Test two parallel uses of the same code.
- A password reset revokes the API tokens of the user and any pending device logins.
- An email change asks for the current password and sends a notice to the old address.
- Hash passwords off the async threads. The framework uses bcrypt.

## 4. Brute force and rate limits

- Login: one bucket for the email and the IP, and one bucket for the email alone (for example 20 failures in an hour).
- Two-factor: after many wrong codes in an hour, accept only a recovery code.
- Bearer tokens: count invalid tokens for each client address. After a limit, answer `429` before the token lookup. If auth runs before the throttle, bad tokens are free.
- Store rate limit counters in the `database` or `redis` cache store. The `memory` store resets on restart and is not shared between servers.
- A local in-memory limiter has a key cap (Mothtrap uses 10,000) and a sweep. Random keys must not grow memory.
- Behind a proxy, set the trusted proxies to the proxy addresses. Without this, all clients share the IP of the proxy, and each per-IP limit becomes one global limit. Never trust `*` on a port that the internet can reach. In Docker, the host proxy shows as the bridge gateway, not as loopback.

## 5. Request size and slow clients

- Read a small prefix (for example 128 KiB) until the key or signature check passes. Then read the rest.
- Give all requests that have no checked key one shared byte budget (for example 32 MiB). Over the budget, answer `429`.
- Each body read ends in a time limit (for example 30 seconds). After it, answer `408`.
- Check the token before you read the body. Reject a `Content-Length` over the limit with `413` at once.
- Limit the decompressed size, not only the compressed size: `reader.take(limit + 1)`, then refuse. Accept only the content codings that you need.
- Cap the depth of every recursive walk over untrusted JSON.
- If a disk queue is full, answer `429` before you decode the body.

## 6. CSRF, CORS and cookies

- Laravel for Rust allows a request when `Sec-Fetch-Site` says same origin, and otherwise checks the token. Keep `PreventRequestForgery` on the `web` group.
- Exclude only webhook and ingest routes from CSRF, and check a signature or a key on them.
- `Access-Control-Allow-Origin: *` is acceptable only on token-auth routes that never read cookies.
- Keep `SESSION_SECURE_COOKIE=true` on HTTPS and `SESSION_SAME_SITE=lax` or `strict`.

## 7. Headers

The built-in `SecurityHeaders` sends only `X-Frame-Options: SAMEORIGIN` and `X-Content-Type-Options: nosniff`. Add a middleware on the `web` group for the rest:

- A CSP with a nonce for each request: call `laravel::view::use_csp_nonce(nonce)`. The `vite()` output and the inline script of the root view then use it.
- `Strict-Transport-Security` only on HTTPS responses.
- `Cache-Control: no-store, private` on responses to a signed-in user.
- `Referrer-Policy: strict-origin-when-cross-origin` or stricter.

## 8. Outbound requests (SSRF)

Any URL that a user enters (webhooks, integrations, avatars) can point at the internal network. Read [references/ssrf.md](references/ssrf.md). The short version: check the address after DNS, pin the connection to the checked address, no redirects, no proxy, a timeout, and a bounded response body.

## 9. Untrusted text for agents

- An MCP tool or an API can return text from end users (error messages, comments). Put that text under a dedicated key with a notice that it is untrusted data. In text mode, put marker lines around it.
- Do not connect an admin tool server and a product tool server to the same agent session. Event text can carry a prompt injection.
- Keep admin tool servers off by default.

## 10. Operations

- `APP_DEBUG=false` in production. The debug page shows the error chain and the request.
- Remove seeded or demo users from production builds. Guard every e2e or reset command with an env flag and with the database name taken from the real connection. A fallback to `DB_DATABASE` let a reset command reach a real database.
- Give the `doctor` command warnings for unsafe settings: trusted proxies set to `*`, requests with `X-Forwarded-For` from an untrusted address, debug on in production, a mail transport that only logs.
- Run `cargo audit --deny warnings` and `npm audit --omit=dev --audit-level=high` in CI, every week, and before each release.
