#!/bin/sh
set -eu
root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$root"
gem build git-hooks-ext-rb.gemspec --output "$tmp/helper.gem"
export GEM_HOME="$tmp/gems" GEM_PATH="$tmp/gems" PATH="$tmp/gems/bin:$PATH"
gem install --local --no-document "$tmp/helper.gem"
test "$(git-hooks-ext --version)" = "git-hooks-ext $(cat VERSION)"
test "$(ghe --version)" = "$(git-hooks-ext --version)"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_COMMON_DIR
git init -q "$tmp/repo"
cd "$tmp/repo"
git -c user.email=test@example.com -c user.name=test commit -qm initial --allow-empty
git-hooks-ext install
mkdir -p .git/hooks
cat >.git/hooks/branch-created <<'HOOK'
#!/bin/sh
printf '%s\n' "$1" >>events
HOOK
chmod +x .git/hooks/branch-created
git branch installed
git-hooks-ext uninstall
git branch removed
test "$(cat events)" = installed
