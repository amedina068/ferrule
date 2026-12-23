# Install scripts and agent skills that ship with a tool

## Install scripts

- Put all code in functions. Call `main "$@"` on the last line. A partial `curl | bash` download then runs nothing.
- Give the script a real `--dry-run`. A `run` function prints each command that changes the system and runs it only without `--dry-run`. A `probe` function runs read-only commands in both modes. In a dry run, a failed check is a warning, so the user sees every step.
- Test the script from your test suite against a fake `docker` (or other tool) that records each call. Make sure that `--help` and `--dry-run` make no call that changes the system. Run `shellcheck`.
- A second run is the upgrade. Replace the container, keep the volume, keep the old port, and find an old install under its old names after a rename.
- Print next steps that match the current state. A second run on an instance that already had an owner printed "create the owner".
- Give each option a flag and an env var. Document them in the install doc, not only in `--help`.
- A value from an env file wins over a computed default.
- Log to a private file: mode 600, under `$XDG_STATE_HOME/<tool>/`. Refuse a log path that is a symlink. Redact one-time tokens before they reach the log.
- On failure, print `Error:`, `Fix:` and `Log:` lines.
- Behind an existing web server, do not edit its config. Find which process holds ports 80 and 443. Bind the app to loopback on a free port. Write the proxy config to a file, and print the commands that install, test and reload it.
- Raise the proxy body limit when clients send large bodies. The nginx default of 1 MB returned `413` to the SDKs.
- Apache needs `AllowEncodedSlashes NoDecode` and `nocanon` for paths with `%2F`.
- Test the image behind real nginx, Apache and Caddy containers in CI.

## Agent skills that ship with a tool

- Generate the command reference parts of the skills from the same command registry as `--help` and `commands --json`. Commit the output. CI fails on drift.
- CI checks each skill with no network: the name format, a description of 1,024 characters or fewer, `SKILL.md` under 500 lines, relative links that resolve, every tool command in a code block parses with clap, and no token shapes.
- Embed the skills in the binary (`include_dir!`). `skills install` writes a temp file, then renames it.
- Add a marker line with the tool version and a hash of the text. Replace only a file with an intact marker. A file that a person changed is kept unless `--force` is set. `uninstall` removes only files with an intact marker.
- Set `skills/** text eol=lf` in `.gitattributes`. A CRLF checkout changes the hash.
- Put the trigger words first in the description. Write rules as commands: "Do not run auth login in CI."
- Write config for an agent with an env reference, not the token value.
- Evaluate the skills with a small LLM eval and a code grader that parses each planned command. Run it only on a label, never on fork pull requests.

## Docs that stay true

- Add drift tests: a README snippet equals the installer output, a JSON copy equals its YAML source, a generated client file equals a fresh build.
- An install doc for AI agents must have exact commands and JSON fields. Test it.
- Dogfood with fresh agents that read only the docs. Give each finding an id, docs gaps included. The next run gives each id a verdict.
