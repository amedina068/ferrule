# ferrule

Agent skills for building apps with [Laravel for Rust](https://laravel.com/rust/docs), the Laravel framework written in Rust on Axum and Tokio.

Laravel for Rust is beta software (0.x). Agents guess its APIs from Laravel PHP, and they get them wrong. These skills give an agent the rules and the pitfalls that a real port found, so that it writes correct, safe code the first time.

## Where the lessons come from

Every rule comes from [Mothtrap](https://github.com/amedina068/mothtrap), a self-hosted error tracker. It was ported from Laravel PHP to Laravel for Rust in December 2026. The port went through:

- a production Rust checklist and eight slice reviews of the code,
- two security reviews,
- a black-box QA council of seven personas and two dogfood runs,
- more than 100 fix commits.

Each rule names the bug that it prevents. The framework APIs in the skills were checked against the framework docs of version 0.3.0.

## Skills

| Skill | Use it when |
|---|---|
| [`laravel-rust`](skills/laravel-rust/SKILL.md) | You build or change a Laravel for Rust app: handlers, validation, models, migrations, auth, jobs, Inertia, tests, config. This is the entry skill. |
| [`rust-review`](skills/rust-review/SKILL.md) | You review Rust code, or set up lints, `clippy.toml` and `deny.toml`. |
| [`harden-rust-service`](skills/harden-rust-service/SKILL.md) | You add auth, tokens, webhooks or public endpoints, or you do a security review before a release. |
| [`schema-change`](skills/schema-change/SKILL.md) | You write a migration that runs on live production data. |
| [`ci-gates`](skills/ci-gates/SKILL.md) | You write CI workflows, a Dockerfile, or a release process with cargo-dist, crates.io and npm. |
| [`inertia-dashboard-ux`](skills/inertia-dashboard-ux/SKILL.md) | You build a dashboard page with Inertia, React, Tailwind and shadcn/ui. |
| [`rust-cli-dx`](skills/rust-cli-dx/SKILL.md) | You design a CLI command, its output, its errors, a `doctor` command, or an installer. |

New Laravel for Rust apps ship eight starter skills in `.agents/skills/`. They teach the basic API. ferrule adds the field lessons, the security rules, and the review, CI, UX and DX skills that the starter skills do not have.

## Install

Clone the repo, then run the installer:

```sh
git clone https://github.com/amedina068/ferrule.git ~/Projects/ferrule
cd ~/Projects/ferrule
./install.sh --dry-run
./install.sh
```

The installer puts each skill into the skills folder of every agent config that it finds:

- `$CLAUDE_CONFIG_DIR`, if it is set
- `~/.claude`
- each `~/.claude-*` folder that has `settings.json` or `.claude.json`
- `~/.codex/skills` and `~/.agents/skills`, if `~/.codex` or `~/.agents` exists

Options:

| Option | Effect |
|---|---|
| `--dry-run` | Print what the installer will do. Change nothing. |
| `--copy` | Copy the skills. The default is a symlink to the clone. |
| `--help` | Print the usage. |

The installer never changes a folder with the same name that ferrule did not install. It prints a `skip` line for it.

To update, run `git pull` in the clone. Symlinked installs then have the new text at once. If you used `--copy`, run `./install.sh --copy` again.

To install into one project only, copy or link a skill folder into the `.claude/skills/` or `.agents/skills/` folder of that project.

## Check the skills

```sh
scripts/check-skills.sh
```

The script checks the frontmatter, the size of each `SKILL.md`, the relative links, the banned modal verbs of Simple English, and text that looks like a secret. CI runs it with `shellcheck` on each push.

## Rules for changes

- Write in Simple English (ASD-STE100, pragmatic mode): short sentences, active voice, `can`, `will` and `must`, one word for one meaning.
- Check every framework API against the docs of the installed `laravel-rust` version. Never guess an API from Laravel PHP.
- Give each rule its evidence: the bug, the review finding or the commit that showed it.
- Keep each `SKILL.md` under 500 lines. Move long detail to `references/`.
- Never put secrets, tokens, emails, host names or customer data in the repo.

## Future work

- An `npx` installer, so that a machine with no clone can install the skills.
- An MCP server that serves the skills and searches the framework docs of the installed version.
- Skills for broadcasting and WebSockets, mail transports, and deploys to a VPS.

## License

MIT. See [LICENSE](LICENSE).
