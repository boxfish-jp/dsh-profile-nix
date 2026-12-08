{ pkgs, agentsMd }:
let
  isDerivation = value: builtins.isAttrs value && (value.type or null) == "derivation";
in
if agentsMd == null then
  null
else if builtins.isPath agentsMd then
  pkgs.writeText "dsh-AGENTS.md" (builtins.readFile agentsMd)
else if builtins.isString agentsMd then
  pkgs.writeText "dsh-AGENTS.md" (builtins.readFile (/. + agentsMd))
else if isDerivation agentsMd then
  agentsMd
else
  throw "dsh agentsMd: expected a path, string, or derivation"
