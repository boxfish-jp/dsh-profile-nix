{ pkgs }:
pkgs.writeShellApplication {
  name = "dsh-web-url";
  runtimeInputs = [ pkgs.coreutils ];
  text = builtins.readFile ./web_url.sh;
}
