#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

launcher_a=$1
launcher_b=$2
web_store_b=$3

root="${TMPDIR:-/tmp}/dsh-integration"
export HOME="$root/home"
export DSH_HOME="$root/dsh"
rm -rf "$root"
mkdir -p "$HOME" "$DSH_HOME"

dump_config() {
  local launcher=$1
  local profile=$2
  local output=$3
  "$launcher" "$profile" --dump-config > "$output"
}

assert_base_dump() {
  grep -qx '# == @deepseek-ai/dsh-base' "$1"
}

assert_web_dump() {
  grep -qx '# == @deepseek-ai/dsh-web-app' "$1"
  if grep -q '@deepseek-ai/dsh-headless' "$1"; then
    printf 'dsh: %s contains a headless bundle\n' "$1" >&2
    exit 1
  fi
}

assert_headless_dump() {
  grep -qx '# == @deepseek-ai/dsh-headless' "$1"
  if grep -q '@deepseek-ai/dsh-web-app' "$1"; then
    printf 'dsh: %s contains a web bundle\n' "$1" >&2
    exit 1
  fi
}

assert_skills_dump() {
  grep -qx '# == @mkdsh-nix/skills' "$1"
  grep -q 'id: skill-nix' "$1"
}

assert_bundle_dump() {
  grep -qx '# == @mkdsh-nix-fixture/bundle' "$1"
  grep -q 'id: fixture-bundle-row' "$1"
}

assert_materialized_profile() {
  local profile=$1
  test -f "$DSH_HOME/profiles/$profile/package.json"
  test -f "$DSH_HOME/profiles/$profile/cordis.patch.yml"
  test -L "$DSH_HOME/profiles/$profile/node_modules"
}

for profile in web custom headless extra; do
  dump_config "$launcher_a" "$profile" "$root/$profile.dump"
  assert_base_dump "$root/$profile.dump"
  assert_skills_dump "$root/$profile.dump"
  assert_bundle_dump "$root/$profile.dump"
  assert_materialized_profile "$profile"
done

assert_web_dump "$root/web.dump"
assert_web_dump "$root/custom.dump"
assert_headless_dump "$root/headless.dump"
assert_headless_dump "$root/extra.dump"

web_manifest="$DSH_HOME/profiles/web/package.json"
headless_manifest="$DSH_HOME/profiles/headless/package.json"

jq -e '.dependencies["@mkdsh-nix-fixture/standalone"]' "$web_manifest" >/dev/null
jq -e '.dependencies["@mkdsh-nix-fixture/bundle"]' "$web_manifest" >/dev/null
jq -e '.dependencies["@mkdsh-nix/skills"]' "$web_manifest" >/dev/null
jq -e '.dsh.profile.bundles | index("@mkdsh-nix-fixture/bundle")' "$web_manifest" >/dev/null
jq -e '.dsh.profile.bundles | index("@mkdsh-nix-fixture/standalone") == null' "$web_manifest" >/dev/null
jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-web-app")' "$web_manifest" >/dev/null
jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-headless") == null' "$web_manifest" >/dev/null

jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-headless")' "$headless_manifest" >/dev/null
jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-web-app") == null' "$headless_manifest" >/dev/null

printf '%s\n' '- id: user-row' '  disabled: true' > "$DSH_HOME/profiles/web/cordis.patch.yml"
dump_config "$launcher_b" web "$root/web-upgrade.dump"
grep -q 'id: user-row' "$DSH_HOME/profiles/web/cordis.patch.yml"
assert_web_dump "$root/web-upgrade.dump"
assert_skills_dump "$root/web-upgrade.dump"
test "$(readlink "$DSH_HOME/profiles/web/node_modules")" = "$web_store_b/profile/node_modules"
test "$(cat "$DSH_HOME/profiles/web/.mkdsh-nix-stamp")" = "$web_store_b/profile"

backups=("$DSH_HOME/profiles"/web.mkdsh-nix-backup-*)
test "${#backups[@]}" -eq 0

export DSH_HOME="$root/takeover"
mkdir -p "$DSH_HOME/profiles/web"
printf '%s\n' '- id: existing' > "$DSH_HOME/profiles/web/cordis.patch.yml"
printf '%s\n' '{"dshVersion":"0.1.0"}' > "$DSH_HOME/profiles/web/compatibility.json"

dump_config "$launcher_a" web "$root/takeover.dump"
grep -q 'id: existing' "$DSH_HOME/profiles/web/cordis.patch.yml"
grep -q '0.1.0' "$DSH_HOME/profiles/web/compatibility.json"
assert_web_dump "$root/takeover.dump"
assert_skills_dump "$root/takeover.dump"

backups=("$DSH_HOME/profiles"/web.mkdsh-nix-backup-*)
test "${#backups[@]}" -eq 1
backup="${backups[0]}"
grep -q 'id: existing' "$backup/cordis.patch.yml"
grep -q '0.1.0' "$backup/compatibility.json"

dump_config "$launcher_a" web "$root/takeover-again.dump"
backups=("$DSH_HOME/profiles"/web.mkdsh-nix-backup-*)
test "${#backups[@]}" -eq 1
assert_web_dump "$root/takeover-again.dump"
