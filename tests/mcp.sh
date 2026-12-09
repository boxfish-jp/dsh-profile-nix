#!/usr/bin/env bash
set -euo pipefail

web_profile=$1
override_profile=$2
empty_profile=$3

assert_jq() {
  local label=$1
  local filter=$2
  local package=$3

  if ! jq -e "$filter" "$package" >/dev/null; then
    printf '%s: jq filter [%s] failed for [%s]\n' "$label" "$filter" "$package" >&2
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

web_mcp="$web_profile/node_modules/@mkdsh-nix/mcp"
web_patch="$web_mcp/cordis.patch.yml"
web_manifest="$web_profile/package.json"
override_mcp="$override_profile/node_modules/@mkdsh-nix/mcp"
override_patch="$override_mcp/cordis.patch.yml"
empty_manifest="$empty_profile/package.json"

assert_jq "the mcp bundle is named @mkdsh-nix/mcp" '.name == "@mkdsh-nix/mcp"' "$web_mcp/package.json"
assert_jq "the mcp bundle has version 0.0.0" '.version == "0.0.0"' "$web_mcp/package.json"
assert_jq "the mcp bundle is private" '.private == true' "$web_mcp/package.json"
assert_jq "the mcp bundle points at its patch" '.dsh.bundle.patch == "./cordis.patch.yml"' "$web_mcp/package.json"

assert_jq "the mcp patch inserts four rows" '.[0].insert | length == 4' "$web_patch"
assert_jq "an http server row uses the mcp client" \
  '.[0].insert | any(.id == "mcp-exa" and .name == "@deepseek-ai/dsh-mcp-client")' "$web_patch"
assert_jq "an http server row uses streamable-http" \
  '.[0].insert | any(.id == "mcp-exa" and .config.serverName == "exa" and .config.transport == "streamable-http" and .config.url == "https://mcp.exa.ai/mcp")' \
  "$web_patch"
# shellcheck disable=SC2016
assert_jq "an http server keeps its headers" \
  '.[0].insert | any(.id == "mcp-exa" and .config.headers["x-api-key"] == "${credential:EXA_API_KEY}")' \
  "$web_patch"
assert_jq "a credential header enables expandTemplates" \
  '.[0].insert | any(.id == "mcp-exa" and .config.expandTemplates == true)' "$web_patch"
assert_jq "an enabled server row has no disabled field" \
  '.[0].insert | any(.id == "mcp-exa" and (has("disabled") | not))' "$web_patch"
assert_jq "a stdio server row uses stdio" \
  '.[0].insert | any(.id == "mcp-local" and .config.serverName == "local" and .config.transport == "stdio" and .config.command == "npx" and .config.args == ["-y", "server"] and .config.env.TOKEN == "plain")' \
  "$web_patch"
assert_jq "a disabled server row is disabled" \
  '.[0].insert | any(.id == "mcp-local" and .disabled == true)' "$web_patch"
assert_jq "a plain server does not enable expandTemplates" \
  '.[0].insert | any(.id == "mcp-local" and .config.expandTemplates == false)' "$web_patch"
assert_jq "null args and env values are dropped" \
  '.[0].insert | any(.id == "mcp-local" and .config.env == { "TOKEN": "plain" })' "$web_patch"
assert_jq "a server id can be overridden" \
  '.[0].insert | any(.id == "my-id" and .config.serverName == "custom-id")' "$web_patch"
assert_jq "common config fields are forwarded" \
  '.[0].insert | any(.id == "my-id" and .config.toolCallTimeoutMs == 1000 and .config.startupTimeoutMs == 2000 and .config.closeTimeoutMs == 3000 and .config.maxInstructionBytes == 4000 and .config.failOnStartupError == true and .config.reconnect == { "enabled": false, "maxAttempts": 3 })' \
  "$web_patch"
assert_jq "a stdio server forwards cwd" \
  '.[0].insert | any(.id == "mcp-local" and .config.cwd == "/tmp")' "$web_patch"
assert_jq "empty headers are omitted" \
  '.[0].insert | any(.id == "mcp-local" and (.config | has("headers") | not))' "$web_patch"

assert_jq "a profile depends on the mcp bundle" '.dependencies["@mkdsh-nix/mcp"]' "$web_manifest"
assert_jq "a profile lists the mcp bundle" '.dsh.profile.bundles | index("@mkdsh-nix/mcp")' "$web_manifest"

assert_jq "a profile override replaces a global server" \
  '.[0].insert | any(.id == "mcp-exa" and .config.transport == "stdio" and .config.command == "exa-server")' \
  "$override_patch"
assert_jq "a replaced server drops the global url" \
  '.[0].insert | all(.id != "mcp-exa" or (.config | has("url") | not))' "$override_patch"
assert_jq "a replaced server drops the global headers" \
  '.[0].insert | all(.id != "mcp-exa" or (.config | has("headers") | not))' "$override_patch"
assert_jq "empty args, env, and cwd are omitted" \
  '.[0].insert | all(.id != "mcp-exa" or ((.config | has("args") | not) and (.config | has("env") | not) and (.config | has("cwd") | not)))' \
  "$override_patch"
assert_jq "a null profile entry removes a global server" \
  '.[0].insert | all(.id != "mcp-remove-me")' "$override_patch"
assert_jq "a profile keeps a global server it does not override" \
  '.[0].insert | any(.id == "mcp-local")' "$override_patch"
assert_jq "an explicit expandTemplates false wins over detection" \
  '.[0].insert | any(.id == "mcp-extra" and .config.expandTemplates == false)' "$override_patch"

assert_absent "an empty server set installs no mcp bundle" "$empty_profile/node_modules/@mkdsh-nix/mcp"
assert_jq "an empty server set adds no mcp dependency" '.dependencies["@mkdsh-nix/mcp"] == null' "$empty_manifest"
assert_jq "an empty server set lists no mcp bundle" '.dsh.profile.bundles | index("@mkdsh-nix/mcp") == null' "$empty_manifest"
