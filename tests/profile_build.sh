#!/usr/bin/env bash
set -euo pipefail

profile=$1
headless_profile=$2

for name in \
  '@dsh-nix-fixture/standalone' \
  '@dsh-nix-fixture/bundle' \
  '@dsh-nix-fixture/deps' \
  '@dsh-nix/skills'; do
  jq -e --arg name "$name" '.dependencies[$name]' "$profile/package.json" >/dev/null
done

jq -e '.dsh.profile.bundles | index("@dsh-nix-fixture/bundle")' "$profile/package.json" >/dev/null
jq -e '.dsh.profile.bundles | index("@dsh-nix/skills")' "$profile/package.json" >/dev/null
jq -e '.dsh.profile.bundles | index("@dsh-nix-fixture/standalone") == null' "$profile/package.json" >/dev/null

test -L "$profile/node_modules/@dsh-nix-fixture/deps"
test -f "$profile/node_modules/@dsh-nix-fixture/deps/node_modules/@dsh-nix-fixture/inner/package.json"

grep -q 'skill-nix' "$profile/node_modules/@dsh-nix/skills/cordis.patch.yml"
grep -q '/nix/store/' "$profile/node_modules/@dsh-nix/skills/cordis.patch.yml"

test -f "$profile/cordis.patch.yml"

jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-headless")' "$headless_profile/package.json" >/dev/null
jq -e '.dsh.profile.bundles | index("@deepseek-ai/dsh-web-app") == null' "$headless_profile/package.json" >/dev/null
jq -e '.dsh.profile.bundles | index("@dsh-nix/skills")' "$headless_profile/package.json" >/dev/null
