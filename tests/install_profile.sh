#!/usr/bin/env bash
set -euo pipefail

node=$1
install_profile=$2
bash=$3

root="${TMPDIR:-/tmp}/dsh-install-profile-check"
rm -rf "$root"
mkdir -p "$root/bin" "$root/dsh/profiles/web"

export DSH_HOME="$root/dsh"
export PROFILE_NAME=web
export PROFILE_FROM=custom
export PROFILE_BUNDLES='["@missing/bundle"]'
export PROFILE_PLUGINS='[]'
export PROFILE_SKILLS_BUNDLE=''

printf '%s\n' '{"dsh":{"profile":{"bundles":["@missing/bundle"]}}}' \
  > "$DSH_HOME/profiles/web/package.json"

{
  printf '#!%s\n' "$bash"
  cat <<'EOF'
printf '%s\n' "$*" >> "$DSH_HOME/args"
printf '%s\n' '# == @deepseek-ai/dsh-base'
EOF
} > "$root/bin/dsh"
chmod +x "$root/bin/dsh"

if PATH="$root/bin:$PATH" "$node" "$install_profile" > "$root/out" 2> "$root/err"; then
  printf 'an unloaded bundle fails the profile build: expected a non-zero exit status\n' >&2
  exit 1
fi

if ! grep -qF 'bundle(s) were not loaded: @missing/bundle' "$root/err"; then
  printf 'an unloaded bundle reports its name: expected the bundle name in stderr\n' >&2
  cat "$root/err" >&2
  exit 1
fi

if ! grep -qF -- '--from-default-profile custom' "$DSH_HOME/args"; then
  printf 'a profile with a different from uses --from-default-profile: expected the flag in the dsh call\n' >&2
  exit 1
fi
