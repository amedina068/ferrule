---
name: ci-gates
description: Set up or fix CI and releases for a Rust project, with Laravel for Rust apps in mind - cargo fmt, clippy -D warnings, tests on SQLite and Postgres with nextest, MSRV, cargo-audit and cargo-deny, frontend checks, Docker image build and test, hardened GitHub Actions, and tag releases with cargo-dist, crates.io and npm wrapper packages. Use when you write or change .github/workflows, a Dockerfile, a release process, or when CI is slow, flaky or red.
---

# CI gates and releases

These gates come from the CI of Mothtrap (a Laravel for Rust server) and its Rust client CLI (cargo-dist, crates.io, npm wrappers), December 2026. Each gate caught a real problem at least once.

## The gates for each pull request

Run these as separate jobs, so that a failure names its cause:

1. **Lint:** `cargo fmt --all --check` and `cargo clippy --workspace --all-targets --locked -- -D warnings` in one job, so that the crates compile one time.
2. **Tests on each database engine:** a matrix of `sqlite` and `pgsql`. The sqlite job uses `TEST_DATABASE_URL=sqlite::memory:`. Run `cargo nextest run --workspace --locked --profile ci`, then `cargo test --doc --workspace --locked`.
3. **MSRV:** `cargo +"$MSRV" check --workspace --all-targets --locked`. The release build alone does not check the test targets.
4. **Toolchain agreement:** a script that compares the toolchain in each workflow, `rust-toolchain.toml`, the Dockerfile and `rust-version`. Mothtrap had the version in three places.
5. **Supply chain:** `cargo deny --locked check licenses bans sources` and `cargo machete`. `cargo audit --deny warnings` on push, on pull requests, every week, and before each release.
6. **Frontend:** `npm ci`, `npm run check` (types, lint, format, contrast, unit tests), `npm run build`, and a bundle size check.
7. **Build once, test the binary:** build the release binary and upload it as an artifact. Then run a smoke job (migrate a new database, poll `/up`) and the e2e job with the same binary.
8. **Docker:** build the image with a layer cache, then test it from outside (start, health, stop time, file modes, upgrade from the previous release on the same volume).

The full workflow is in [references/ci.yml](references/ci.yml). The release process is in [references/release.md](references/release.md).

## Workflow hardening

- Pin each action to a full commit SHA, with the version in a comment: `uses: actions/checkout@<sha> # v7.0.1`. Add a script that fails on a tag pin.
- Set `permissions: contents: read` at the top. Give more only to the job that needs it (`packages: write`, `id-token: write`).
- Set `persist-credentials: false` on checkout when the job does not push.
- Set `timeout-minutes` on every job.
- Use `concurrency` with `cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}`, so that each commit on `main` gets a result.
- Build with `--locked` everywhere.
- Run Dependabot for `github-actions`, `cargo` and `npm`, weekly, with a cooldown of 7 days and grouped minor and patch updates. Ignore a pre-1.0 framework such as `laravel-rust`, and upgrade it by hand.

## Speed and flakes

- Use `Swatinem/rust-cache`, not a raw `target/` cache. Give jobs that build the same binaries one `shared-key`, and let only one job save it (`save-if`).
- Do not set `CARGO_INCREMENTAL=0`. Cargo turns off incremental builds in CI by default since 1.99.
- nextest with `retries = 1` shows a test that passes on the retry as `FLAKY`. Fix flaky tests. Do not raise the retry count to hide them.
- An empty `TEST_DATABASE_URL` is not the same as an unset one. The SQLite job of Mothtrap set it to an empty value, the tests used the `.env` file, and a framework race made them fail one time in three.

## Docker builds

- Build the dependencies in their own layer: copy the manifests, build an empty `fn main() {}`, then copy `src/` and `touch` the main file.
- Lock the cargo cache mounts: `--mount=type=cache,target=/usr/local/cargo/registry,sharing=locked`. Without the lock, two parallel builds fail with "File exists (os error 17)".
- Copy every file that `include_str!` or `include_bytes!` reads into the build context. A missing schema file broke a release build.
- Use the GitHub Actions cache: `cache-from: type=gha` and `cache-to: type=gha,mode=max`.
- Cross-compile arm64 with `cargo-zigbuild` instead of QEMU. Use a separate cache scope for it.
- In the image test, make sure that the container stops in a few seconds on `SIGTERM` and loses no work.
- A start script that waits for a database gives each attempt a time limit and stops after a total limit. A slow DNS lookup of an unused service name once added 10 seconds to each restart.
- Pre-releases must not move the `latest` tag. With `docker/metadata-action`, use semver patterns and `latest=auto`.

## Before you change CI

1. Read the current workflows and the scripts that they call.
2. Run the same commands on your machine first.
3. If you add a gate, make sure that `main` passes it, or fix `main` in the same pull request.
4. Write a comment above each job that says what it checks and why.
