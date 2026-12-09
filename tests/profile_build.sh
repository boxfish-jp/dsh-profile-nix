#!/usr/bin/env bash
set -euo pipefail

profile=$1
headless_profile=$2
bundled_profile=$3
no_skills_profile=$4
bundle_patch=$5
discover=$6
skills_one=$7

assert_jq() {
  local label=$1
  local filter=$2
  local package=$3

  if ! jq -e "$filter" "$package" >/dev/null; then
    printf '%s: jq filter [%s] failed for [%s]\n' "$label" "$filter" "$package" >&2
    exit 1
  fi
}

assert_grep() {
  local label=$1
  local pattern=$2
  local file=$3

  if ! grep -qE -- "$pattern" "$file"; then
    printf '%s: pattern [%s] not found in [%s]\n' "$label" "$pattern" "$file" >&2
    exit 1
  fi
}

assert_file() {
  local label=$1
  local path=$2

  if [[ ! -f $path ]]; then
    printf '%s: expected file [%s]\n' "$label" "$path" >&2
    exit 1
  fi
}

assert_absent() {
  local label=$1
  local path=$2

  if [[ -e $path ]]; then
    printf '%s: expected [%s] to be absent\n' "$label" "$path" >&2
    exit 1
  fi
}

assert_symlink() {
  local label=$1
  local path=$2

  if [[ ! -L $path ]]; then
    printf '%s: expected symlink [%s]\n' "$label" "$path" >&2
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

assert_same() {
  local label=$1
  local expected=$2
  local actual=$3

  if ! cmp -s "$expected" "$actual"; then
    printf '%s: [%s] differs from [%s]\n' "$label" "$actual" "$expected" >&2
    exit 1
  fi
}

assert_link_suffix() {
  local label=$1
  local path=$2
  local suffix=$3

  local target
  target=$(readlink "$path")

  case $target in
    *"$suffix") ;;
    *)
      printf '%s: expected a target ending in [%s], got [%s]\n' "$label" "$suffix" "$target" >&2
      exit 1
      ;;
  esac
}

assert_jq "web has a common plugin dependency" '.dependencies["@mkdsh-nix-fixture/standalone"]' "$profile/package.json"
assert_jq "web has a second common plugin dependency" '.dependencies["@mkdsh-nix-fixture/bundle"]' "$profile/package.json"
assert_jq "web has its own plugin dependency" '.dependencies["@mkdsh-nix-fixture/deps"]' "$profile/package.json"
assert_jq "web has the skills dependency" '.dependencies["@mkdsh-nix/skills"]' "$profile/package.json"
assert_jq "web lists the bundle plugin as a bundle" '.dsh.profile.bundles | index("@mkdsh-nix-fixture/bundle")' "$profile/package.json"
assert_jq "web does not list the standalone plugin as a bundle" '.dsh.profile.bundles | index("@mkdsh-nix-fixture/standalone") == null' "$profile/package.json"
assert_jq "web lists the skills bundle" '.dsh.profile.bundles | index("@mkdsh-nix/skills")' "$profile/package.json"
assert_symlink "web installs the standalone plugin" "$profile/node_modules/@mkdsh-nix-fixture/standalone"
assert_symlink "web installs the bundle plugin" "$profile/node_modules/@mkdsh-nix-fixture/bundle"
assert_symlink "web installs its own plugin" "$profile/node_modules/@mkdsh-nix-fixture/deps"
assert_resolves "web resolves the standalone plugin link" "$profile/node_modules/@mkdsh-nix-fixture/standalone"
assert_resolves "web resolves the bundle plugin link" "$profile/node_modules/@mkdsh-nix-fixture/bundle"
assert_resolves "web resolves its own plugin link" "$profile/node_modules/@mkdsh-nix-fixture/deps"
assert_file "web keeps the transitive dependency inside the plugin tree" "$profile/node_modules/@mkdsh-nix-fixture/deps/node_modules/@mkdsh-nix-fixture/inner/package.json"
assert_same "the bundle plugin keeps its cordis.patch.yml" "$bundle_patch" "$profile/node_modules/@mkdsh-nix-fixture/bundle/cordis.patch.yml"
assert_file "a managed profile has a cordis.patch.yml" "$profile/cordis.patch.yml"

assert_jq "headless has a common plugin dependency" '.dependencies["@mkdsh-nix-fixture/standalone"]' "$headless_profile/package.json"
assert_jq "headless has the skills dependency" '.dependencies["@mkdsh-nix/skills"]' "$headless_profile/package.json"
assert_jq "headless does not have the web-only plugin dependency" '.dependencies["@mkdsh-nix-fixture/deps"] == null' "$headless_profile/package.json"
assert_absent "headless does not install the web-only plugin" "$headless_profile/node_modules/@mkdsh-nix-fixture/deps"
assert_jq "headless lists the headless bundle" '.dsh.profile.bundles | index("@deepseek-ai/dsh-headless")' "$headless_profile/package.json"
assert_jq "headless does not list the web bundle" '.dsh.profile.bundles | index("@deepseek-ai/dsh-web-app") == null' "$headless_profile/package.json"
assert_jq "headless lists the skills bundle" '.dsh.profile.bundles | index("@mkdsh-nix/skills")' "$headless_profile/package.json"

assert_jq "bundled lists an existing bundle once" '[.dsh.profile.bundles[] | select(. == "@deepseek-ai/dsh-web-app")] | length == 1' "$bundled_profile/package.json"
assert_jq "bundled lists an appended bundle" '.dsh.profile.bundles | index("@deepseek-ai/dsh-headless")' "$bundled_profile/package.json"
assert_jq "bundled keeps its base bundle" '.dsh.profile.bundles | index("@deepseek-ai/dsh-base")' "$bundled_profile/package.json"

assert_jq "a profile without skills has no skills dependency" '.dependencies["@mkdsh-nix/skills"] == null' "$no_skills_profile/package.json"
assert_jq "a profile without skills does not list the skills bundle" '.dsh.profile.bundles | index("@mkdsh-nix/skills") == null' "$no_skills_profile/package.json"
assert_absent "a profile without skills does not install the skills bundle" "$no_skills_profile/node_modules/@mkdsh-nix/skills"

skills_bundle="$profile/node_modules/@mkdsh-nix/skills"
assert_resolves "web resolves the skills bundle link" "$skills_bundle"
skills_patch="$skills_bundle/cordis.patch.yml"
assert_file "the skills bundle has a cordis.patch.yml" "$skills_patch"
assert_jq "the skills bundle is named @mkdsh-nix/skills" '.name == "@mkdsh-nix/skills"' "$skills_bundle/package.json"
assert_grep "the skills bundle inserts the skill-nix row" '^[[:space:]]*- id: skill-nix$' "$skills_patch"

root=$(grep -o '/nix/store/[^ ]*-dsh-skills' "$skills_patch" | head -n 1 || true)
if [[ -z $root ]]; then
  printf 'the skills bundle declares no skill root in [%s]\n' "$skills_patch" >&2
  exit 1
fi
assert_grep "the skills bundle points customSkillDirs at the skill root" "^[[:space:]]*- $root$" "$skills_patch"

for skill in alpha beta gamma single-skill derived; do
  assert_symlink "the skills root links $skill" "$root/$skill"
done
assert_link_suffix "the skills root links alpha to skills-one" "$root/alpha" 'skills-one/alpha'
assert_link_suffix "the skills root links beta to the nested skills-one directory" "$root/beta" 'skills-one/nested/beta'
assert_link_suffix "the skills root links gamma to a string source" "$root/gamma" 'skills-two/gamma'
assert_link_suffix "the skills root links single-skill to its source" "$root/single-skill" '-single-skill'
assert_link_suffix "the skills root links derived to a derivation source" "$root/derived" 'derived-skill/derived'
assert_file "the single-skill link contains SKILL.md" "$root/single-skill/SKILL.md"

skill_count=$(find "$root" -mindepth 1 -maxdepth 1 | wc -l)
if [[ $skill_count -ne 5 ]]; then
  printf 'the skills root contains five skills: expected 5, got %s\n' "$skill_count" >&2
  exit 1
fi

discovery_root="${TMPDIR:-/tmp}/dsh-skills-discovery-check"
rm -rf "$discovery_root"
mkdir -p "$discovery_root"

"$discover" "$discovery_root/normal" "$skills_one" skills-one
assert_symlink "discovery links a top-level skill" "$discovery_root/normal/alpha"
assert_symlink "discovery links a nested skill" "$discovery_root/normal/beta"

mkdir -p "$discovery_root/duplicate/alpha"
printf '%s\n' '---' 'name: alpha' 'description: Duplicate fixture skill.' '---' > "$discovery_root/duplicate/alpha/SKILL.md"
if "$discover" "$discovery_root/duplicate-out" "$skills_one" skills-one "$discovery_root/duplicate" duplicate > "$discovery_root/duplicate.out" 2> "$discovery_root/duplicate.err"; then
  printf 'duplicate skill directory names fail discovery: expected a non-zero exit status\n' >&2
  exit 1
fi
assert_grep "duplicate skill directory names fail discovery" "^dsh: duplicate skill directory name 'alpha'" "$discovery_root/duplicate.err"

mkdir -p "$discovery_root/empty"
printf '%s\n' '# Empty skill source' > "$discovery_root/empty/README.md"
if "$discover" "$discovery_root/empty-out" "$discovery_root/empty" empty > "$discovery_root/empty.out" 2> "$discovery_root/empty.err"; then
  printf 'a source without SKILL.md fails discovery: expected a non-zero exit status\n' >&2
  exit 1
fi
assert_grep "a source without SKILL.md fails discovery" '^dsh: no SKILL\.md found under ' "$discovery_root/empty.err"

mkdir -p "$discovery_root/ignored/.git/hidden" "$discovery_root/ignored/node_modules/dependency" "$discovery_root/ignored/visible"
printf '%s\n' '---' 'name: hidden' 'description: Ignored fixture skill.' '---' > "$discovery_root/ignored/.git/hidden/SKILL.md"
printf '%s\n' '---' 'name: dependency' 'description: Ignored fixture skill.' '---' > "$discovery_root/ignored/node_modules/dependency/SKILL.md"
printf '%s\n' '---' 'name: visible' 'description: Visible fixture skill.' '---' > "$discovery_root/ignored/visible/SKILL.md"
"$discover" "$discovery_root/ignored-out" "$discovery_root/ignored" ignored
assert_symlink "discovery keeps a visible skill next to ignored directories" "$discovery_root/ignored-out/visible"
assert_absent "discovery ignores SKILL.md under .git" "$discovery_root/ignored-out/hidden"
assert_absent "discovery ignores SKILL.md under node_modules" "$discovery_root/ignored-out/dependency"
