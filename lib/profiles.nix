{
  pkgs,
  dsh,
  pnpm,
  plugins,
  profiles,
  skillsBundle,
  webPort,
  mcpServers,
}:
assert builtins.isList plugins;
assert builtins.isAttrs profiles;
let
  inherit (pkgs) lib;

  mcp = import ./mcp.nix { inherit pkgs; };

  isDerivation = value: builtins.isAttrs value && (value.type or null) == "derivation";

  validatePlugin =
    package:
    if isDerivation package then
      package
    else
      throw "dsh plugins: each entry must be a built plugin tree (derivation)";

  validateName =
    name:
    if
      name == "."
      || name == ".."
      || name == "node_modules"
      || builtins.match "[A-Za-z0-9._@][A-Za-z0-9._@-]*" name == null
    then
      throw "dsh profiles: invalid profile name ${builtins.toJSON name}"
    else
      name;

  validatePort =
    label: value:
    if value == null then
      null
    else if builtins.isInt value && value >= 0 && value <= 65535 then
      value
    else
      throw "dsh profiles: ${label} must be null or an integer between 0 and 65535";

  defaultPort = validatePort "webPort" webPort;
  globalMcpServers = mcp.merge mcpServers { };

  normalize =
    name: spec:
    if !builtins.isAttrs spec then
      throw "dsh profiles: profiles.${name} must be an attribute set"
    else
      let
        from = spec.from or name;
        bundles = spec.bundles or [ ];
        extraPlugins = spec.plugins or [ ];
      in
      if !builtins.isString from then
        throw "dsh profiles: profiles.${name}.from must be a string"
      else if !builtins.isList bundles || !lib.all builtins.isString bundles then
        throw "dsh profiles: profiles.${name}.bundles must be a list of strings"
      else if !builtins.isList extraPlugins then
        throw "dsh profiles: profiles.${name}.plugins must be a list"
      else
        let
          isWeb = from == "web";
          port =
            if !isWeb then
              if spec ? port then
                throw "dsh profiles: profiles.${name}.port is only valid for a web profile"
              else
                null
            else if spec ? port then
              validatePort "profiles.${name}.port" spec.port
            else
              defaultPort;
          mergedMcpServers = mcp.merge globalMcpServers (spec.mcpServers or { });
          mcpBundle = mcp.mkBundle mergedMcpServers;
        in
        {
          inherit
            name
            from
            bundles
            port
            ;
          plugins = map validatePlugin (
            plugins ++ extraPlugins ++ lib.optional (mcpBundle != null) mcpBundle
          );
        };

  built = lib.mapAttrs (name: spec: normalize (validateName name) spec) profiles;

  mkProfile =
    item:
    import ./profile.nix {
      inherit
        pkgs
        dsh
        pnpm
        skillsBundle
        ;
      inherit (item)
        name
        from
        bundles
        plugins
        ;
    };
in
builtins.seq defaultPort (
  builtins.seq globalMcpServers (
    lib.mapAttrs (_: item: {
      profile = mkProfile item;
      web = item.from == "web";
      inherit (item) port;
    }) built
  )
)
