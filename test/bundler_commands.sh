#!/bin/sh
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
tmp=$(cd "$tmp" && pwd -P)
trap 'rm -rf "$tmp"' EXIT
cd "$root"
version=$(cat VERSION)
mkdir -p "$tmp/project/vendor/cache" "$tmp/user-bin"
gem build git-hooks-ext-rb.gemspec --output "$tmp/project/vendor/cache/git-hooks-ext-rb-$version.gem"
cd "$tmp/project"
printf 'source "https://rubygems.org"\ngem "git-hooks-ext-rb", "%s"\n' "$version" >Gemfile
bundle config set --local path vendor/bundle
bundle install --local
BUNDLE_BIN="$tmp/user-bin" bundle binstubs git-hooks-ext-rb
export PATH="$tmp/user-bin:$PATH"
git init -q "$tmp/other"
cd "$tmp/other"
unset BUNDLE_GEMFILE
for cmd in git-hooks-ext ghe; do
  test "$(command -v "$cmd")" = "$tmp/user-bin/$cmd"
  test "$("$cmd" --version)" = "git-hooks-ext $version"
  "$cmd" worktree list >actual
  git worktree list >expected
  diff expected actual
done
