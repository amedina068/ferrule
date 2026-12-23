# Sessions, login, policies and tokens

Docs: `authentication.md`, `authorization.md`, `passwords.md`, `verification.md`, `session.md`, `csrf.md`, `cookies.md`, `rate-limiting.md`, `hashing.md`, `urls.md`.

There is no Fortify or Sanctum. The framework gives building blocks, and the app writes its own login, registration, two-factor and token code. For the security rules, also use the `harden-rust-service` skill.

## The user and the guard

- The user model derives `Authenticatable`. Register one session guard for one user type: `auth.session::<model::Users<User>>()`.
- Represent roles with a column and policies. Do not add a second guard for admins.
- Put `#[serde(skip)]` on `password: PasswordHash` and `remember_token: Option<RememberToken>`.
- Mark the auth pages that the app has: `#[laravel::auth::page(login)]`, `home`, `reset_password`, `verification_notice`, `verify_email`.
- Protect route groups with middleware (`Authenticate`, `RedirectIfAuthenticated`, `RequireVerifiedEmail`). Do not check the session by hand in a handler.

## Login

- `auth.attempt(&email, &password)` checks the password, regenerates the session id and logs in. A failure is a validation error on `email`.
- `auth.logout()` clears the session and regenerates the session id and the CSRF token.
- `auth.update_password(&password)` stores the new hash and logs out the other sessions.
- Throttle login with a key of the email and the IP. Also add an email-only bucket (for example 20 failures in one hour), because an attacker can use many IPs against one email.
- Throttle password reset, email verification and the two-factor challenge.
- After many wrong two-factor codes, accept only a recovery code.
- A TOTP code works one time. Store the last used time step and claim it atomically. Test two parallel uses of one code: only one passes.
- Hashing is bcrypt (cost 12 by default). `create!` and `update!` hash a plain value in a `PasswordHash` column.

## Account changes

- Ask for the current password before an email change. Send a notice to the old address.
- A password reset revokes the API tokens of the user and any pending device logins.
- Do not let the last owner of an organization delete the account or leave.
- Use a recent password confirmation before you show a secret again.

## Policies

```rust
pub struct ProjectPolicy;

#[policy]
impl ProjectPolicy {
    pub fn view(user: &User, project: &Project) -> Access {
        if user.organization_id == project.organization_id {
            Access::allow()
        } else {
            Access::deny_as_not_found()
        }
    }
}
```

- Every function in a `#[policy]` block is an ability. Put helpers in a second `impl` block with no attribute.
- Check with `user.authorize(ProjectPolicy::view, &project).await?`, or `user.can(...)` for a `bool`.
- Guests are denied unless the method takes `Option<&User>`.
- An `Err` from an async policy method is a `500`, not a denial.
- Compute the abilities for the frontend in the handler and send them as props (for example `can_edit`). The frontend hides a button, but the server still decides.

## API tokens

The docs show a `RequestGuard` that hashes the bearer token with SHA-256 and looks up the hash. Follow that shape:

- Make tokens from the OS random source, with at least 128 bits.
- Store only the hash. Show the plain token one time, at create.
- Give tokens abilities and an expiry.
- Count failed token checks for each client address, and answer `429` before the lookup after a limit. Mothtrap had no limit on bad bearer tokens because auth ran before the throttle.
- On a route with a request guard, `login`, `attempt`, `logout` and `update_password` return a server error.

## Sessions, cookies and CSRF

- New apps use the `database` session driver. If `SESSION_DRIVER` is unset, the driver is `cookie`.
- `EncryptCookies` encrypts each cookie of the `web` group with `APP_KEY`. Cookies set by global middleware are not encrypted.
- `PreventRequestForgery` allows a request when `Sec-Fetch-Site` says same origin. Otherwise it requires the session token. Laravel PHP checks the token on every request. Know this difference before you port CSRF tests.
- A CSRF failure is `403` with `X-CSRF-Error: token-mismatch`.
- Exclude webhook routes from CSRF with `PreventRequestForgery::new().except(["webhooks/*"])`, and check a signature on them instead.

## Reset and verification

- Reset tokens live in the default cache store, not in a table. Use the `database` or `redis` store in production. With `memory`, a restart breaks every open reset link.
- Reset and verification emails are queued. A queue worker must run.
- A second reset request within 60 seconds sends nothing, and the answer does not tell if the account exists.

## Links with secrets

- Signed URLs: `url::signed_route` and `url::temporary_signed_route`, checked by `ValidateSignature`.
- If a URL carries a token (setup, invitation, login link), move the token into the session on the first request and redirect to a clean URL. Then the address bar, the history, the `Referer` and the access log do not keep it.
- Keep the token out of the page props.
