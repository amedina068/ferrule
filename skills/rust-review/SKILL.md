---
name: rust-review
description: Review Rust application code (a diff, a branch or a folder) for production bugs, with a checklist of error handling, panics, async and Tokio, concurrency, database access, security, logging, config, tests and tooling. Use when the user asks to review, audit or check Rust code, before a merge of a Rust change, or when you set up lints, clippy.toml or deny.toml.
---

# Rust review

This checklist came from a full review of a 35k-line Laravel for Rust service (Mothtrap, December 2026). Eight reviewer agents read the code in slices. They found real bugs: undefined behavior from `set_var` in tests, a secret in a `Debug` output, blocking file I/O on the runtime, and silent config defaults.

## Procedure

1. Read the project rules first: `AGENTS.md`, `CONTRIBUTING.md`, `ARCHITECTURE.md`.
2. If the code uses a framework (for example `laravel::`), read the framework docs of the installed version before you judge an API.
3. Run the tools and keep the output:
   - `cargo clippy --workspace --all-targets -- -D warnings`
   - `cargo test --workspace` (or `cargo nextest run --workspace`)
   - `cargo audit` and `cargo deny check` if they are installed
4. Read the diff, or the slice, against [references/checklist.md](references/checklist.md). Start with the rows marked H.
5. For each finding, write `path:line`, the checklist id, the severity and the smallest fix.
6. Do not report what clippy already reports, unless the project does not run clippy in CI.
7. Separate "fix now" from "turn on later". A lint with 200 hits is a separate change.
8. If the project has no lint table, propose the one in [references/lints.md](references/lints.md). Measure the hit count first.

## Severity

- **H**: can cause an outage, data loss, wrong stored data, a security hole, or a leak between tenants.
- **M**: a real bug risk, a slow hot path, or a maintenance problem that grows.
- **L**: consistency, style or hygiene.

## The checks that found real bugs

Check these in every review:

1. **No `std::env::set_var` or `remove_var`** in tests or after start. They are `unsafe` in edition 2024 and race with other threads. A test file with a "this binary runs one test" SAFETY comment became false when someone merged the test binaries.
2. **No `unwrap()` on outside data**: requests, headers, files, rows, env, JSON. A remote panic is a denial of service.
3. **No byte slicing of untrusted strings** (`&s[..n]`). It panics on a char boundary. Use `get`, `split_at_checked` or `char_indices`.
4. **No blocking calls in async code**: `std::fs`, `std::thread::sleep`, sync database calls, decompression, password hashing, big regex work. Use `spawn_blocking`.
5. **No std lock guard across `.await`.** Drop the guard in an inner block first.
6. **Every external wait has a timeout**: HTTP clients (reqwest has none by default), SMTP, DNS, pool acquire, body reads, shutdown.
7. **No dropped `JoinHandle` for a long-running loop.** A panic in the task then stops the loop silently.
8. **No silent drop of a `Result`**: `let _ = f()`, `.ok();`, `unwrap_or_default()` on an error that matters.
9. **Secrets have a redacted `Debug`** and no `Display` or `Serialize`. Check every `#[derive(Debug)]` on a struct with a `password`, `secret`, `token`, `key` or `dsn` field. Check `#[instrument]`: without `skip_all`, it records every argument with `Debug`.
10. **Config parses into real types and fails at start.** `parse().unwrap_or(default)` hides a bad value.
11. **Each query on tenant data has the tenant scope.** Another tenant gets `404`.
12. **No network call inside a database transaction.** Side effects run after commit.
13. **Racy inserts use an upsert or a constraint**, not a check followed by an insert.
14. **Bounded memory for maps keyed by input** (rate limiters, caches): a size cap and eviction.
15. **Size limits before buffering**: the body limit, the decompressed limit, part counts, recursion depth for JSON walks.
16. **Constant-time compare for secrets** (`subtle::ConstantTimeEq`), or store a hash and look it up.
17. **Arithmetic on input uses `checked_*` or `saturating_*`.** Release builds wrap silently.
18. **Test isolation**: a `TempDir` for each test, no fixed `/tmp` paths, no shared folders that one test deletes under another, no sleeps.

## Output format

```text
## Findings

| ID | Sev | Where | Problem and fix |
|---|---|---|---|
| F1 | H | src/mail/smtp.rs:35 | `SmtpSettings` derives `Debug` and has a password field (TYP-9). Write a manual `Debug` that prints `[redacted]`. |

## Turn on later
- `string_slice` (69 hits): one PR, review each site.

## Not a problem (checked)
- ...
```

Write the findings in Simple English: short sentences, active voice, the fix as a command.
