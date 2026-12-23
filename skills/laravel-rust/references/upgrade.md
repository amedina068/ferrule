# Upgrade Laravel for Rust

Use this procedure when the user asks to upgrade, update or bump `laravel-rust`. Each crate release bundles `docs/upgrade.md` with every breaking change.

## Procedure

1. Record the current version: `cargo pkgid laravel-rust`.
2. Find out if a local override is active: `[patch.crates-io]` in `Cargo.toml`, or `.cargo/config.toml`. If a patch points at a local checkout, do not remove it unless the user asks.
3. Find the target version: `cargo info laravel-rust`, or the version that the user named.
4. If the target is in the same `0.x` series, run `cargo update -p laravel-rust`.
5. If the target is in a new `0.x` series, edit the version in `Cargo.toml`. Keep the `features` and `default-features` values. Then run `cargo update -p laravel-rust`.
6. Run `cargo pkgid laravel-rust` again and record the new version.
7. Find the docs of the new version with `scripts/docs-path.mjs`. Read `upgrade.md` in full. Read it after the bump, not before.
8. List each version section after the old version, up to the new version.
9. Apply the sections from the oldest to the newest. For each item, search `src/`, `database/`, `tests/` and `Cargo.toml` with the patterns that the item gives.
10. For each change of a default, compare it with `src/app.rs`, `src/config/`, `.env.example` and the production settings. Tell the user what to check in production.
11. Update the project skills in `.agents/skills/` if their examples use a changed API.
12. Run `cargo fmt`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` and `cargo run -- route:list`.
13. Report the old and new versions, each item that applied with its files, the default changes to check, and the check results.

## Lessons

- Releases before 1.0 break APIs often. Between 0.2 and 0.3, the database types changed names (`AnyTransaction` became `Transaction`, `AnyConnection` became `Connection`), and the CSRF failure became `403` with `TokenMismatch`.
- Pin the exact version (`=0.3.0`) so that a `cargo update` for another crate does not move the framework.
- Tell Dependabot or Renovate to ignore `laravel-rust`. Upgrade it only with this procedure.
- Check behavior changes that the compiler cannot see. Example: a release made users with "remember me" cookies sign in again.
- If you found a framework bug, write a small reproduction in a new app from the skeleton. Report it upstream with the version, the setup and the failure rate. Mothtrap found the SQLite test database race this way.
