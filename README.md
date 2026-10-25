# dsh-plugins-nix

[DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (`dsh`) の
プロファイルを Nix で組み立てる flake。dsh 本体はこの flake ではビルドせず、
利用者が `dsh` を渡す。

Nix が担当するのは **プロファイルの構成**（`package.json` の
`dsh.profile.bundles` と、プラグインの入った `node_modules`）だけ。行の設定は
これまで通りプロファイルの `cordis.patch.yml` に書く。プラグインのインストールは
ビルド時に dsh CLI の `dsh plugin add` が行う。

## 使い方

flake の input に追加する。

```nix
{
  inputs.dsh-plugins.url = "github:your-name/dsh-plugins-nix";
  inputs.dsh-plugins.inputs.nixpkgs.follows = "nixpkgs";
}
```

```nix
{ pkgs, inputs, ... }:

let
  dsh = inputs.llm-agents.packages.${pkgs.system}.dsh;
in
{
  environment.systemPackages = [
    (inputs.dsh-plugins.lib.mkDsh {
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

## プロファイル

`profiles` のキーがプロファイル名になる。`dsh web` と
`dsh --profile web` は、その名前の管理プロファイルを起動する。

```nix
profiles = {
  web = {
    from = "web";            # 省略時はキーと同じ
    bundles = [ ];           # 追加で有効にする bundle 名
    plugins = [ ];           # このプロファイルだけの追加プラグイン
  };
  headless = { };
};
```

- `from` は shipped template（`web` / `headless` / `acp` / `sdk` /
  `sdk-minimal`）を指す。`--from-default-profile` で初期化される。
- キーが shipped 名と同じで `from` も同じ場合、dsh の自動初期化
  （`dsh --profile <name>`）を使う。
- `bundles` は `dsh.profile.bundles` に追記される。dsh 本体に同梱された
  optional bundle（`@deepseek-ai/dsh-experimental-*` など）を有効にするときに使う。
- `plugins` は共通の `plugins` に追加される。

`dsh headless` のように、`profiles` に無いプロファイルは本物の dsh へそのまま
渡される（Nix の設定は適用されない）。

## プラグイン

`plugins` は**ビルド済みツリーの derivation のリスト**。`source` や `config` は
受け取らない。

```nix
(inputs.dsh-plugins.lib.mkDsh {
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

ビルド時に各プラグインが `dsh plugin --profile <name> --offline add
link:<tree>` でインストールされる。

- `dsh.bundle.patch` を持つプラグインは bundle として
  `dsh.profile.bundles` に自動登録され、その patch が起動時に適用される。
- 持たないプラグインは依存としてインストールされるだけで、行は自動では入らない。
  使うときは `cordis.patch.yml` に `insert` を書く。
- `link:` ではプラグインのツリーが store のまま参照される。pnpm は
  プロファイルの `node_modules/<plugin>` にツリーへの symlink を置くので、
  パッケージ内の `node_modules`（推移依存含む）がそのまま使われる。
- `--offline` でインストールするが、`link:` はツリーを参照するだけなので、
  依存がツリー内で完結していない場合はビルドは成功するが起動時に失敗する。

## スキル

`skills` を渡すと、Nix が `@dsh-nix/skills` という小さな bundle を作り、
各プロファイルにインストールする。

```nix
(inputs.dsh-plugins.lib.mkDsh {
  inherit pkgs dsh;
  skills = [
    ./skills
    inputs.imozuru
  ];
})
```

bundle の patch は `id: skill-nix` で `@deepseek-ai/dsh-skill-filesystem` を
insert する。`cordis.patch.yml` からこの行を上書き・無効化できる。

スキルのソースは再帰的に探索され、`SKILL.md` を持つディレクトリだけが対象。
`.git` と `node_modules` は探索しない。次の場合はビルドが失敗する。

- ソースの中に `SKILL.md` が1つもない
- 異なるスキルディレクトリが同じ basename を持つ

## 設定（`cordis.patch.yml`）

プロファイルの構成は Nix が持つが、**行の設定はプロファイルの
`cordis.patch.yml`** に書く。dsh の通常のワークフローと同じ。

```sh
$EDITOR "$DSH_HOME/profiles/web/cordis.patch.yml"
```

```yaml
# 既存行の設定を変える（config は全置換）
- id: ui-theme
  config:
    fontSize: 18

# 行を無効化する
- id: tool-fs
  disabled: true

# bundle でないプラグインの行を足す
- insert:
    - id: my-plugin
      name: '@scope/my-plugin'
      config:
        greeting: hello
```

層の順序は bundle → プロファイルの `cordis.patch.yml` →
`$DSH_HOME/cordis.patch.yml` → `--patch`。後勝ち。
`config` は deep merge されないので、必要なキーは全部書く。
`!!js` も普通に使える。

## web のポート

`webPort`（既定 8080）は、`from = "web"` のプロファイルにだけ既定値として
`--port` で渡される。ユーザーが `--port` を指定した場合はそちらが優先される。

```sh
dsh web                 # dsh web --port 8080
dsh web --port 9000     # dsh web --port 9000
dsh web --dump-config   # port は付けない
```

## 動作

```sh
dsh web                 # 管理プロファイル web を materialize して起動
dsh headless "task"     # profiles に無ければ本物の dsh へ
dsh plugin add ...      # そのまま本物の dsh へ
dsh web --dump-config   # 管理プロファイルの合成結果
```

管理プロファイルは `$DSH_HOME/profiles/<name>` に materialize される。

- `package.json` と `pnpm-workspace.yaml` は store からコピー。
- `node_modules` は store のプロファイルへの symlink。
- `cordis.patch.yml` はユーザー所有。無ければ `[]` を作るだけで、既存の内容は
  再ビルドでも保持する。
- 初回だけ、既存の同名プロファイルを
  `<name>.dsh-nix-backup-<pid>` に退避し、`cordis.patch.yml` と
  `compatibility.json` を引き継ぐ。
- `--dump-default-config` など dump 系には port を付けない。

管理プロファイルでは `dsh plugin add` は使えない（`node_modules` が read-only）。
プラグインの追加は Nix の `plugins` に書く。プロファイルを Nix の管理外に
戻したい場合は、退避したバックアップを使う。

## 現在の範囲

- `profiles` の `from` は shipped template を想定。base-backed のカスタム
  プロファイルは対象外。
- 行の config を Nix の attrset で書く API は提供しない。`cordis.patch.yml`
  に書く。
- plugin の `config` を Nix から渡す API は提供しない。同じく
  `cordis.patch.yml` に書く。
- プロファイルの `compatibility.json` は Nix では管理しない。初回 materialize
  時に既存のものを引き継ぐ。

## 検証

```sh
nix flake check
```
