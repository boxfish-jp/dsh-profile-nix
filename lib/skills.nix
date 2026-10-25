{
  pkgs,
  skills,
}:
assert builtins.isList skills;
let
  inherit (pkgs) lib;
  hasSkills = skills != [ ];

  skillSources = map (source: {
    path =
      if builtins.isPath source then
        pkgs.lib.cleanSourceWith {
          src = source;
          name = baseNameOf (toString source);
          filter = pkgs.lib.cleanSourceFilter;
        }
      else if builtins.isString source then
        pkgs.lib.cleanSourceWith {
          src = /. + source;
          name = baseNameOf source;
          filter = pkgs.lib.cleanSourceFilter;
        }
      else
        source;
    rootName =
      if builtins.isPath source then
        baseNameOf (toString source)
      else if builtins.isString source then
        baseNameOf source
      else
        baseNameOf (toString source);
  }) skills;

  root =
    if !hasSkills then
      null
    else
      pkgs.runCommand "dsh-skills" { } ''
        mkdir -p "$out"
        sources=(${pkgs.lib.escapeShellArgs (map (source: toString source.path) skillSources)})
        root_names=(${pkgs.lib.escapeShellArgs (map (source: source.rootName) skillSources)})
        for index in "''${!sources[@]}"; do
          source="''${sources[$index]}"
          root_name="''${root_names[$index]}"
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

  bundle =
    if !hasSkills then
      null
    else
      pkgs.runCommand "dsh-nix-skills" { } ''
        mkdir -p "$out"
        cat > "$out/package.json" <<'EOF'
        {
          "name": "@dsh-nix/skills",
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
                providerName: dsh-nix
                includeDefaultRoots: false
                watch: false
                customSkillDirs:
                  - ${root}
        EOF
      '';
in
{
  inherit root bundle;
}
