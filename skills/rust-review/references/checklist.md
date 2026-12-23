# Rust production checklist

Each row: id, rule, how to find it, severity. Sources: the Rust API Guidelines, the Clippy lint list, the Tokio docs, the Microsoft Pragmatic Rust Guidelines, the OWASP cheat sheets, and the Mothtrap review of December 2026.

## ERR: error handling

| ID | Rule | Find | Sev |
|---|---|---|---|
| ERR-1 | Libraries return typed error enums (`thiserror`). The app uses one app error type. No `Result<_, String>` or `Box<dyn Error>` in public functions. | `rg 'Result<[^>]*,\s*(String\|Box<dyn)'` | M |
| ERR-2 | Keep the source chain with `#[source]` or `#[from]`. Do not turn an error into a string. | `rg 'map_err\(\|\w+\|.*to_string'`, clippy `map_err_ignore` | M |
| ERR-3 | An error shows its source in `Display` or returns it from `source()`, not both. Messages are lower case with no period at the end. | Read `#[error("...: {0}")]` on `#[from]` fields | L |
| ERR-4 | Add context at boundaries: the id, the path or the URL that failed. | Bare `?` on I/O in loops | M |
| ERR-5 | Never drop a `Result` silently. | clippy `let_underscore_must_use`, `unused_result_ok`, `rg 'let _ = .*\.await\|\.ok\(\);'` | H |
| ERR-6 | Map errors to HTTP statuses in one place. No SQL, paths or internals in bodies. | Read the error mapping, `rg 'format!\(.*\{e' src/http` | H |
| ERR-7 | Keep `Err` small. Box large variants. | clippy `result_large_err` | L |
| ERR-8 | Log an error one time, where you handle it. Do not log and also return it. | `error!` followed by `return Err` | L |
| ERR-9 | Use `?`, `let else` and let chains for early returns. | clippy `question_mark`, `manual_let_else` | L |

## PAN: panics

| ID | Rule | Find | Sev |
|---|---|---|---|
| PAN-1 | No `unwrap()` on outside data. | clippy `unwrap_used` | H |
| PAN-2 | `expect("...")` only for an invariant that the code guarantees. The message states the invariant. | Read each `expect` | M |
| PAN-3 | No direct index or slice on untrusted data. String slices must land on a char boundary. | clippy `indexing_slicing`, `string_slice` | H in parsers |
| PAN-4 | No `todo!`, `unimplemented!` or `dbg!` in shipped code. | clippy `todo`, `unimplemented`, `dbg_macro` | H |
| PAN-5 | Arithmetic on input uses `checked_*` or `saturating_*`: division, time math, `try_from(..).unwrap()`. | clippy `arithmetic_side_effects` (module level) | M |
| PAN-6 | A function that returns `Result` does not panic. | clippy `panic_in_result_fn`, `unwrap_in_result` | M |
| PAN-7 | A long-running loop must not die silently. Check the `JoinHandle`, log the panic, then restart or exit. Do not use `catch_unwind` as error handling. | `rg 'tokio::spawn\|JoinHandle'` | H |
| PAN-8 | `lock().unwrap()` on a std `Mutex` is fine. Do not hide poisoning with `into_inner` where data can be half-updated. | `rg 'PoisonError\|into_inner'` | L |

## OWN: ownership and allocation

| ID | Rule | Find | Sev |
|---|---|---|---|
| OWN-1 | Take `&str`, `&[T]`, `&Path`, not `&String`, `&Vec`, `&PathBuf`. | clippy `ptr_arg` | L |
| OWN-2 | Take ownership only when you store or consume the value. | clippy `needless_pass_by_value` | L |
| OWN-3 | No clone only to please the borrow checker on a hot path. | clippy `redundant_clone`, `implicit_clone` | M hot |
| OWN-4 | Write `Arc::clone(&x)`. | clippy `clone_on_ref_ptr` | L |
| OWN-5 | Return `Cow<'_, str>` when a transform usually changes nothing. | Functions that always build a new `String` | M hot |
| OWN-6 | Use `mem::take` or `mem::replace` to move out of `&mut`. | clippy `mem_replace_with_default` | L |

## ASY: async and Tokio

| ID | Rule | Find | Sev |
|---|---|---|---|
| ASY-1 | No blocking calls on runtime threads. Use `tokio::fs` or `spawn_blocking`. | `rg 'std::fs::\|thread::sleep\|Command::new'` in `async fn`, clippy.toml `disallowed-methods` | H |
| ASY-2 | No std lock guard, `RefCell` borrow or entered span across `.await`. | clippy `await_holding_lock`, `await_holding_refcell_ref` | H |
| ASY-3 | Edition 2024 drop order: temporaries in an `if let` scrutinee drop before `else`. Check locks taken in a scrutinee. | `rg '(if let\|match) .*\.lock\(\)'` | M |
| ASY-4 | Each `select!` branch is cancel-safe, or a comment says why lost progress is fine. | Read each `select!` | H |
| ASY-5 | Every external wait has a timeout. | `rg 'Client::new\|Client::builder'`, check `.timeout(` | H |
| ASY-6 | Backpressure: bounded channels and queues. When full, answer `429` or `503`. | `rg 'unbounded_channel'` | H |
| ASY-7 | No fire-and-forget spawn unless the task logs its own errors. Use `JoinSet` or `TaskTracker`. Give the task a span. | `rg 'tokio::spawn'` | M |
| ASY-8 | Graceful shutdown: stop new work, finish in-flight work, flush, within a deadline. | `rg 'ctrl_c\|signal\|CancellationToken'` | H |
| ASY-9 | Long CPU loops yield or move to `spawn_blocking`. | Async loops with no `.await` | M |
| ASY-10 | Box large futures. | clippy `large_futures` | L |
| ASY-11 | No `block_on`, `Runtime::new` or `block_in_place` inside async code. | `rg 'block_on\|block_in_place'` | H |
| ASY-12 | `interval` sets `MissedTickBehavior::Delay` or `Skip`. | `rg 'interval\('` | M |
| ASY-13 | New code uses native async fn in traits, not `#[async_trait]`. | `rg 'async_trait'` | L |

## CON: concurrency

| ID | Rule | Find | Sev |
|---|---|---|---|
| CON-1 | Shared state lives in app state behind `Arc`. Globals only for constants (`LazyLock`, `OnceLock`). No `static mut`. | `rg 'static mut\|lazy_static!\|once_cell'` | M |
| CON-2 | Short critical sections: no I/O, `.await` or big logs while a lock is held. | Read each `.lock()` scope | M |
| CON-3 | Take two locks always in one order. Better: one lock. | Functions with two `.lock()` calls | H |
| CON-4 | Atomics: `Relaxed` only for counters. A flag that publishes data needs `Release` and `Acquire`. | `rg 'Ordering::'` | H if wrong |
| CON-5 | Maps keyed by input have a size cap and eviction. | Rate limiters, caches | H |
| CON-6 | File writes are atomic: temp file in the same folder, then rename. Use `sync_all` when durability matters. One process claims a file (rename or `File::try_lock`). | Read the file writers | H |
| CON-7 | No `env::set_var` after start or in tests. | `rg 'set_var\|remove_var'` | M |

## TYP: types

| ID | Rule | Find | Sev |
|---|---|---|---|
| TYP-1 | Newtypes for ids that are easy to swap. | `rg 'fn \w+\([^)]*: i64,[^)]*: i64'` | M, H for tenancy |
| TYP-2 | Parse once into a type that enforces the rule (`WebhookUrl`, `ProjectKey`). | The same string checked in two places | M |
| TYP-3 | Enums, not bool flags or state strings. Convert to text in one place. | clippy `fn_params_excessive_bools` | M |
| TYP-4 | Match your own enums with no `_ =>`. | clippy `match_wildcard_for_single_variants` | M |
| TYP-5 | No `#[non_exhaustive]` on internal types. Input enums that accept unknown values get an `Other(String)` variant. | `rg 'non_exhaustive'` | L |
| TYP-6 | A builder for many optional fields. | clippy `too_many_arguments` | L |
| TYP-7 | `#[must_use]` where ignoring the result is a bug. | clippy `return_self_not_must_use` | L |
| TYP-8 | The smallest visibility that works. | rustc `unreachable_pub` (one-off) | L |
| TYP-9 | A secret has its own type with a redacted `Debug` and no `Display` or `Serialize`. | `#[derive(Debug)]` near `password\|secret\|token\|key` | H |
| TYP-10 | Derive `Debug` on all types. Add `Default` when `new()` has no arguments. | clippy `new_without_default` | L |
| TYP-11 | Use `Duration` and time types in signatures, not `*_secs: u64`. | Parameters named `*_secs`, `*_ms` | M |
| TYP-12 | `Option<&T>`, not `&Option<T>`. `as_`, `to_`, `into_` naming. No `get_` prefix. | clippy `ref_option`, `wrong_self_convention` | L |

## MOD: modules

| ID | Rule | Find | Sev |
|---|---|---|---|
| MOD-1 | Follow the project layout. No SQL in handlers. | `rg 'db::\|SELECT' src/http/handlers` | M |
| MOD-2 | A pure crate does no I/O. | `rg 'std::(fs\|net\|env)\|tokio'` in it | M |
| MOD-3 | Dependencies go one way. Actions and services do not import `http`. | `rg 'use crate::http' src/actions src/services` | M |
| MOD-4 | One module file style (`mod.rs`, or `foo.rs` with `foo/`). Do not mix. | clippy `self_named_module_files` | L |
| MOD-5 | Split a file by responsibility near 800 lines. No `utils`, `helpers` or `common` modules. | `wc -l` | L |
| MOD-6 | One public path for each item. No `pub use x::*`. | `rg 'pub use .*\*'` | L |
| MOD-7 | Shared deps in `[workspace.dependencies]`, one version of each crate. | `cargo tree -d` | M |
| MOD-8 | Test and e2e helpers refuse to run in production: a guard on an env flag and on the database name taken from the real connection. | Read the guards | H |

## PRF: performance

| ID | Rule | Find | Sev |
|---|---|---|---|
| PRF-1 | Hot paths have a benchmark or a load test. Claims come with numbers. | `ls benches` | M |
| PRF-2 | No `format!` or `to_string()` in hot loops. | clippy `format_push_string`, `needless_collect` | M |
| PRF-3 | Compile a regex one time (`LazyLock<Regex>`). | clippy `regex_creation_in_loops` | H |
| PRF-4 | serde: `from_slice` on bytes. Avoid `Value` round trips. | `rg 'from_reader\|to_value\('` | M |
| PRF-5 | Keep SipHash for maps keyed by attacker data. | `rg 'FxHash\|AHash\|foldhash'` | M |
| PRF-6 | Buffer file I/O and flush before rename. | `rg 'File::(open\|create)'` | M |
| PRF-7 | Batch database writes. Empty ticks are cheap. | Read the worker | M |
| PRF-8 | Per-item logs at `debug` or `trace`. No `Debug` of whole payloads. | `rg 'info!\('` in hot paths | M |

## DB: database

| ID | Rule | Find | Sev |
|---|---|---|---|
| DB-1 | Bind every value. Identifiers come from an allow-list. | `rg -i 'format!\(\s*"[^"]*(select\|where\|order by)'` | H |
| DB-2 | Each query on tenant data has the tenant scope. Another tenant gets `404`. | Read each query, check the tests | H |
| DB-3 | All-or-nothing writes in one short transaction. No network calls inside. Side effects after commit. | Read transaction bodies | H |
| DB-4 | SQLite: take the write lock first, set `busy_timeout`, use WAL. | Read the transaction helper | M |
| DB-5 | No query inside a loop over rows. | `rg -U 'for .* in [^{]*\{[^}]*\.await'` | M |
| DB-6 | Every list has a limit and a deterministic order. | Queries with no limit | M |
| DB-7 | Indexes match the `WHERE` and `ORDER BY` of hot queries. | `EXPLAIN` on each engine | M |
| DB-8 | Constraints enforce invariants. Racy inserts use an upsert. | Select then insert of one key | H |
| DB-9 | Portable SQL if you support more than one engine. CI tests each engine. | `rg -i 'ilike\|::text\|jsonb\|strftime'` | M |
| DB-10 | Never edit or rename a migration that ran. Destructive changes take several releases. | `git log database/migrations` | H |
| DB-11 | Decode columns with `try_get`. | `rg 'row\.get\('` | M |
| DB-12 | Do not hold a pooled connection across unrelated awaits. | Read long functions | M |

## SEC: security

| ID | Rule | Find | Sev |
|---|---|---|---|
| SEC-1 | Check sizes before you buffer: body, decompressed size (`take(limit + 1)`), part counts. | `rg 'read_to_end\|to_bytes\('` | H |
| SEC-2 | `checked_*` arithmetic and `try_from` casts on sizes and offsets from input. | clippy `cast_possible_truncation` | H in parsers |
| SEC-3 | Constant-time compare for tokens, signatures, codes. | `rg -i '(token\|secret\|signature)\w*\s*=='` | H |
| SEC-4 | Tokens from the OS random source, at least 128 bits. | Read token creation | H |
| SEC-5 | Each recursive walk of untrusted JSON has a depth cap. Never turn on serde_json `unbounded_depth`. | Recursive functions | H |
| SEC-6 | User-supplied regex gets a size limit and an input length cap. | `rg 'RegexBuilder'` | M |
| SEC-7 | SSRF: check outbound URLs after DNS, pin the IP, no redirects, no proxy, a timeout. | Read the webhook client | H |
| SEC-8 | No file path from input. Generate names. | `rg '\.join\('` | H |
| SEC-9 | Parse untrusted text with typed parsers and handle the errors. No `_unchecked`. | `rg 'to_str\(\)\.unwrap\|_unchecked'` | H |
| SEC-10 | Scrub personal data before you store or log it. A test proves it. | Read the pipeline | H |
| SEC-11 | Passwords with bcrypt or argon2, off the async threads. API tokens stored hashed. | Read the auth code | H |

## LOG: logging

| ID | Rule | Find | Sev |
|---|---|---|---|
| LOG-1 | Use `tracing`. No `println!` except the CLI output module. | clippy `print_stdout`, `print_stderr` | M |
| LOG-2 | Structured fields and a constant message: `info!(project_id, events = n, "The worker stored the batch.")`. | `rg '(info\|warn\|error)!\("[^"]*\{'` | L |
| LOG-3 | `#[instrument(skip_all, fields(...))]`. | `rg '#\[instrument'` without `skip` | H |
| LOG-4 | No `Span::enter()` guard across `.await`. Use `.instrument(span)`. | clippy.toml `await-holding-invalid-types` | M |
| LOG-5 | No secrets or raw personal data in logs. Log ids and counts. | `rg -i '!\(.*(password\|token\|secret\|authorization)'` | H |
| LOG-6 | Log the full error chain. | Read `error!` sites | M |
| LOG-7 | `error` = an operator must act, `warn` = degraded but handled, `info` = lifecycle, `debug` = per item. | Read the levels | L |
| LOG-8 | Spawned tasks carry a span with their name and ids. | `.instrument(` on spawns | L |

## CFG: configuration

| ID | Rule | Find | Sev |
|---|---|---|---|
| CFG-1 | Read env vars only in the config module. | `rg 'env::var' src --glob '!src/config/**'` | M |
| CFG-2 | Check all config at start and fail with a clear list. | Read the config module | M |
| CFG-3 | Parse into real types. A bad value is an error, not a default. | `unwrap_or(` on parsed env values | M |
| CFG-4 | Config structs with secrets have a redacted `Debug`. | See TYP-9 | H |
| CFG-5 | Config does not change after start. | `rg set_var` | M |
| CFG-6 | Every key is in `.env.example` with its default. | Compare the key lists | L |

## TST: tests

| ID | Rule | Find | Sev |
|---|---|---|---|
| TST-1 | Unit tests beside pure logic. HTTP behavior in feature tests. | Modules with no tests | M |
| TST-2 | Property tests for parsers of untrusted data. | `rg 'proptest!'` | M |
| TST-3 | Fuzz byte entry points in a scheduled job. | `ls fuzz/` | M |
| TST-4 | Snapshot tests for JSON contracts, with redactions. | `rg 'assert_json_snapshot'` | M |
| TST-5 | Isolation: own database, own `TempDir`, port 0, no env changes. | `rg 'set_var\|"/tmp/' tests` | H |
| TST-6 | No sleeps. Use paused time or the framework time fakes. | `rg 'sleep\(' tests` | M |
| TST-7 | No dependence on map order, the wall clock or test order. | Asserts on map output | M |
| TST-8 | Each bug fix has a test that failed first. | Read the tests | L |
| TST-9 | Error paths are tested: `4xx`, cross-tenant `404`, `413`, `429`. | Failure cases for each handler | M |
| TST-10 | Concurrency-sensitive parts have parallel tests. | Read the tests | M |
| TST-11 | Group many test files into a few binaries, or run nextest. | `ls tests/*.rs \| wc -l` | L |

## DOC, LNT, BLD, DEP

| ID | Rule | Sev |
|---|---|---|
| DOC-1 | Comments are rare and say why. | L |
| DOC-2 | Magic numbers are named constants with units. | L |
| DOC-3 | Lint overrides use `#[expect(lint, reason = "...")]`, not `#[allow]`. | L |
| DOC-4 | When a contract changes, change its doc in the same PR. | M |
| LNT-1 | The workspace has a lint table (see [lints.md](lints.md)). | H |
| LNT-2 | CI fails on warnings with `-D warnings`. Never `#![deny(warnings)]` in source. | L |
| LNT-3 | `clippy.toml` bans dangerous methods. | M |
| LNT-4 | Check the MSRV for all targets in CI. | M |
| BLD-1 | `[profile.release]` is chosen on purpose. | M |
| BLD-2 | nextest in CI with retries that report flaky tests. Doctests run separately. | M |
| BLD-3 | `--locked` builds, actions pinned by SHA, least-privilege permissions, job timeouts. | L |
| DEP-1 | `cargo audit` blocks CI. Each ignore has a reason and a revisit date. | L |
| DEP-2 | `cargo deny` checks licenses, sources and bans. | M |
| DEP-3 | One TLS stack, minimal features. | L |
| DEP-4 | Before you add a crate, check its maintenance, unsafe code, build script, license and size of its tree. No git deps. | M |
| DEP-5 | Dependabot covers `cargo`, `npm` and actions, with a cooldown. A pre-1.0 framework is ignored and upgraded by hand. | M |
