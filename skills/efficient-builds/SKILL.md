---
name: efficient-builds
description: Use for local builds and test iteration in Nix flake projects or Cargo worktrees, especially when parallel agents encounter build locks, repeated shell startup, or disk pressure.
---

# Efficient builds

## Reuse an approved shell

Follow the repository's toolchain and required checks. From the project root, reuse an active development shell when the expected tools are present. For an already allowed `.envrc` using `use flake`, run `direnv exec . <command>` and check for stale fallback warnings. Verify the actual tool version if in doubt.

When direnv is blocked, missing, or using a stale fallback, use the repository's documented shell. Batch related commands in one invocation such as `nix develop -c bash -ec 'cargo check --locked && cargo test --locked'`. Leave trust settings alone. Keep the shell tied to this checkout, including its flake inputs.

## Keep Cargo outputs local

Prefer the workspace's existing target directory. Check `cargo metadata --no-deps --format-version 1` for its location. Coordinate with another build holding the lock before spending disk space on parallel compilation.

When isolation is necessary, keep a dedicated target for that worktree and pass the same `--target-dir` to each Cargo command that supports it. Preserve any target settings the project requires. Changing an exported `CARGO_TARGET_DIR` between runs can defeat sccache reuse. Do not rotate one output directory between checkouts. Cargo can reuse a different checkout's binary when source timestamps predate the artifact.

Use `sccache --show-stats` when available and inspect `debug/deps` and `debug/incremental` separately before changing cache policy. Leave global settings and other agents' artifacts intact. Clean up temporary outputs you created once their consumers have finished.

## Iterate narrowly

Run the relevant package, test file, or browser check first. Reuse an isolated demo only when it belongs to this worktree and its fixtures suit the check. Finish with the repository's required verification and report any skipped checks.
