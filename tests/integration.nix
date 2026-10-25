{
  pkgs,
  mkDsh,
  dsh,
  ...
}:
let
  fixturePlugins = import ./plugins.nix { inherit pkgs; };

  launcherFor =
    skills:
    mkDsh {
      inherit
        pkgs
        dsh
        skills
        ;
      plugins = [
        fixturePlugins.standalone
        fixturePlugins.bundle
      ];
      profiles = {
        web = { };
        headless = { };
        custom = {
          from = "web";
        };
        extra = {
          from = "headless";
        };
      };
    };

  launcherA = launcherFor [ ./fixtures/skills-one ];
  launcherB = launcherFor [ ./fixtures/skills-two ];
in
pkgs.runCommand "dsh-integration-check"
  {
    nativeBuildInputs = [
      pkgs.bash
      pkgs.jq
    ];
  }
  ''
    ${pkgs.bash}/bin/bash ${./integration.sh} \
      ${launcherA}/bin/dsh \
      ${launcherB}/bin/dsh \
      ${launcherB.passthru.profiles.web.profile}
    touch "$out"
  ''
