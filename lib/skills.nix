{
  pkgs,
  skills,
}:
assert builtins.isList skills;
let
  inherit (pkgs) lib;
  hasSkills = skills != [ ];

  isDerivation = source: builtins.isAttrs source && (source.type or null) == "derivation";

  invalidSource = throw "dsh skills: each entry must be a path, string, or derivation";

  sourcePath =
    source:
    if builtins.isPath source then
      lib.cleanSourceWith {
        src = source;
        name = baseNameOf (toString source);
        filter = lib.cleanSourceFilter;
      }
    else if builtins.isString source then
      lib.cleanSourceWith {
        src = /. + source;
        name = baseNameOf source;
        filter = lib.cleanSourceFilter;
      }
    else if isDerivation source then
      source
    else
      invalidSource;

  sourceName =
    source:
    if builtins.isPath source then
      baseNameOf (toString source)
    else if builtins.isString source then
      baseNameOf source
    else if isDerivation source then
      baseNameOf (toString source)
    else
      invalidSource;

  skillSources = map (source: {
    path = sourcePath source;
    rootName = sourceName source;
  }) skills;

  discover = pkgs.writeShellScript "dsh-skills-discover" ''
    set -euo pipefail

    out=$1
    shift

    mkdir -p "$out"

    while [ "$#" -gt 0 ]; do
      source=$1
      root_name=$2
      shift 2
      found=0
      while IFS= read -r skill_md; do
        skill_dir=$(dirname "$skill_md")
        if [ "$skill_md" = "$source/SKILL.md" ]; then
          skill_name=$root_name
        else
          skill_name=$(basename "$skill_dir")
        fi
        if [ -L "$out/$skill_name" ]; then
          echo "dsh: duplicate skill directory name '$skill_name' (at $skill_dir)" >&2
          exit 1
        fi
        ln -s "$skill_dir" "$out/$skill_name"
        found=$((found + 1))
      done < <(${pkgs.findutils}/bin/find "$source" \
        \( -name .git -o -name node_modules \) -prune -o \
        -type f -name SKILL.md -print)
      if [ "$found" -eq 0 ]; then
        echo "dsh: no SKILL.md found under $source" >&2
        exit 1
      fi
    done
  '';

  root =
    if !hasSkills then
      null
    else
      pkgs.runCommand "dsh-skills" { } ''
        ${discover} "$out" ${
          lib.escapeShellArgs (
            lib.concatMap (source: [
              (toString source.path)
              source.rootName
            ]) skillSources
          )
        }
      '';

  bundle =
    if !hasSkills then
      null
    else
      pkgs.runCommand "mkdsh-nix-skills" { } ''
        mkdir -p "$out"
        cat > "$out/package.json" <<'EOF'
        {
          "name": "@mkdsh-nix/skills",
          "version": "0.0.0",
          "private": true,
          "dsh": { "bundle": { "patch": "./cordis.patch.yml" } }
        }
        EOF
        cat > "$out/cordis.patch.yml" <<EOF
        - insert:
            - id: skill-nix
              name: '@deepseek-ai/dsh-skill-filesystem'
              config:
                providerName: mkdsh-nix
                includeDefaultRoots: false
                watch: false
                customSkillDirs:
                  - ${root}
        EOF
      '';
in
{
  inherit
    root
    bundle
    discover
    ;
}
