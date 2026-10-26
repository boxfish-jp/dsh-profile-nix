{
  pkgs,
  dsh,
  pnpm,
  name,
  from,
  bundles,
  plugins,
  skillsBundle,
}:
pkgs.runCommand "dsh-profile-${name}"
  {
    nativeBuildInputs = [
      pkgs.nodejs
      dsh
    ]
    ++ (if pnpm == null then [ ] else [ pnpm ]);
    PROFILE_NAME = name;
    PROFILE_FROM = from;
    PROFILE_BUNDLES = builtins.toJSON bundles;
    PROFILE_PLUGINS = builtins.toJSON (map (plugin: "${plugin}") plugins);
    PROFILE_SKILLS_BUNDLE = if skillsBundle == null then "" else "${skillsBundle}";
  }
  ''
    export HOME="$TMPDIR/home"
    export DSH_HOME="$TMPDIR/dsh"
    mkdir -p "$HOME" "$DSH_HOME"
    node ${./install_profile.mjs}
    rm -rf "$DSH_HOME/profiles/${name}/.plugin-manager"
    rm -f "$DSH_HOME/profiles/${name}/node_modules/.modules.yaml"
    rm -f "$DSH_HOME/profiles/${name}/node_modules/.pnpm-workspace-state-v1.json"
    rm -f "$DSH_HOME/profiles/${name}/node_modules/.pnpm/lock.yaml"
    rm -f "$DSH_HOME/profiles/${name}/pnpm-lock.yaml"
    rm -f "$DSH_HOME/profiles/${name}/cordis.yml"
    mkdir -p "$out/profile"
    cp -a "$DSH_HOME/profiles/${name}/." "$out/profile/"
    mkdir -p "$out/profile/node_modules"
  ''
