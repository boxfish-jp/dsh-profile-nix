{ pkgs, mkDsh }:
let
  inherit (pkgs) lib;

  fakeDsh = pkgs.writeShellScriptBin "dsh" ''
    exec ${pkgs.nodejs}/bin/node ${./fake-dsh.mjs} "$@"
  '';

  builtPlugin =
    name: source: build:
    pkgs.runCommand "built-plugin-${name}"
      {
        nativeBuildInputs = [ pkgs.nodejs ];
      }
      ''
        cp -a ${source}/. .
        chmod -R u+w .
        ${build}
        mkdir -p "$out"
        cp -a ./. "$out/"
      '';

  standalone = builtPlugin "standalone" ./fixtures/plugin-standalone "";
  bundle = builtPlugin "bundle" ./fixtures/plugin-bundle "";
  deps = builtPlugin "deps" ./fixtures/plugin-deps "";

  skillSources = [
    ./fixtures/skills-one
    ./fixtures/skills-two
    ./fixtures/single-skill
  ];

  launcher = mkDsh {
    inherit pkgs;
    dsh = fakeDsh;
    pnpm = null;
  };

  customPortLauncher = mkDsh {
    inherit pkgs;
    dsh = fakeDsh;
    pnpm = null;
    webPort = 3000;
  };

  profileLauncher = mkDsh {
    inherit pkgs;
    dsh = fakeDsh;
    pnpm = null;
    skills = skillSources;
    plugins = [
      standalone
      bundle
      deps
    ];
    profiles = {
      web = { };
      headless = { };
    };
  };
in
{
  launcher = pkgs.runCommand "dsh-launcher-check" { } ''
    ${pkgs.bash}/bin/bash ${./launcher.sh} ${launcher}/bin/dsh ${customPortLauncher}/bin/dsh
    touch "$out"
  '';

  profile =
    pkgs.runCommand "dsh-profile-check"
      {
        nativeBuildInputs = [ pkgs.jq ];
      }
      ''
        ${pkgs.bash}/bin/bash ${./profile_build.sh} \
          ${profileLauncher.passthru.profiles.web.profile}/profile \
          ${profileLauncher.passthru.profiles.headless.profile}/profile
        touch "$out"
      '';

  eval_failures = import ./eval_failures.nix { inherit pkgs mkDsh; };
}
