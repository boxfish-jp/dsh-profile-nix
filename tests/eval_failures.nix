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
