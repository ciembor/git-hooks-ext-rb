# git-hooks-ext (Ruby)

Ruby implementation of [git-hooks-ext](https://github.com/ciembor/git-hooks-ext), providing extended Git hook events via the `git-hooks-ext` command. Licensed under GPL-2.0-only; see LICENSE.

## Install

```sh
gem install git-hooks-ext-rb
cd your-repository
git-hooks-ext install
```

List events with `git-hooks-ext events`, register a command with `git-hooks-ext add <event> <name> <command> [args...]`, and inspect the configuration with `git-hooks-ext list` or `git-hooks-ext doctor`. On older Git versions installation writes a `reference-transaction` hook; on Git 2.54 and later it configures a Git hook. Run worktree operations through `git-hooks-ext worktree` to emit worktree events. See [the original documentation](ORIGINAL-README.md) for event arguments, compatibility details and examples.

Both `ghe` and `git-hooks-ext` run the same CLI. With a project-local bundle,
use `bundle exec ghe worktree list`. To expose both commands outside the
project, run the following once from the project with the installed bundle:

```sh
mkdir -p "$HOME/.local/bin"
BUNDLE_BIN="$(cd "$HOME/.local/bin" && pwd -P)" bundle binstubs git-hooks-ext-rb
```

Include `$HOME/.local/bin` in your shell's `PATH`. These launchers use the
bundle that generated them, including when you run them in another repository.
Regenerate them if you move the project.

## Development

Requires Ruby 2.6 or newer and Git. Run `rake test` to execute the ported integration suite. The suite creates temporary Git repositories.

Run `rake coverage` to measure production code in `lib/` across unit tests,
CLI invocations and hooks launched by Git. It requires 100% line, branch and
method coverage. The quality job uses MRI 3.4. Tests use Minitest 5.

Run `rake mutation` for a clean baseline followed by mutations of equality,
boundary and boolean operators. Each mutant runs in a temporary copy against
the tests that covered its source line. A surviving mutant fails the task.
See `mutation/report.json` for the operator, location and detecting test.
Use `MUTATION_JOBS` to set the number of workers (default 4).

Run `sh test/package.sh` to install the built gem into a temporary directory
and verify event delivery before and after uninstalling its bridge. The
[Git compatibility suite](test/compat/README.md) runs separately for each
Git version and ref backend.
