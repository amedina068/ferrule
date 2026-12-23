# Releases

These steps come from two release pipelines. One releases a Rust CLI with cargo-dist, crates.io and npm wrapper packages. The other releases the Docker images of a Laravel for Rust server.

## Versions, tags and notes

- Follow semver. Before 1.0, a minor version can break things. Say so in the notes.
- Keep `CHANGELOG.md` in the Keep a Changelog format, with an `[Unreleased]` section. Each version says: migrations, new variables, and whether a downgrade is safe.
- Keep `docs/UPGRADING.md` with a note for each version pair: back up first, and a CAUTION before each breaking step.
- Make a pre-release (`v0.1.0-beta.1`) first to test the pipeline.
- Use annotated tags: `git tag -a v0.4.0 -m "v0.4.0"`. Protect `v*` tags with a ruleset.
- If the release fails before the GitHub release exists, delete the tag and push it again.
- The version-bump pull request also updates every file that carries the version (skill markers, docs).

## Release gates

- The tag matches `^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$`.
- The tag version equals the version in `Cargo.toml`.
- The tagged commit is on `main`: `git merge-base --is-ancestor "$SHA" origin/main`.
- `cargo audit` passes in the release workflow (`needs: audit`).
- On each pull request, dry-run the release: `dist build --artifacts=local --target=<one target>`, `cargo package --list` and `cargo publish --dry-run --locked`. They catch a file that the `include` list leaves out.

## cargo-dist

The config that worked (`dist-workspace.toml`):

```toml
[workspace]
members = ["cargo:."]

[dist]
cargo-dist-version = "0.34.0"
ci = "github"
installers = ["shell", "powershell"]
targets = ["aarch64-apple-darwin", "aarch64-unknown-linux-musl", "x86_64-apple-darwin",
  "x86_64-unknown-linux-musl", "x86_64-pc-windows-msvc"]
install-path = "CARGO_HOME"
github-attestations = true
cargo-auditable = true
pr-run-mode = "plan"
precise-builds = true
install-updater = false
post-announce-jobs = ["./publish"]

[dist.github-custom-job-permissions]
"publish" = { contents = "read", id-token = "write" }
```

- Build static musl binaries for Linux, with rustls (ring). Then no system OpenSSL is needed, and the npm Linux packages need no `libc` field.
- Pin the action SHAs that dist writes with `[dist.github-action-commits]`.
- Add `[package.metadata.binstall]` that points at the dist archives, for `cargo binstall`.
- Users verify a download with `gh attestation verify <file> --repo <owner>/<repo>` and `cargo audit bin <binary>`.

## Publish to crates.io and npm

- Use trusted publishing (OIDC) on both registries. Keep no registry token in the repo.
- The trusted publisher names the caller workflow (`release.yml`), not the called workflow.
- Publish the first version by hand. A registry accepts a trusted publisher only for a package that exists. npm trusted publishing needs npm 11.5.1 or later.
- A repo variable gates each registry job, so the pack steps can run before publishing is on.
- Make each publish step safe to run again: skip a version that the registry already has.

## npm wrapper for a Rust binary

- One main package with a small launcher. Its `optionalDependencies` name one package for each platform, each with `os` and `cpu`. No install scripts.
- Build the platform packages from the release archives after `sha256sum --check`.
- Publish the platform packages first, then the main package.
- A pre-release gets the dist-tag `next`.
- The launcher keeps the exit code and the signal of the binary. If the platform package is missing, it tells the user not to install with `--omit=optional`.
- Use a scoped package name if your npm token covers only the scope.

## Docker images

- Tag with semver patterns and `latest=auto`, so that a pre-release does not move `latest`, `0.4` or `0`.
- Run `cargo audit` before the image publish.
- Test the upgrade from each earlier release on the same volume before you publish.
