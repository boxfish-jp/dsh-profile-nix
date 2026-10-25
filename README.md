# dsh-profile-nix

[DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (`dsh`) の
プロファイルを Nix で組み立てる flake です。dsh 本体はこの flake ではビルドしません。
dsh は [llm-agents.nix](https://github.com/numtide/llm-agents.nix) などから用意できます。

この flake が担当するのは **プロファイルの構成**（`package.json` の
`dsh.profile.bundles` と、プラグインの入った `node_modules`）だけです。それ以外の設定は
これまで通りプロファイルの `cordis.patch.yml` に書いてください。
プラグインは、ビルド時に dsh CLI の `dsh plugin add` を使ってインストールされます。

## 動作環境

- Nix（flakes 環境）。
- `x86_64-linux` / `aarch64-linux` / `x86_64-darwin` / `aarch64-darwin`。
- `dsh` はこの flake の input ではなく、利用者が `bin/dsh` を持つ derivation として渡す。
- 動作確認済みの dsh は `0.2.0-rc.2`。

## 使い方

flake の input に追加します。

```nix
{
  inputs.dsh-profile-nix.url = "github:boxfish-jp/dsh-profile-nix";
  inputs.dsh-profile-nix.inputs.nixpkgs.follows = "nixpkgs";
}
```

```nix
{ pkgs, inputs, ... }:

let
  dsh = myDsh;
in
{
  environment.systemPackages = [
    (inputs.dsh-profile-nix.lib.mkDsh {
      inherit pkgs dsh;
      webPort = 3000;
      skills = [ ./skills ];
      plugins = [ myPlugin ];
      profiles = {
        web = { };
        headless = { };
      };
    })
  ];
}
```

`myDsh` は利用者が用意した `bin/dsh` を持つ derivation に、`myPlugin` はビルド済みの
プラグインツリーに置き換えてください。dsh は、たとえば
`inputs.llm-agents.packages.${pkgs.system}.dsh` で用意できます（llm-agents を使う場合は、
その input も追加してください）。

## mkDsh の引数

| 引数 | 既定 | 説明 |
| --- | --- | --- |
| `pkgs` | なし（必須） | nixpkgs のインスタンス。 |
| `dsh` | なし（必須） | `bin/dsh` を持つ derivation。 |
| `webPort` | `8080` | `from = "web"` のプロファイルへ既定で渡す `--port`。0〜65535。 |
| `skills` | `[ ]` | スキルのソース（path / string / derivation）のリスト。 |
| `plugins` | `[ ]` | ビルド済みプラグインツリー（derivation）のリスト。 |
| `profiles` | `{ web = { }; }` | プロファイル定義。 |
| `pnpm` | `pkgs.pnpm` | `dsh plugin add` 用。通常は上書きしません。 |

## プロファイル

`profiles` のキーがプロファイル名になります。`from` は dsh の shipped template 名で、
省略時はキー名です。

```nix
profiles = {
  web = {
    from = "web";            # 省略時はキーと同じ
    bundles = [ ];           # 追加で有効にする bundle 名
    plugins = [ ];           # このプロファイルだけの追加プラグイン
  };
  chat = {
    from = "web";            # キー名と違う shipped template も指定できます
  };
  headless = { };
};
```

既存の同名プロファイルが `$DSH_HOME/profiles` にある場合、初回に
`$DSH_HOME/profiles/<name>.dsh-nix-backup-<pid>` へ退避されます。

## プラグイン

`plugins` はビルド済みツリーの derivation のリストです。`source` や `config` は
受け取りません。derivation の構築には
[nix-node-build](https://github.com/boxfish-jp/nix-node-build) がおすすめです。

```nix
(inputs.dsh-profile-nix.lib.mkDsh {
  inherit pkgs dsh;
  plugins = [
    inputs.nix-node-build.lib.mkNodeApp {
      inherit pkgs;
      src = ./my-plugin;
      depsHash = "sha256-...";
    }
  ];
})
```

`nix-node-build` を使う場合は、別途 input に追加してください。

## スキル

`skills` を渡すと、Nix が `@dsh-nix/skills` という小さな bundle を作り、
各プロファイルにインストールされます。

```nix
(inputs.dsh-profile-nix.lib.mkDsh {
  inherit pkgs dsh;
  skills = [ ./skills ];
})
```

各要素は path / string / derivation を受け取ります。`SKILL.md` を持つディレクトリが
対象です。

## 設定（`cordis.patch.yml`）

プロファイルの構成は Nix が持ちますが、**行の設定はプロファイルの
`cordis.patch.yml`** に書きます。dsh の通常のワークフローと同じです。

```sh
$EDITOR "$DSH_HOME/profiles/web/cordis.patch.yml"
```

```yaml
# 既存行の設定を変えます（config は全置換）
- id: ui-theme
  config:
    fontSize: 18

# 行を無効化します
- id: tool-fs
  disabled: true

# bundle でないプラグインの行を足します
- insert:
    - id: my-plugin
      name: '@scope/my-plugin'
      config:
        greeting: hello
```

## web のポート

`webPort`（既定 8080）は、`from = "web"` のプロファイルにだけ既定値として
`--port` で渡されます。キー名が `web` でなくても `from = "web"` なら対象です
（例: `chat = { from = "web"; };`）。

```sh
dsh web                 # dsh web --port 8080
dsh web --port 9000     # dsh web --port 9000
dsh web --dump-config   # port は付けない
```

## 起動時のディスパッチ

`dsh` ラッパーが管理プロファイルとして扱うのは、**先頭引数**がプロファイル名
（`dsh <name> ...`）か、`--profile` / `--profile=` で指定した名前が `profiles`
のキーと一致する場合だけです。

```sh
dsh web --patch user.yml   # web を materialize してから実 dsh へ
dsh --patch user.yml web   # 先頭が --patch なので、そのまま実 dsh へ渡る
```

`profiles` に無い名前は、そのまま実 dsh へ渡されます。
