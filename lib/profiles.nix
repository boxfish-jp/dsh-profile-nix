{
  pkgs,
  dsh,
  pnpm,
  plugins,
  profiles,
  skillsBundle,
}:
assert builtins.isList plugins;
assert builtins.isAttrs profiles;
let
  inherit (pkgs) lib;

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
        {
          inherit
            name
            from
            bundles
            ;
          plugins = map validatePlugin (plugins ++ extraPlugins);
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
lib.mapAttrs (_: item: {
  profile = mkProfile item;
  web = item.from == "web";
}) built
