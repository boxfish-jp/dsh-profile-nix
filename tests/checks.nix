{ pkgs, mkDsh }:
let
  fakeDsh = pkgs.writeShellScriptBin "dsh" ''
    exec ${pkgs.nodejs}/bin/node ${./fake-dsh.mjs} "$@"
  '';

  fixturePlugins = import ./plugins.nix { inherit pkgs; };

  skillDerivation = pkgs.runCommand "derived-skill" { } ''
    mkdir -p "$out/derived"
    printf '%s\n' '---' 'name: derived' 'description: Fixture skill from a derivation.' '---' > "$out/derived/SKILL.md"
  '';

  skillSources = [
    ./fixtures/skills-one
    ./fixtures/single-skill
    (toString ./fixtures/skills-two)
    skillDerivation
  ];

  baseArgs = {
    inherit pkgs;
    dsh = fakeDsh;
    pnpm = null;
  };

  launcher = mkDsh baseArgs;

  emptyProfilesLauncher = mkDsh (
    baseArgs
    // {
      profiles = { };
    }
  );

  customPortLauncher = mkDsh (
    baseArgs
    // {
      webPort = 3000;
    }
  );

  zeroPortLauncher = mkDsh (
    baseArgs
    // {
      webPort = 0;
    }
  );

  maxPortLauncher = mkDsh (
    baseArgs
    // {
      webPort = 65535;
    }
  );

  branchLauncher = mkDsh (
    baseArgs
    // {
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
    }
  );

  bundledLauncher = mkDsh (
    baseArgs
    // {
      profiles = {
        bundled = {
          from = "web";
          bundles = [
            "@deepseek-ai/dsh-web-app"
            "@deepseek-ai/dsh-headless"
          ];
        };
      };
    }
  );

  upgradeLauncherA = mkDsh (
    baseArgs
    // {
      skills = [ ./fixtures/skills-one ];
      profiles = {
        web = { };
      };
    }
  );

  upgradeLauncherB = mkDsh (
    baseArgs
    // {
      skills = [ ./fixtures/skills-two ];
      profiles = {
        web = { };
      };
    }
  );

  profileLauncher = mkDsh (
    baseArgs
    // {
      skills = skillSources;
      plugins = [
        fixturePlugins.standalone
        fixturePlugins.bundle
      ];
      profiles = {
        web = {
          plugins = [ fixturePlugins.deps ];
        };
        headless = { };
        bundled = {
          from = "web";
          bundles = [
            "@deepseek-ai/dsh-web-app"
            "@deepseek-ai/dsh-headless"
          ];
        };
      };
    }
  );

  noSkillsLauncher = mkDsh (
    baseArgs
    // {
      profiles = {
        web = { };
      };
    }
  );

  skillsDiscovery = import ../lib/skills.nix {
    inherit pkgs;
    skills = [ ];
  };
in
{
  launcher = pkgs.runCommand "dsh-launcher-check" { } ''
    ${pkgs.bash}/bin/bash ${./launcher.sh} \
      ${launcher}/bin/dsh \
      ${customPortLauncher}/bin/dsh \
      ${zeroPortLauncher}/bin/dsh \
      ${maxPortLauncher}/bin/dsh \
      ${branchLauncher}/bin/dsh \
      ${upgradeLauncherA}/bin/dsh \
      ${upgradeLauncherB}/bin/dsh \
      ${upgradeLauncherA.passthru.profiles.web.profile}/profile \
      ${upgradeLauncherB.passthru.profiles.web.profile}/profile \
      ${bundledLauncher}/bin/dsh \
      ${emptyProfilesLauncher}/bin/dsh
    touch "$out"
  '';

  profile =
    pkgs.runCommand "dsh-profile-check"
      {
        nativeBuildInputs = [
          pkgs.jq
          pkgs.findutils
        ];
      }
      ''
        ${pkgs.bash}/bin/bash ${./profile_build.sh} \
          ${profileLauncher.passthru.profiles.web.profile}/profile \
          ${profileLauncher.passthru.profiles.headless.profile}/profile \
          ${profileLauncher.passthru.profiles.bundled.profile}/profile \
          ${noSkillsLauncher.passthru.profiles.web.profile}/profile \
          ${./fixtures/plugin-bundle/cordis.patch.yml} \
          ${skillsDiscovery.discover} \
          ${./fixtures/skills-one}
        touch "$out"
      '';

  install_profile =
    pkgs.runCommand "dsh-install-profile-check"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.nodejs
        ];
      }
      ''
        ${pkgs.bash}/bin/bash ${./install_profile.sh} \
          ${pkgs.nodejs}/bin/node \
          ${../lib/install_profile.mjs} \
          ${pkgs.bash}/bin/bash
        touch "$out"
      '';

  eval_failures = import ./eval_failures.nix { inherit pkgs mkDsh; };
}
