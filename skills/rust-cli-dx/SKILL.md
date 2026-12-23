---
name: rust-cli-dx
description: Design the developer experience of a Rust command-line tool or of the console commands of a Laravel for Rust app - output that people and agents can read, a stable JSON envelope, fixed exit codes, error messages with a fix, config precedence, safe token storage, doctor commands, install scripts, and agent skills that ship with the tool. Use when you add or change a CLI command, its output, errors, help text, an installer, or a doctor check.
---

# Rust CLI developer experience

These rules come from two Mothtrap tools (December 2026): the client CLI (clap, cargo-dist, npm wrappers, embedded agent skills) and the console commands of the server on Laravel for Rust. Agents run these tools as often as people do. Design for both.

## 1. Output

- Choose the format from the terminal. Write JSON when stdout is not a TTY, when `--json` is set, or when an env var asks for it. Otherwise write text.
- stdout holds only the result. Messages, progress and warnings go to stderr.
- Use one envelope for every command, on the client and the server:

```json
{
  "ok": false,
  "command": "issues list",
  "schema": 1,
  "data": {},
  "errors": [
    { "code": "no_credentials", "message": "No API token for this URL.", "fix": "Set APP_TOKEN or run the login command.", "next": "tool auth login" }
  ]
}
```

- `ok` is true only when `errors` is empty. A batch with some failures returns the data of the items that worked, plus one error for each failure.
- Keep the key order stable. If you use `serde_json` with `preserve_order`, turn the feature on in the workspace, so that every crate gets it. The key order of Mothtrap depended on a feature that only one crate turned on.
- Apply `--fields a,b` the same way in every read command.
- Put text that end users wrote (error messages, comments) under a dedicated key with a notice that it is untrusted. In text mode, put marker lines around it. This protects agents from prompt injection.
- Write stdout and stderr from one module. Ignore a broken pipe. Turn on clippy `print_stdout` and `print_stderr` for all other modules.

## 2. Exit codes

- Give exit codes fixed ranges, and never change the meaning of a code after the first release. Example: 0 to 3 general, 10 to 15 auth, 20 to 23 input, 30 to 33 server or network, 40 local files.
- Pin the table with a unit test.
- Reserve unused numbers. Do not reuse a number for a new meaning.
- Give each code a machine `code` string and a short action for agents, and publish the table in the README.
- Return `ExitCode` from `main`. Ban `std::process::exit` in `clippy.toml`, because it skips destructors and the log flush.

## 3. Errors

- Every error has a `message`, a `fix`, and an optional `next` (an exact command or URL).

```text
error: No API token for https://example.test.
  fix: Set APP_TOKEN, pass --token, or store a token for this URL.
  next: tool auth login
```

- Map each HTTP status to its real cause. `401`: the token was rejected. `403`: name the missing ability. `404`: say that a record of another organization also gives `404`. `413`: name the body limit of a proxy in front. `3xx`: say that the tool does not follow redirects, and to use the final `https` URL.
- Turn a `422` into one error for each field, and name the CLI flag of the field: `environment (--env): Too long.`
- Make sure that each `fix` works where it is printed. Mothtrap told agents to add `--yes`, and no command had that flag. A server `doctor` told operators to run a tool that was an MCP tool, not a command. Add a test that parses every command in help and fix text with clap.
- Refuse bad config at start, with typed parsing and a list of every problem.

## 4. Config and auth

- Resolve each setting in a fixed order, and record the source: flag, then env, then the repo file, then the user file. The first match wins. `auth status` prints the source of each value.
- Never read a secret from the repo file. Warn if the repo file has a token.
- Store tokens in the user config file with mode 600.
- A stored token goes only to the URL that it was stored for. `--url other` never gets it.
- Wrap secrets in a newtype with a redacted `Debug` and no `Display`. Print only a hint: a prefix and the last 4 characters.
- Offer three ways to log in: a device flow (RFC 8628), a token on stdin (`--with-token`), and a prompt with no echo. On `slow_down`, add 5 seconds to the poll interval. Stop at `expires_in`. Skip the browser on CI, over SSH, or with no display.
- Never prompt without a person: not when stdin is not a TTY, not when `CI=true`, not with `--no-input`. A command that needs a person exits with its own code and puts the URL or command in `next`.

## 5. HTTP client

- Build the client in one place: a `User-Agent` of `name/version`, a connect timeout (10 s) and a read timeout (60 s).
- Do not follow redirects. A redirect can drop the token or send it to another host.
- On `429`, wait for `Retry-After` and retry, at most 3 times.
- Detect version skew. The server sends its version in a header. Before a newer feature, the client checks the version and exits with a clear minimum version, not a raw `404`.
- Ban `reqwest::Client::new` and `reqwest::get` in `clippy.toml`.

## 6. Doctor commands

- One check model: an id, a status (`ok`, `warn`, `fail`, `skip`), a message and a fix. JSON: `{"checks": [...], "summary": {"ok": 0, "warn": 0, "fail": 0, "skip": 0}}`.
- A warning keeps exit 0. The first failure sets the exit code of its class.
- Chain the checks. If the server does not answer, mark the checks that need it as `skip`, with the reason. Do not cascade failures.
- Client checks: config file mode, URL, server reachable, token valid and not near expiry, abilities, server version, clock skew from the `Date` header.
- Server checks: app key, database, pending migrations, storage writable, worker and scheduler heartbeats, cache store, mail transport (say "logs only" when it does not send), owner exists, `APP_ENV`, `APP_DEBUG`, trusted proxies.
- `--fix` repairs only safe things, for example a missing folder. Mask tokens in the output.
- Before a breaking release, add a temporary check that predicts the break (for example, which clients still use the old protocol). Put "run `doctor --json`" in the upgrade steps.

## 7. Console commands in Laravel for Rust

- A command is a `#[command("name")]` function. Its arguments parse with clap. Read `console.md` of the installed version.
- A command file needs a `mod` line, or the command does not exist.
- Some commands must never run in production: a reset, a seed, an e2e helper. Guard each one with an env flag and with the database name from the real connection, not from a fallback variable.
- Two binaries can have the same name (a server and a client). A server command typed on the client is then a usage error that prints the right command to run.

## 8. Install scripts and shipped skills

Read [references/install-and-skills.md](references/install-and-skills.md) when you write an installer or ship agent skills with the tool.
