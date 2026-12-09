{ pkgs }:
let
  inherit (pkgs) lib;

  clientName = "@deepseek-ai/dsh-mcp-client";

  isTemplate = value: builtins.isString value && lib.hasInfix "\${credential:" value;

  fail = name: message: throw "dsh mcpServers ${builtins.toJSON name}: ${message}";

  expectString =
    name: field: value:
    if builtins.isString value then value else fail name "${field} must be a string";

  expectNonEmptyString =
    name: field: value:
    let
      checked = expectString name field value;
    in
    if checked == "" then fail name "${field} must not be empty" else checked;

  expectBool =
    name: field: value:
    if builtins.isBool value then value else fail name "${field} must be a boolean";

  expectInt =
    name: field: value:
    if builtins.isInt value then value else fail name "${field} must be an integer";

  expectAttrs =
    name: field: value:
    if builtins.isAttrs value then value else fail name "${field} must be an attribute set";

  expectStringList =
    name: field: value:
    if builtins.isList value && lib.all builtins.isString value then
      value
    else
      fail name "${field} must be a list of strings";

  expectStringAttrs =
    name: field: value:
    if builtins.isAttrs value && lib.all builtins.isString (builtins.attrValues value) then
      value
    else
      fail name "${field} must be an attribute set of strings";

  expectOptionalStringList =
    name: field: value:
    if !builtins.isList value then
      fail name "${field} must be a list of strings"
    else
      expectStringList name field (lib.filter (item: item != null) value);

  expectOptionalStringAttrs =
    name: field: value:
    if !builtins.isAttrs value then
      fail name "${field} must be an attribute set of strings"
    else
      expectStringAttrs name field (lib.filterAttrs (_: item: item != null) value);

  validateServerName =
    name:
    if builtins.match "[A-Za-z0-9_-]{1,32}" name == null then
      throw "dsh mcpServers: invalid server name ${builtins.toJSON name}"
    else
      name;

  commonFields = [
    "id"
    "enabled"
    "expandTemplates"
    "toolCallTimeoutMs"
    "startupTimeoutMs"
    "closeTimeoutMs"
    "maxInstructionBytes"
    "failOnStartupError"
    "reconnect"
  ];

  httpFields = [
    "url"
    "headers"
  ];

  stdioFields = [
    "command"
    "args"
    "env"
    "cwd"
  ];

  optionalNonEmpty =
    field: value: if value == [ ] || value == { } then { } else { ${field} = value; };

  rowFor =
    name: raw:
    if !builtins.isAttrs raw then
      fail name "must be an attribute set"
    else
      let
        spec = raw;
        hasUrl = spec ? url;
        hasCommand = spec ? command;
        allowedFields = commonFields ++ (if hasUrl then httpFields else stdioFields);
        unknownFields = lib.subtractLists allowedFields (builtins.attrNames spec);

        url = if hasUrl then expectNonEmptyString name "url" spec.url else null;
        headers =
          if spec ? headers && spec.headers != null then
            expectOptionalStringAttrs name "headers" spec.headers
          else
            { };
        command = if hasCommand then expectNonEmptyString name "command" spec.command else null;
        args =
          if spec ? args && spec.args != null then expectOptionalStringList name "args" spec.args else [ ];
        env = if spec ? env && spec.env != null then expectOptionalStringAttrs name "env" spec.env else { };
        cwd = if spec ? cwd && spec.cwd != null then expectString name "cwd" spec.cwd else null;

        detectedTemplates = lib.any isTemplate (
          [
            url
            command
            cwd
          ]
          ++ args
          ++ builtins.attrValues env
          ++ builtins.attrValues headers
        );

        expandTemplates =
          if spec ? expandTemplates then
            expectBool name "expandTemplates" spec.expandTemplates
          else
            detectedTemplates;

        id = expectNonEmptyString name "id" (spec.id or "mcp-${name}");
        enabled = if spec ? enabled then expectBool name "enabled" spec.enabled else true;

        transportConfig =
          if hasUrl then
            { inherit url; } // optionalNonEmpty "headers" headers
          else
            {
              inherit command;
            }
            // optionalNonEmpty "args" args
            // optionalNonEmpty "env" env
            // lib.optionalAttrs (cwd != null) { inherit cwd; };

        config = {
          serverName = name;
          transport = if hasUrl then "streamable-http" else "stdio";
          inherit expandTemplates;
        }
        // transportConfig
        // lib.optionalAttrs (spec ? toolCallTimeoutMs) {
          toolCallTimeoutMs = expectInt name "toolCallTimeoutMs" spec.toolCallTimeoutMs;
        }
        // lib.optionalAttrs (spec ? startupTimeoutMs) {
          startupTimeoutMs = expectInt name "startupTimeoutMs" spec.startupTimeoutMs;
        }
        // lib.optionalAttrs (spec ? closeTimeoutMs) {
          closeTimeoutMs = expectInt name "closeTimeoutMs" spec.closeTimeoutMs;
        }
        // lib.optionalAttrs (spec ? maxInstructionBytes) {
          maxInstructionBytes = expectInt name "maxInstructionBytes" spec.maxInstructionBytes;
        }
        // lib.optionalAttrs (spec ? failOnStartupError) {
          failOnStartupError = expectBool name "failOnStartupError" spec.failOnStartupError;
        }
        // lib.optionalAttrs (spec ? reconnect) {
          reconnect = expectAttrs name "reconnect" spec.reconnect;
        };
      in
      if hasUrl == hasCommand then
        fail name "exactly one of url or command is required"
      else if unknownFields != [ ] then
        fail name "unknown field ${builtins.toJSON (builtins.head unknownFields)}"
      else
        {
          inherit id;
          name = clientName;
          inherit config;
        }
        // lib.optionalAttrs (!enabled) { disabled = true; };

  merge =
    global: override:
    let
      servers =
        if !builtins.isAttrs global then
          throw "dsh mcpServers: the global mcpServers must be an attribute set"
        else if lib.any (value: value == null) (builtins.attrValues global) then
          throw "dsh mcpServers: global entries cannot be null; use profiles.<name>.mcpServers to remove a server"
        else
          global;
      overrides =
        if builtins.isAttrs override then
          override
        else
          throw "dsh mcpServers: profile mcpServers must be an attribute set";
    in
    lib.foldl' (
      result: name:
      let
        value = overrides.${name};
      in
      if value == null then builtins.removeAttrs result [ name ] else result // { ${name} = value; }
    ) servers (builtins.attrNames overrides);

  mkBundle =
    servers:
    let
      rows = lib.mapAttrsToList (name: server: rowFor (validateServerName name) server) servers;
      ids = map (row: row.id) rows;
      duplicateIds = lib.filter (id: lib.count (other: other == id) ids > 1) (lib.unique ids);
      patch = builtins.toJSON [ { insert = rows; } ];
    in
    if servers == { } then
      null
    else if duplicateIds != [ ] then
      throw "dsh mcpServers: duplicate id ${builtins.toJSON (builtins.head duplicateIds)}"
    else
      pkgs.runCommand "mkdsh-nix-mcp" { } ''
        mkdir -p "$out"
        cat > "$out/package.json" <<'EOF'
        {
          "name": "@mkdsh-nix/mcp",
          "version": "0.0.0",
          "private": true,
          "dsh": { "bundle": { "patch": "./cordis.patch.yml" } }
        }
        EOF
        cat > "$out/cordis.patch.yml" <<'EOF'
        ${patch}
        EOF
      '';
in
{
  inherit
    merge
    mkBundle
    ;
}
