# Lint, Clippy, deny and profile settings

These settings come from the Mothtrap review (Rust 1.99 MSRV, edition 2024). Clippy with every candidate lint gave 3,375 warnings. The "turn on now" set below gave 227, and most were fixed with `cargo clippy --fix`. Measure the hit count on your code before you turn on a lint.

## Root `Cargo.toml`

```toml
[workspace.package]
edition = "2024"
rust-version = "1.99"
license = "MIT"
publish = false

[workspace.lints.rust]
unsafe_code = "forbid"           # use "deny" until no test needs unsafe
unsafe_op_in_unsafe_fn = "deny"
non_ascii_idents = "deny"
unused_qualifications = "warn"
redundant_imports = "warn"
redundant_lifetimes = "warn"
unused_lifetimes = "warn"
trivial_numeric_casts = "warn"

[workspace.lints.clippy]
correctness = { level = "deny", priority = -1 }
suspicious  = { level = "warn", priority = -1 }
style       = { level = "warn", priority = -1 }
complexity  = { level = "warn", priority = -1 }
perf        = { level = "warn", priority = -1 }
pedantic    = { level = "warn", priority = -1 }
# Pedantic lints with too many false positives:
must_use_candidate = "allow"
missing_errors_doc = "allow"
missing_panics_doc = "allow"
similar_names = "allow"
too_many_lines = "allow"
# Nursery lints with a good signal:
redundant_clone = "warn"
needless_collect = "warn"
or_fun_call = "warn"
significant_drop_in_scrutinee = "warn"
# Restriction lints:
dbg_macro = "deny"
todo = "deny"
unimplemented = "deny"
unwrap_used = "warn"
panic = "warn"
print_stdout = "warn"
print_stderr = "warn"
exit = "warn"
get_unwrap = "warn"
let_underscore_future = "warn"
allow_attributes = "warn"
allow_attributes_without_reason = "warn"
clone_on_ref_ptr = "warn"
str_to_string = "warn"
infinite_loop = "warn"
iter_over_hash_type = "warn"
undocumented_unsafe_blocks = "deny"
multiple_unsafe_ops_per_block = "deny"
wildcard_dependencies = "warn"

[lints]
workspace = true
```

A member crate sets `[lints] workspace = true` and nothing else in that table. Put extra lints for one crate as inner attributes in its `lib.rs`, for example `#![warn(clippy::indexing_slicing, clippy::expect_used)]` in a parser crate.

**Turn on later, one PR each, with a review of each site:** `let_underscore_must_use`, `let_underscore_drop`, `map_err_ignore`, `string_slice`, `indexing_slicing` (module level), `arithmetic_side_effects` (module level), the `cast_*` lints, `missing_debug_implementations`.

**Never turn on:**

- `tests_outside_test_module`: 1,318 false positives for integration tests in `tests/`.
- `expect_used` for the whole app: a reasoned `expect` is the right tool for an invariant.
- `wildcard_enum_match_arm`: use it only as a review aid.

## `clippy.toml`

```toml
# The MSRV comes from rust-version in Cargo.toml. Do not set msrv here.
allow-unwrap-in-tests = true
allow-expect-in-tests = true
allow-panic-in-tests = true
allow-indexing-slicing-in-tests = true
allow-print-in-tests = true

await-holding-invalid-types = [
  { path = "tracing::span::Entered", reason = "Use Future::instrument." },
  { path = "tracing::span::EnteredSpan", reason = "Use Future::instrument." },
]

disallowed-methods = [
  { path = "std::thread::sleep", reason = "Blocks a Tokio worker. Use tokio::time::sleep." },
  { path = "tokio::task::block_in_place", reason = "Stalls the worker. Use spawn_blocking." },
  { path = "tokio::sync::mpsc::unbounded_channel", reason = "No backpressure. Use a bounded channel." },
  { path = "std::process::exit", reason = "Skips destructors and the log flush. Return ExitCode from main." },
  { path = "reqwest::Client::new", reason = "No timeout. Build the client with timeouts." },
  { path = "reqwest::get", reason = "No timeout and no SSRF checks." },
  { path = "std::env::set_var", reason = "Unsafe in edition 2024." },
  { path = "std::env::remove_var", reason = "Unsafe in edition 2024." },
]
```

After a trial run, also ban `std::env::var` outside the config module. Put `#![expect(clippy::disallowed_methods, reason = "...")]` in that module.

## `deny.toml`

```toml
[licenses]
version = 2
confidence-threshold = 0.93
allow = ["MIT", "Apache-2.0", "Apache-2.0 WITH LLVM-exception", "BSD-2-Clause", "BSD-3-Clause",
  "ISC", "Zlib", "0BSD", "Unicode-3.0", "CDLA-Permissive-2.0", "BSL-1.0", "Unlicense"]

[bans]
multiple-versions = "warn"
wildcards = "deny"
allow-wildcard-paths = true
deny = [
  { crate = "openssl", reason = "rustls only" },
  { crate = "openssl-sys", reason = "rustls only" },
  { crate = "native-tls", reason = "rustls only" },
]

[sources]
unknown-registry = "deny"
unknown-git = "deny"
allow-registry = ["https://github.com/rust-lang/crates.io-index"]
```

CI runs `cargo deny --locked check licenses bans sources`. Keep `cargo audit --deny warnings` for advisories.

## `[profile.release]`

```toml
[profile.release]
lto = "thin"
codegen-units = 1
debug = "line-tables-only"
strip = "debuginfo"      # not "symbols": a backtrace then keeps function names
panic = "unwind"         # one bad request must not stop the server
overflow-checks = true   # measure the cost on a hot path first
```

Mothtrap used `strip = "symbols"` first. Its backtraces had no function names, which is bad for an error tracker.

## `.config/nextest.toml`

```toml
[profile.default]
slow-timeout = { period = "30s", terminate-after = 4 }

[profile.ci]
fail-fast = false
test-threads = 4
retries = 1              # a test that passes on the retry shows as FLAKY
slow-timeout = { period = "60s", terminate-after = 5 }

[profile.ci.junit]
path = "junit.xml"
```

## `.cargo/config.toml`

- With Cargo 1.100 or later, add a dependency cooldown: `[registry] global-min-publish-age = "7 days"`. Cargo 1.99 only warns about this key.
- Do not set `build.warnings = "deny"` there. Keep `-D warnings` in CI, so that a new toolchain does not break local builds.
