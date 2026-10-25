{ pkgs }:
let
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
in
{
  standalone = builtPlugin "standalone" ./fixtures/plugin-standalone "";
  bundle = builtPlugin "bundle" ./fixtures/plugin-bundle "";
  deps = builtPlugin "deps" ./fixtures/plugin-deps "";
}
