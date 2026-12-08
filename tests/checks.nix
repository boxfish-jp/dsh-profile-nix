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
      webPort = 8080;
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

  profilePortLauncher = mkDsh (
    baseArgs
    // {
      webPort = 8080;
      profiles = {
        inherited = {
          from = "web";
        };
        overridden = {
          from = "web";
          port = 9000;
        };
        unported = {
          from = "web";
          port = null;
        };
        zero = {
          from = "web";
          port = 0;
        };
        max = {
          from = "web";
          port = 65535;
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

  mcpLauncher = mkDsh (
    baseArgs
    // {
      mcpServers = {
        exa = {
          url = "https://mcp.exa.ai/mcp";
          headers."x-api-key" = "\${credential:EXA_API_KEY}";
        };
        local = {
          command = "npx";
          args = [
            "-y"
            null
            "server"
          ];
          env.TOKEN = "plain";
          env.DROP = null;
          cwd = "/tmp";
          enabled = false;
        };
        remove-me = {
          url = "http://127.0.0.1:1/mcp";
        };
        custom-id = {
          id = "my-id";
          url = "http://127.0.0.1:2/mcp";
          toolCallTimeoutMs = 1000;
          startupTimeoutMs = 2000;
          closeTimeoutMs = 3000;
          maxInstructionBytes = 4000;
          failOnStartupError = true;
          reconnect = {
            enabled = false;
            maxAttempts = 3;
          };
        };
      };
      profiles = {
        web = { };
        override = {
          from = "headless";
          mcpServers = {
            exa = {
              command = "exa-server";
              args = [ ];
              env = { };
              cwd = null;
            };
            remove-me = null;
            extra = {
              url = "http://127.0.0.1:3/mcp";
              headers."x-key" = "\${credential:EXTRA_KEY}";
              expandTemplates = false;
            };
          };
        };
        empty = {
          from = "headless";
          mcpServers = {
            exa = null;
            local = null;
            remove-me = null;
            custom-id = null;
          };
        };
      };
    }
  );

  agentsSourceA = pkgs.writeText "AGENTS-a.md" "# AGENTS A\n";
  agentsSourceB = pkgs.writeText "AGENTS-b.md" "# AGENTS B\n";
  agentsLauncher = mkDsh (
    baseArgs
    // {
      agentsMd = agentsSourceA;
    }
  );
  agentsLauncherB = mkDsh (
    baseArgs
    // {
      agentsMd = agentsSourceB;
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
      ${emptyProfilesLauncher}/bin/dsh \
      ${profilePortLauncher}/bin/dsh
    touch "$out"
  '';

  mcp =
    pkgs.runCommand "dsh-mcp-check"
      {
        nativeBuildInputs = [ pkgs.jq ];
      }
      ''
        ${pkgs.bash}/bin/bash ${./mcp.sh} \
          ${mcpLauncher.passthru.profiles.web.profile}/profile \
          ${mcpLauncher.passthru.profiles.override.profile}/profile \
          ${mcpLauncher.passthru.profiles.empty.profile}/profile
        touch "$out"
      '';

  web_url = pkgs.runCommand "dsh-web-url-check" { } ''
    ${pkgs.bash}/bin/bash ${./web_url.sh} ${launcher}/bin/dsh-web-url
    touch "$out"
  '';

  agents = pkgs.runCommand "dsh-agents-check" { } ''
    ${pkgs.bash}/bin/bash ${./agents.sh} \
      ${agentsLauncher}/bin/dsh \
      ${agentsLauncherB}/bin/dsh \
      ${launcher}/bin/dsh \
      ${agentsSourceA} \
      ${agentsSourceB}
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
