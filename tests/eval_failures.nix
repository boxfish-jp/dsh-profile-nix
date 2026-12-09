{ pkgs, mkDsh }:
let
  inherit (pkgs) lib;

  fakeDsh = pkgs.writeShellScriptBin "dsh" "";

  dummyPackage = pkgs.runCommand "dummy-plugin" { } ''
    mkdir -p "$out"
    printf '{"name":"dummy","version":"0.0.0"}\n' > "$out/package.json"
  '';

  dummySkill = pkgs.runCommand "dummy-skill" { } ''
    mkdir -p "$out/dummy"
    printf '%s\n' '---' 'name: dummy' 'description: Dummy skill.' '---' > "$out/dummy/SKILL.md"
  '';

  mkLauncher =
    extra:
    mkDsh (
      {
        inherit pkgs;
        dsh = fakeDsh;
        pnpm = null;
      }
      // extra
    );

  evaluates = expression: (builtins.tryEval expression.drvPath).success;

  expectFailure = name: expression: {
    inherit name;
    ok = !(evaluates expression);
  };

  expectSuccess = name: expression: {
    inherit name;
    ok = evaluates expression;
  };

  cases = [
    (expectSuccess "a valid configuration evaluates" (mkLauncher {
      plugins = [ dummyPackage ];
    }))
    (expectSuccess "a profile name with a dot evaluates" (mkLauncher {
      profiles = {
        "web.1" = { };
      };
    }))
    (expectSuccess "a profile name with an at sign evaluates" (mkLauncher {
      profiles = {
        "@scope" = { };
      };
    }))
    (expectSuccess "a profile name with an underscore and a hyphen evaluates" (mkLauncher {
      profiles = {
        "a_b-c" = { };
      };
    }))
    (expectSuccess "an empty profiles attribute set evaluates" (mkLauncher {
      profiles = { };
    }))
    (expectSuccess "webPort 0 evaluates" (mkLauncher {
      webPort = 0;
    }))
    (expectSuccess "webPort 65535 evaluates" (mkLauncher {
      webPort = 65535;
    }))
    (expectSuccess "webPort null evaluates" (mkLauncher {
      webPort = null;
    }))
    (expectSuccess "a web profile port of null evaluates" (mkLauncher {
      profiles = {
        web = {
          port = null;
        };
      };
    }))
    (expectSuccess "a web profile port of 0 evaluates" (mkLauncher {
      profiles = {
        web = {
          port = 0;
        };
      };
    }))
    (expectSuccess "a web profile port of 65535 evaluates" (mkLauncher {
      profiles = {
        web = {
          port = 65535;
        };
      };
    }))
    (expectSuccess "valid mcp servers evaluate" (mkLauncher {
      mcpServers = {
        exa = {
          url = "https://mcp.exa.ai/mcp";
          headers."x-api-key" = "\${credential:EXA_API_KEY}";
        };
        local = {
          command = "npx";
          args = [
            "-y"
            "server"
          ];
          env.TOKEN = "plain";
          enabled = false;
        };
      };
    }))
    (expectSuccess "a path skill source evaluates" (mkLauncher {
      skills = [ ./fixtures/skills-one ];
    }))
    (expectSuccess "a string skill source evaluates" (mkLauncher {
      skills = [ (toString ./fixtures/skills-one) ];
    }))
    (expectSuccess "a derivation skill source evaluates" (mkLauncher {
      skills = [ dummySkill ];
    }))
    (expectFailure "a plugin that is not a derivation fails evaluation" (mkLauncher {
      plugins = [ 1 ];
    }))
    (expectFailure "plugins that are not a list fail evaluation" (mkLauncher {
      plugins = "x";
    }))
    (expectFailure "profiles that are not an attribute set fail evaluation" (mkLauncher {
      profiles = [ ];
    }))
    (expectFailure "a profile entry that is not an attribute set fails evaluation" (mkLauncher {
      profiles = {
        web = "x";
      };
    }))
    (expectFailure "a profile name with a slash fails evaluation" (mkLauncher {
      profiles = {
        "web/x" = { };
      };
    }))
    (expectFailure "a profile name with a space fails evaluation" (mkLauncher {
      profiles = {
        "web x" = { };
      };
    }))
    (expectFailure "a profile name of dot fails evaluation" (mkLauncher {
      profiles = {
        "." = { };
      };
    }))
    (expectFailure "a profile name of dot dot fails evaluation" (mkLauncher {
      profiles = {
        ".." = { };
      };
    }))
    (expectFailure "a profile name of node_modules fails evaluation" (mkLauncher {
      profiles = {
        node_modules = { };
      };
    }))
    (expectFailure "an empty profile name fails evaluation" (mkLauncher {
      profiles = {
        "" = { };
      };
    }))
    (expectFailure "a profile from that is not a string fails evaluation" (mkLauncher {
      profiles = {
        web = {
          from = 1;
        };
      };
    }))
    (expectFailure "profile bundles that are not a list fail evaluation" (mkLauncher {
      profiles = {
        web = {
          bundles = "x";
        };
      };
    }))
    (expectFailure "profile bundles that contain a non-string fail evaluation" (mkLauncher {
      profiles = {
        web = {
          bundles = [ 1 ];
        };
      };
    }))
    (expectFailure "profile plugins that are not a list fail evaluation" (mkLauncher {
      profiles = {
        web = {
          plugins = 1;
        };
      };
    }))
    (expectFailure "a profile plugin that is not a derivation fails evaluation" (mkLauncher {
      profiles = {
        web = {
          plugins = [ 1 ];
        };
      };
    }))
    (expectFailure "webPort -1 fails evaluation" (mkLauncher {
      webPort = -1;
    }))
    (expectFailure "webPort 65536 fails evaluation" (mkLauncher {
      webPort = 65536;
    }))
    (expectFailure "a non-integer webPort fails evaluation" (mkLauncher {
      webPort = "8080";
    }))
    (expectFailure "a profile port on a non-web profile fails evaluation" (mkLauncher {
      profiles = {
        headless = {
          port = 8080;
        };
      };
    }))
    (expectFailure "a null profile port on a non-web profile fails evaluation" (mkLauncher {
      profiles = {
        headless = {
          port = null;
        };
      };
    }))
    (expectFailure "a profile port below 0 fails evaluation" (mkLauncher {
      profiles = {
        web = {
          port = -1;
        };
      };
    }))
    (expectFailure "a profile port above 65535 fails evaluation" (mkLauncher {
      profiles = {
        web = {
          port = 65536;
        };
      };
    }))
    (expectFailure "a non-integer profile port fails evaluation" (mkLauncher {
      profiles = {
        web = {
          port = "8080";
        };
      };
    }))
    (expectFailure "mcpServers that are not an attribute set fail evaluation" (mkLauncher {
      mcpServers = "x";
    }))
    (expectFailure "profile mcpServers that are not an attribute set fail evaluation" (mkLauncher {
      profiles = {
        web = {
          mcpServers = "x";
        };
      };
    }))
    (expectFailure "an mcp server that is not an attribute set fails evaluation" (mkLauncher {
      mcpServers = {
        exa = "x";
      };
    }))
    (expectFailure "an mcp server with both url and command fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "https://mcp.exa.ai/mcp";
          command = "exa";
        };
      };
    }))
    (expectFailure "an mcp server without url or command fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          enabled = true;
        };
      };
    }))
    (expectFailure "an mcp server name with a space fails evaluation" (mkLauncher {
      mcpServers = {
        "bad name" = {
          url = "http://127.0.0.1/mcp";
        };
      };
    }))
    (expectFailure "an empty mcp server name fails evaluation" (mkLauncher {
      mcpServers = {
        "" = {
          url = "http://127.0.0.1/mcp";
        };
      };
    }))
    (expectFailure "an mcp server name longer than 32 characters fails evaluation" (mkLauncher {
      mcpServers = {
        "123456789012345678901234567890123" = {
          url = "http://127.0.0.1/mcp";
        };
      };
    }))
    (expectFailure "an unknown mcp server field fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          port = 1;
        };
      };
    }))
    (expectFailure "duplicate mcp server ids fail evaluation" (mkLauncher {
      mcpServers = {
        first = {
          id = "same";
          url = "http://127.0.0.1:1/mcp";
        };
        second = {
          id = "same";
          url = "http://127.0.0.1:2/mcp";
        };
      };
    }))
    (expectFailure "an mcp url that is not a string fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = 1;
        };
      };
    }))
    (expectFailure "mcp headers that are not strings fail evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          headers.x = 1;
        };
      };
    }))
    (expectFailure "mcp args that are not a string list fail evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          command = "exa";
          args = [ 1 ];
        };
      };
    }))
    (expectFailure "an mcp enabled that is not a boolean fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          enabled = "yes";
        };
      };
    }))
    (expectFailure "an mcp timeout that is not an integer fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          toolCallTimeoutMs = "1000";
        };
      };
    }))
    (expectFailure "mcp reconnect that is not an attribute set fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          reconnect = true;
        };
      };
    }))
    (expectFailure "an unknown mcp field with a null value fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          bogus = null;
        };
      };
    }))
    (expectFailure "an mcp enabled of null fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          enabled = null;
        };
      };
    }))
    (expectFailure "an mcp id of null fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "http://127.0.0.1/mcp";
          id = null;
        };
      };
    }))
    (expectFailure "an mcp url of the empty string fails evaluation" (mkLauncher {
      mcpServers = {
        exa = {
          url = "";
        };
      };
    }))
    (expectSuccess "a 32 character server name evaluates" (mkLauncher {
      mcpServers = {
        "abcdefghijklmnopqrstuvwxyz123456" = {
          url = "http://127.0.0.1/mcp";
        };
      };
    }))
    (expectSuccess "an mcp cwd of null evaluates" (mkLauncher {
      mcpServers = {
        exa = {
          command = "exa";
          cwd = null;
        };
      };
    }))
    (expectFailure "an invalid webPort fails with an empty profiles set" (mkLauncher {
      webPort = "8080";
      profiles = { };
    }))
    (expectFailure "an invalid webPort fails without a web profile" (mkLauncher {
      webPort = 70000;
      profiles = {
        headless = { };
      };
    }))
    (expectFailure "an invalid webPort fails when every web profile sets a port" (mkLauncher {
      webPort = -1;
      profiles = {
        web = {
          port = 3000;
        };
      };
    }))
    (expectFailure "an invalid global mcpServers fails with an empty profiles set" (mkLauncher {
      mcpServers = "x";
      profiles = { };
    }))
    (expectSuccess "a path agentsMd evaluates" (mkLauncher {
      agentsMd = ./fixtures/single-skill/SKILL.md;
    }))
    (expectFailure "agentsMd of 1 fails evaluation" (mkLauncher {
      agentsMd = 1;
    }))
    (expectFailure "skills that are not a list fail evaluation" (mkLauncher {
      skills = "x";
    }))
    (expectFailure "a skill source of 1 fails evaluation" (mkLauncher {
      skills = [ 1 ];
    }))
    (expectFailure "a null skill source fails evaluation" (mkLauncher {
      skills = [ null ];
    }))
  ];

  failed = builtins.filter (case: !case.ok) cases;
  report = lib.concatMapStringsSep "\n" (case: "  - ${case.name}") failed;
in
pkgs.runCommand "dsh-eval-check" { } ''
  if [ ${toString (builtins.length failed)} -ne 0 ]; then
    printf 'dsh: unexpected evaluation results:\n%s\n' ${lib.escapeShellArg report} >&2
    exit 1
  fi
  touch "$out"
''
