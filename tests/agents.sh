#!/usr/bin/env bash
set -euo pipefail

launcher_a=$1
launcher_b=$2
plain_launcher=$3
source_a=$4
source_b=$5

root="${TMPDIR:-/tmp}/dsh-agents-check"
rm -rf "$root"
mkdir -p "$root/home"

export HOME="$root/home"

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

assert_link() {
  local label=$1 target=$2 expected=$3

  [[ -L $target ]] || fail "$label: expected a symlink at $target"
  [[ $(readlink "$target") == "$expected" ]] \
    || fail "$label: expected $expected, got $(readlink "$target")"
}

assert_same() {
  local label=$1 expected=$2 actual=$3

  cmp -s "$expected" "$actual" || fail "$label: $actual differs from $expected"
}

export DSH_HOME="$root/managed"

"$launcher_a" web >/dev/null
assert_link "a managed AGENTS.md is a symlink" "$DSH_HOME/AGENTS.md" "$source_a"
assert_same "a managed AGENTS.md has the source content" "$source_a" "$DSH_HOME/AGENTS.md"
[[ $(cat "$DSH_HOME/.mkdsh-nix-agents-stamp") == "$source_a" ]] \
  || fail "the stamp records the source"

"$launcher_a" web >/dev/null
assert_link "a repeated launch keeps the symlink" "$DSH_HOME/AGENTS.md" "$source_a"

"$launcher_b" web >/dev/null
assert_link "another agentsMd replaces the symlink" "$DSH_HOME/AGENTS.md" "$source_b"
assert_same "another agentsMd replaces the content" "$source_b" "$DSH_HOME/AGENTS.md"

rm "$DSH_HOME/AGENTS.md"
"$launcher_b" web >/dev/null
assert_link "a missing managed AGENTS.md is recreated" "$DSH_HOME/AGENTS.md" "$source_b"

export DSH_HOME="$root/unmanaged"
mkdir -p "$DSH_HOME"
printf 'mine\n' > "$DSH_HOME/AGENTS.md"
if "$launcher_a" web > "$root/unmanaged.out" 2> "$root/unmanaged.err"; then
  fail "an unmanaged AGENTS.md fails the launch"
fi
[[ $(cat "$DSH_HOME/AGENTS.md") == "mine" ]] || fail "an unmanaged AGENTS.md is left alone"
grep -q 'already exists and is not managed' "$root/unmanaged.err" \
  || fail "the error names the unmanaged file"
[[ ! -e $DSH_HOME/.mkdsh-nix-agents-stamp ]] || fail "a failed launch writes no stamp"

export DSH_HOME="$root/unmanaged-link"
mkdir -p "$DSH_HOME"
ln -s "$source_a" "$DSH_HOME/AGENTS.md"
if "$launcher_a" web >/dev/null 2>&1; then
  fail "an unmanaged AGENTS.md symlink fails the launch"
fi

export DSH_HOME="$root/broken-link"
mkdir -p "$DSH_HOME"
ln -s "$root/does-not-exist" "$DSH_HOME/AGENTS.md"
if "$launcher_a" web >/dev/null 2>&1; then
  fail "a broken AGENTS.md symlink fails the launch"
fi

export DSH_HOME="$root/replaced"
"$launcher_a" web >/dev/null
rm "$DSH_HOME/AGENTS.md"
printf 'replaced\n' > "$DSH_HOME/AGENTS.md"
if "$launcher_a" web >/dev/null 2>&1; then
  fail "a replaced managed AGENTS.md fails the launch"
fi
[[ $(cat "$DSH_HOME/AGENTS.md") == "replaced" ]] || fail "a replaced managed AGENTS.md is left alone"

rm "$DSH_HOME/AGENTS.md"
ln -s "$source_b" "$DSH_HOME/AGENTS.md"
if "$launcher_a" web >/dev/null 2>&1; then
  fail "a managed AGENTS.md symlink to another source fails the launch"
fi

export DSH_HOME="$root/home-is-a-file"
printf 'not a directory\n' > "$DSH_HOME"
if "$launcher_a" web >/dev/null 2>&1; then
  fail "a DSH_HOME that is a file fails the launch"
fi

export DSH_HOME="$root/plain"
"$plain_launcher" web >/dev/null
[[ ! -e $DSH_HOME/AGENTS.md ]] || fail "a launcher without agentsMd creates no AGENTS.md"
[[ ! -e $DSH_HOME/.mkdsh-nix-agents-stamp ]] || fail "a launcher without agentsMd creates no stamp"
