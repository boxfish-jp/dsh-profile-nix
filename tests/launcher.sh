#!/usr/bin/env bash
set -euo pipefail

launcher=$1
custom_port_launcher=$2

export DSH_HOME="${TMPDIR:-/tmp}/dsh-launcher-home"
export FAKE_DSH_PRINT_ARGS=1
rm -rf "$DSH_HOME"

assert_args() {
  local name=$1
  local expected=$2
  shift 2

  local actual
  actual=$("$@")

  if [[ $actual != "$expected" ]]; then
    printf '%s: expected [%s], got [%s]\n' "$name" "$expected" "$actual" >&2
    exit 1
  fi
}

assert_args "web default" $'web\n--port\n8080' "$launcher" web
assert_args "web explicit --port" $'web\n--port\n9000' "$launcher" web --port 9000
assert_args "web explicit --port=9000" $'web\n--port=9000' "$launcher" web --port=9000
assert_args "web with other flags" $'web\n--host\n127.0.0.1\n--port\n8080' "$launcher" web --host 127.0.0.1
assert_args "web with user patch" $'web\n--patch\nuser.yml\n--port\n8080' "$launcher" web --patch user.yml
assert_args "configured port" $'web\n--port\n3000' "$custom_port_launcher" web
assert_args "--profile form" $'--profile\nweb\n--port\n8080' "$launcher" --profile web
assert_args "--profile= form" $'--profile=web\n--port\n8080' "$launcher" --profile=web
assert_args "dump passthrough" $'web\n--dump-config' "$launcher" web --dump-config
assert_args "plugin passthrough" $'plugin\n--profile\nweb\nadd\nx' "$launcher" plugin --profile web add x
assert_args "unknown profile passthrough" $'headless\nrun the tests' "$launcher" headless "run the tests"
assert_args "help passthrough" $'--help' "$launcher" --help

test -f "$DSH_HOME/profiles/web/package.json"
test -L "$DSH_HOME/profiles/web/node_modules"
test -f "$DSH_HOME/profiles/web/cordis.patch.yml"

printf -- '- id: user-row\n  disabled: true\n' > "$DSH_HOME/profiles/web/cordis.patch.yml"
"$launcher" web >/dev/null
grep -q 'user-row' "$DSH_HOME/profiles/web/cordis.patch.yml"

export DSH_HOME="${TMPDIR:-/tmp}/dsh-launcher-home-takeover"
rm -rf "$DSH_HOME"
mkdir -p "$DSH_HOME/profiles/web"
printf -- '- id: existing\n' > "$DSH_HOME/profiles/web/cordis.patch.yml"
"$launcher" web >/dev/null
grep -q 'existing' "$DSH_HOME/profiles/web/cordis.patch.yml"
ls "$DSH_HOME/profiles"/web.dsh-nix-backup-* >/dev/null
