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

assert_link_target() {
  local label=$1
  local path=$2
  local expected=$3

  local target
  target=$(readlink "$path")
  if [[ $target != "$expected" ]]; then
    printf '%s: expected target [%s], got [%s]\n' "$label" "$expected" "$target" >&2
    exit 1
  fi
}

assert_resolves() {
  local label=$1
  local path=$2

  if [[ ! -e $path ]]; then
    printf '%s: expected [%s] to resolve\n' "$label" "$path" >&2
    exit 1
  fi
}

relocation_root="$root/relocation"
relocation_home="$relocation_root/build/nix-1000-debug/dsh"
plugin_source="$relocation_root/plugins/plugin"
mkdir -p "$relocation_home/profiles/web" "$plugin_source" "$relocation_root/bin"
printf '%s\n' '{"name":"@fixture/plugin","version":"0.0.0"}' > "$plugin_source/package.json"

{
  printf '#!%s\n' "$bash"
  cat <<'EOF'
profile="$DSH_HOME/profiles/web"
if [[ ! -f $profile/package.json ]]; then
  printf '%s\n' '{"name":"dsh-profile-web","private":true,"dependencies":{}}' > "$profile/package.json"
fi
for argument in "$@"; do
  case "$argument" in
    link:*)
      source="${argument#link:}"
      destination="$profile/node_modules/@fixture/plugin"
      mkdir -p "$(dirname "$destination")" "$profile/node_modules/.pnpm/marker"
      ln -sfn "$(realpath --relative-to="$(dirname "$destination")" "$source")" "$destination"
      ln -sfn ../.pnpm/marker "$profile/node_modules/@fixture/internal"
      ;;
  esac
done
EOF
} > "$relocation_root/bin/dsh"
chmod +x "$relocation_root/bin/dsh"

DSH_HOME="$relocation_home" \
  PROFILE_NAME=web \
  PROFILE_FROM=web \
  PROFILE_BUNDLES='[]' \
  PROFILE_PLUGINS="[\"$plugin_source\"]" \
  PROFILE_SKILLS_BUNDLE='' \
  PATH="$relocation_root/bin:$PATH" \
  "$node" "$install_profile"

link="$relocation_home/profiles/web/node_modules/@fixture/plugin"
assert_link_target "a plugin link outside the profile becomes absolute" "$link" "$plugin_source"
assert_resolves "a plugin link outside the profile resolves" "$link"

relocated="$relocation_root/out/profile"
mkdir -p "$relocated"
cp -a "$relocation_home/profiles/web/." "$relocated/"
assert_resolves "a relocated profile keeps a plugin link" "$relocated/node_modules/@fixture/plugin"
assert_link_target "a link inside the profile stays relative" \
  "$relocated/node_modules/@fixture/internal" '../.pnpm/marker'
assert_resolves "a relocated profile keeps an internal link" "$relocated/node_modules/@fixture/internal"
