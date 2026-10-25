{ pkgs, mkDsh }:
let
  inherit (pkgs) lib;

  fakeDsh = pkgs.writeShellScriptBin "dsh" "";

  dummyPackage = pkgs.runCommand "dummy-plugin" { } ''
    mkdir -p "$out"
    printf '{"name":"dummy","version":"0.0.0"}\n' > "$out/package.json"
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
    (expectSuccess "valid configuration evaluates" (mkLauncher {
      plugins = [ dummyPackage ];
    }))
    (expectFailure "plugin is not a derivation" (mkLauncher {
      plugins = [ 1 ];
    }))
    (expectFailure "plugins is not a list" (mkLauncher {
      plugins = "x";
    }))
    (expectFailure "profiles is not an attribute set" (mkLauncher {
      profiles = [ ];
    }))
    (expectFailure "profile entry is not an attribute set" (mkLauncher {
      profiles = {
        web = "x";
      };
    }))
    (expectFailure "profile name contains a slash" (mkLauncher {
      profiles = {
        "web/x" = { };
      };
    }))
    (expectFailure "profile name contains a space" (mkLauncher {
      profiles = {
        "web x" = { };
      };
    }))
    (expectFailure "profile from is not a string" (mkLauncher {
      profiles = {
        web = {
          from = 1;
        };
      };
    }))
    (expectFailure "profile bundles is not a list" (mkLauncher {
      profiles = {
        web = {
          bundles = "x";
        };
      };
    }))
    (expectFailure "profile bundles contains a non-string" (mkLauncher {
      profiles = {
        web = {
          bundles = [ 1 ];
        };
      };
    }))
    (expectFailure "profile plugins is not a list" (mkLauncher {
      profiles = {
        web = {
          plugins = 1;
        };
      };
    }))
    (expectFailure "profile plugin is not a derivation" (mkLauncher {
      profiles = {
        web = {
          plugins = [ 1 ];
        };
      };
    }))
    (expectFailure "webPort is negative" (mkLauncher {
      webPort = -1;
    }))
    (expectFailure "webPort is above the port range" (mkLauncher {
      webPort = 65536;
    }))
    (expectFailure "webPort is not an integer" (mkLauncher {
      webPort = "8080";
    }))
    (expectFailure "skills is not a list" (mkLauncher {
      skills = "x";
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
