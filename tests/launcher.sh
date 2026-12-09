#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

launcher=$1
custom_port_launcher=$2
zero_port_launcher=$3
max_port_launcher=$4
branch_launcher=$5
upgrade_launcher_a=$6
upgrade_launcher_b=$7
upgrade_store_a=$8
upgrade_store_b=$9
bundled_launcher=${10}
empty_profiles_launcher=${11}
profile_port_launcher=${12}

root="${TMPDIR:-/tmp}/dsh-launcher-check"
rm -rf "$root"
mkdir -p "$root"

export DSH_HOME="$root/dsh"
export FAKE_DSH_PRINT_ARGS=1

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

assert_file() {
  local name=$1
  local path=$2

  if [[ ! -f $path ]]; then
    printf '%s: expected file [%s]\n' "$name" "$path" >&2
    exit 1
  fi
}

assert_absent() {
  local name=$1
  local path=$2

  if [[ -e $path ]]; then
    printf '%s: expected [%s] to be absent\n' "$name" "$path" >&2
    exit 1
  fi
}

assert_symlink() {
  local name=$1
  local path=$2

  if [[ ! -L $path ]]; then
    printf '%s: expected symlink [%s]\n' "$name" "$path" >&2
    exit 1
  fi
}

assert_same() {
  local name=$1
  local expected=$2
  local actual=$3

  if ! cmp -s "$expected" "$actual"; then
    printf '%s: [%s] differs from [%s]\n' "$name" "$actual" "$expected" >&2
    exit 1
  fi
}

assert_text() {
  local name=$1
  local expected=$2
  local path=$3

  local actual
  actual=$(cat "$path")

  if [[ $actual != "$expected" ]]; then
    printf '%s: expected [%s], got [%s]\n' "$name" "$expected" "$actual" >&2
    exit 1
  fi
}

assert_link_target() {
  local name=$1
  local path=$2
  local expected=$3

  local actual
  actual=$(readlink "$path")

  if [[ $actual != "$expected" ]]; then
    printf '%s: expected [%s], got [%s]\n' "$name" "$expected" "$actual" >&2
    exit 1
  fi
}

assert_contains_line() {
  local name=$1
  local line=$2

  if ! grep -qxF -- "$line"; then
    printf '%s: missing [%s]\n' "$name" "$line" >&2
    exit 1
  fi
}

assert_args "a managed web profile receives no port by default" $'web' "$launcher" web
assert_args "an explicit --port disables the default web port" $'web\n--port\n9000' "$launcher" web --port 9000
assert_args "an explicit --port= disables the default web port" $'web\n--port=9000' "$launcher" web --port=9000
assert_args "a managed web profile forwards other flags without a port" $'web\n--host\n127.0.0.1' "$launcher" web --host 127.0.0.1
assert_args "a managed web profile forwards --patch without a port" $'web\n--patch\nuser.yml' "$launcher" web --patch user.yml
assert_args "webPort 3000 is forwarded as --port 3000" $'web\n--port\n3000' "$custom_port_launcher" web
assert_args "webPort 0 is forwarded as --port 0" $'web\n--port\n0' "$zero_port_launcher" web
assert_args "webPort 65535 is forwarded as --port 65535" $'web\n--port\n65535' "$max_port_launcher" web
assert_args "--profile web receives no port by default" $'--profile\nweb' "$launcher" --profile web
assert_args "--profile=web receives no port by default" $'--profile=web' "$launcher" --profile=web

assert_args "a web profile inherits webPort" $'inherited\n--port\n8080' "$profile_port_launcher" inherited
assert_args "a profile port overrides webPort" $'overridden\n--port\n9000' "$profile_port_launcher" overridden
assert_args "a profile port of null omits --port" $'unported' "$profile_port_launcher" unported
assert_args "a profile port of 0 is forwarded" $'zero\n--port\n0' "$profile_port_launcher" zero
assert_args "a profile port of 65535 is forwarded" $'max\n--port\n65535' "$profile_port_launcher" max
assert_args "an explicit --port overrides a profile port" $'overridden\n--port\n1234' "$profile_port_launcher" overridden --port 1234
assert_args "a profile port is omitted for --dump-config" $'overridden\n--dump-config' "$profile_port_launcher" overridden --dump-config

assert_args "a managed headless profile does not receive --port" $'headless' "$branch_launcher" headless
assert_args "a profile with from web receives --port" $'custom\n--port\n8080' "$branch_launcher" custom
assert_args "a profile with from headless does not receive --port" $'extra' "$branch_launcher" extra
assert_args "--profile custom applies --port to a from web profile" $'--profile\ncustom\n--port\n8080' "$branch_launcher" --profile custom
assert_args "--profile=extra applies no port to a from headless profile" $'--profile=extra' "$branch_launcher" --profile=extra
assert_args "a -- separator keeps a later --port positional" $'web\n--port\n8080\n--\n--port\n1234' "$branch_launcher" web -- --port 1234
assert_args "a --dump after -- does not suppress the port" $'web\n--port\n8080\n--\n--dump-config' "$branch_launcher" web -- --dump-config
assert_args "an explicit --port before -- suppresses the default" $'web\n--port\n9000\n--\nx' "$branch_launcher" web --port 9000 -- x
assert_args "a managed custom profile omits the default port for --dump-config" $'custom\n--dump-config' "$branch_launcher" custom --dump-config
assert_args "an empty profiles attribute set passes every profile through" $'web' "$empty_profiles_launcher" web

assert_args "a managed web profile omits the default port for --dump-config" $'web\n--dump-config' "$launcher" web --dump-config
assert_args "a managed web profile omits the default port for --dump-default-config" $'web\n--dump-default-config' "$launcher" web --dump-default-config
assert_args "a managed web profile omits the default port for --dump-config-schema" $'web\n--dump-config-schema' "$launcher" web --dump-config-schema

assert_args "the plugin command is passed through for a managed profile" $'plugin\n--profile\nweb\nadd\nx' "$launcher" plugin --profile web add x
assert_args "an unknown profile is passed through" $'headless\nrun the tests' "$launcher" headless "run the tests"
assert_args "no arguments are passed through" '' "$launcher"
assert_args "the help flag is passed through" $'--help' "$launcher" --help
assert_args "the short help flag is passed through" $'-h' "$launcher" -h
assert_args "the version flag is passed through" $'--version' "$launcher" --version
assert_args "the short version flag is passed through" $'-V' "$launcher" -V
assert_args "--profile without a value is passed through" $'--profile' "$launcher" --profile
assert_args "--profile= without a value is passed through" $'--profile=' "$launcher" --profile=
assert_args "a global flag before the profile is passed through" $'--host\n127.0.0.1\nweb' "$launcher" --host 127.0.0.1 web
assert_args "--dump-default-config as the first argument is passed through" $'--dump-default-config' "$launcher" --dump-default-config

assert_file "a managed web profile materializes package.json" "$DSH_HOME/profiles/web/package.json"
assert_symlink "a managed web profile materializes node_modules" "$DSH_HOME/profiles/web/node_modules"
assert_file "a managed web profile materializes cordis.patch.yml" "$DSH_HOME/profiles/web/cordis.patch.yml"

user_patch="$root/user-patch.yml"
printf '%s\n' '- id: user-row' '  disabled: true' > "$user_patch"
cp "$user_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"
"$launcher" web >/dev/null
assert_same "a managed web profile keeps a user cordis.patch.yml" "$user_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"

default_home="$root/home-without-dsh-home"
mkdir -p "$default_home"
env -u DSH_HOME HOME="$default_home" "$launcher" web > "$root/default-home.out"
printf '%s\n' 'web' > "$root/default-home.expected"
assert_same "an unset DSH_HOME runs from HOME/.dsh" "$root/default-home.expected" "$root/default-home.out"
assert_file "an unset DSH_HOME materializes package.json under HOME/.dsh" "$default_home/.dsh/profiles/web/package.json"
assert_symlink "an unset DSH_HOME materializes node_modules under HOME/.dsh" "$default_home/.dsh/profiles/web/node_modules"

blocked_home="$root/blocked-home"
printf '%s\n' 'not a directory' > "$blocked_home"
if DSH_HOME="$blocked_home" "$launcher" web > "$root/materialize-failure.out" 2> "$root/materialize-failure.err"; then
  printf 'a materialize failure exits with status 1: expected a non-zero exit status\n' >&2
  exit 1
fi
assert_contains_line "a materialize failure reports the profile" 'dsh: failed to materialize profile web' < "$root/materialize-failure.err"

export DSH_HOME="$root/takeover"
rm -rf "$DSH_HOME"
mkdir -p "$DSH_HOME/profiles/web"
takeover_patch="$root/takeover-patch.yml"
takeover_compat="$root/takeover-compatibility.json"
printf '%s\n' '- id: existing' > "$takeover_patch"
printf '%s\n' '{"dshVersion":"0.1.0"}' > "$takeover_compat"
cp "$takeover_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"
cp "$takeover_compat" "$DSH_HOME/profiles/web/compatibility.json"
"$launcher" web >/dev/null
assert_same "a takeover keeps cordis.patch.yml" "$takeover_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"
assert_same "a takeover keeps compatibility.json" "$takeover_compat" "$DSH_HOME/profiles/web/compatibility.json"
backups=("$DSH_HOME/profiles"/web.mkdsh-nix-backup-*)
if [[ ${#backups[@]} -ne 1 ]]; then
  printf 'a takeover creates one backup: expected 1, got %s\n' "${#backups[@]}" >&2
  exit 1
fi
assert_same "a takeover backup keeps cordis.patch.yml" "$takeover_patch" "${backups[0]}/cordis.patch.yml"
assert_same "a takeover backup keeps compatibility.json" "$takeover_compat" "${backups[0]}/compatibility.json"

export DSH_HOME="$root/upgrade"
rm -rf "$DSH_HOME"
"$upgrade_launcher_a" web >/dev/null
assert_text "launcher A stamps its store" "$upgrade_store_a" "$DSH_HOME/profiles/web/.mkdsh-nix-stamp"
assert_link_target "launcher A links node_modules to its store" "$DSH_HOME/profiles/web/node_modules" "$upgrade_store_a/node_modules"

upgrade_patch="$root/upgrade-patch.yml"
printf '%s\n' '- id: upgrade-row' > "$upgrade_patch"
cp "$upgrade_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"
printf '%s\n' 'stale generated config' > "$DSH_HOME/profiles/web/cordis.yml"
"$upgrade_launcher_b" web >/dev/null
assert_same "an upgrade keeps the user cordis.patch.yml" "$upgrade_patch" "$DSH_HOME/profiles/web/cordis.patch.yml"
assert_absent "an upgrade removes a stale generated cordis.yml" "$DSH_HOME/profiles/web/cordis.yml"
assert_text "an upgrade rewrites the stamp to the new store" "$upgrade_store_b" "$DSH_HOME/profiles/web/.mkdsh-nix-stamp"
assert_link_target "an upgrade links node_modules to the new store" "$DSH_HOME/profiles/web/node_modules" "$upgrade_store_b/node_modules"
backups=("$DSH_HOME/profiles"/web.mkdsh-nix-backup-*)
if [[ ${#backups[@]} -ne 0 ]]; then
  printf 'an upgrade does not create a backup: expected 0, got %s\n' "${#backups[@]}" >&2
  exit 1
fi

export DSH_HOME="$root/bundled"
rm -rf "$DSH_HOME"
dump=$(env -u FAKE_DSH_PRINT_ARGS "$bundled_launcher" --profile bundled --dump-config)
web_app_count=$(printf '%s\n' "$dump" | grep -cxF -- '# == @deepseek-ai/dsh-web-app' || true)
if [[ $web_app_count -ne 1 ]]; then
  printf 'a bundled profile lists an existing bundle once: expected 1, got %s\n' "$web_app_count" >&2
  exit 1
fi
printf '%s\n' "$dump" | assert_contains_line "a bundled profile lists an appended bundle" '# == @deepseek-ai/dsh-headless'
printf '%s\n' "$dump" | assert_contains_line "a bundled profile lists its base bundle" '# == @deepseek-ai/dsh-base'
assert_file "a bundled profile materializes package.json" "$DSH_HOME/profiles/bundled/package.json"
