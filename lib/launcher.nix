{
  pkgs,
  dsh,
  agentsMdFile,
  profiles,
}:
let
  inherit (pkgs) lib;

  realDsh = lib.getExe' dsh "dsh";

  storeCases = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      name: info:
      "${lib.escapeShellArg name}) printf '%s\\n' ${lib.escapeShellArg "${info.profile}/profile"} ;;"
    ) profiles
  );

  portCases = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      name: info:
      lib.optionalString (info.port != null) (
        "${lib.escapeShellArg name}) printf '%s\\n' ${toString info.port} ;;"
      )
    ) profiles
  );
in
pkgs.writeShellApplication {
  name = "dsh";
  runtimeInputs = [ pkgs.coreutils ];
  text = ''
    real_dsh=${lib.escapeShellArg realDsh}
    agents_md=${lib.escapeShellArg (if agentsMdFile == null then "" else toString agentsMdFile)}

    store_for() {
      case "$1" in
    ${storeCases}
        *) return 1 ;;
      esac
    }

    port_for() {
      case "$1" in
    ${portCases}
        *) return 1 ;;
      esac
    }

    install_agents() {
      local home="''${DSH_HOME:-''${HOME:-}/.dsh}"
      local target="$home/AGENTS.md"
      local stamp="$home/.dsh-nix-agents-stamp"
      local managed

      [ -n "$agents_md" ] || return 0

      if [ ! -f "$agents_md" ]; then
        printf 'dsh: agentsMd is not a file: %s\n' "$agents_md" >&2
        return 1
      fi

      if [ -e "$home" ] && [ ! -d "$home" ]; then
        printf 'dsh: DSH_HOME is not a directory: %s\n' "$home" >&2
        return 1
      fi

      mkdir -p "$home" || return 1

      if [ -f "$stamp" ]; then
        managed=$(cat "$stamp" 2>/dev/null || true)
        if [ -L "$target" ] && [ "$(readlink "$target")" = "$managed" ]; then
          if [ "$managed" = "$agents_md" ]; then
            return 0
          fi
        elif [ -e "$target" ] || [ -L "$target" ]; then
          printf 'dsh: %s is not the AGENTS.md managed by dsh-profile-nix\n' "$target" >&2
          printf 'dsh: move or remove it and %s, then retry\n' "$stamp" >&2
          return 1
        fi
      elif [ -e "$target" ] || [ -L "$target" ]; then
        printf 'dsh: %s already exists and is not managed by dsh-profile-nix\n' "$target" >&2
        printf 'dsh: move or remove it, or set agentsMd = null, then retry\n' >&2
        return 1
      fi

      rm -f "$target" || return 1
      ln -s "$agents_md" "$target" || return 1
      printf '%s\n' "$agents_md" > "$stamp" || return 1
    }

    has_port() {
      local argument
      for argument in "$@"; do
        [ "$argument" = "--" ] && return 1
        case "$argument" in
          --port | --port=*) return 0 ;;
        esac
      done
      return 1
    }

    has_dump() {
      local argument
      for argument in "$@"; do
        [ "$argument" = "--" ] && return 1
        case "$argument" in
          --dump-*) return 0 ;;
        esac
      done
      return 1
    }

    materialize() {
      local name=$1
      local store=$2
      local home="''${DSH_HOME:-''${HOME:-}/.dsh}"
      local target="$home/profiles/$name"
      local stamp="$target/.dsh-nix-stamp"
      local saved_patch=""
      local saved_compat=""
      local backup=""

      if [ "$(cat "$stamp" 2>/dev/null || true)" = "$store" ]; then
        return 0
      fi

      mkdir -p "$home/profiles" || return 1

      if [ -e "$target" ] && [ ! -f "$stamp" ]; then
        backup="$target.dsh-nix-backup-$$"
        mv "$target" "$backup" || return 1
        if [ -f "$backup/cordis.patch.yml" ]; then
          saved_patch="$backup/cordis.patch.yml"
        fi
        if [ -f "$backup/compatibility.json" ]; then
          saved_compat="$backup/compatibility.json"
        fi
      fi

      mkdir -p "$target" || return 1
      rm -f "$target/package.json" "$target/pnpm-workspace.yaml" "$target/cordis.yml" || return 1
      cp "$store/package.json" "$target/package.json" || return 1
      if [ -f "$store/pnpm-workspace.yaml" ]; then
        cp "$store/pnpm-workspace.yaml" "$target/pnpm-workspace.yaml" || return 1
      fi
      if [ -n "$saved_patch" ]; then
        cp "$saved_patch" "$target/cordis.patch.yml" || return 1
      fi
      if [ ! -f "$target/cordis.patch.yml" ]; then
        printf '[]\n' > "$target/cordis.patch.yml" || return 1
      fi
      if [ -n "$saved_compat" ]; then
        cp "$saved_compat" "$target/compatibility.json" || return 1
      fi

      chmod u+w "$target/package.json" "$target/cordis.patch.yml" 2>/dev/null || true
      if [ -f "$target/pnpm-workspace.yaml" ]; then
        chmod u+w "$target/pnpm-workspace.yaml" 2>/dev/null || true
      fi

      rm -rf "$target/node_modules" || return 1
      ln -s "$store/node_modules" "$target/node_modules" || return 1
      printf '%s\n' "$store" > "$stamp" || return 1
    }

    args=("$@")
    case "''${args[0]:-}" in
      "" | plugin | --help | --version | -h | -V)
        exec "$real_dsh" "''${args[@]}"
        ;;
      --profile)
        profile="''${args[1]:-}"
        rest=("''${args[@]:2}")
        form=profile
        ;;
      --profile=*)
        profile="''${args[0]#--profile=}"
        rest=("''${args[@]:1}")
        form=equals
        ;;
      -*)
        exec "$real_dsh" "''${args[@]}"
        ;;
      *)
        profile="''${args[0]}"
        rest=("''${args[@]:1}")
        form=bare
        ;;
    esac

    if [ -z "$profile" ]; then
      exec "$real_dsh" "''${args[@]}"
    fi

    if ! store=$(store_for "$profile"); then
      exec "$real_dsh" "''${args[@]}"
    fi

    if ! install_agents; then
      printf 'dsh: failed to install AGENTS.md\n' >&2
      exit 1
    fi

    if ! materialize "$profile" "$store"; then
      printf 'dsh: failed to materialize profile %s\n' "$profile" >&2
      exit 1
    fi

    if ! has_dump "''${rest[@]}" && ! has_port "''${rest[@]}" && port=$(port_for "$profile"); then
      injected=()
      inserted=0
      for argument in "''${rest[@]}"; do
        if [ "$inserted" -eq 0 ] && [ "$argument" = "--" ]; then
          injected+=(--port "$port" --)
          inserted=1
        else
          injected+=("$argument")
        fi
      done
      if [ "$inserted" -eq 0 ]; then
        injected+=(--port "$port")
      fi
      set -- "''${injected[@]}"
    else
      set -- "''${rest[@]}"
    fi

    case "$form" in
      profile) exec "$real_dsh" --profile "$profile" "$@" ;;
      equals) exec "$real_dsh" --profile="$profile" "$@" ;;
      bare) exec "$real_dsh" "$profile" "$@" ;;
    esac
  '';
}
