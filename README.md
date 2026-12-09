# dsh-profile-nix

[DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (`dsh`) の
プロファイルを Nix で組み立てる flake です。dsh 本体はこの flake ではビルドしません。
dsh は [llm-agents.nix](https://github.com/numtide/llm-agents.nix) などから用意できます。

この flake が担当するのは **プロファイルの構成**（`package.json` の
`dsh.profile.bundles` と、プラグインの入った `node_modules`）と、
**`$DSH_HOME/AGENTS.md` の配置**です。それ以外の設定は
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
| `webPort` | `null` | `from = "web"` のプロファイルへ既定で渡す `--port`。`null` なら付けない。0〜65535。 |
| `mcpServers` | `{ }` | MCP サーバーの宣言。 |
| `agentsMd` | `null` | `$DSH_HOME/AGENTS.md` として管理する指示ファイル（path / string / derivation）。既存の管理外ファイルがあれば起動時にエラー。 |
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
    port = 9000;             # from = "web" のときだけ。省略時は webPort
    mcpServers = { };        # このプロファイル用の MCP サーバー
  };
  chat = {
    from = "web";            # キー名と違う shipped template も指定できます
  };
  headless = { };
};
```

`port` は `from = "web"` のプロファイルにだけ指定できます。`null` ならその
プロファイルには `--port` を付けません。`from = "web"` 以外では、`null` も含めて
`port` の指定そのものがエラーです。

`mcpServers` はグローバルの宣言に重ねられます（マージ規則は [MCP サーバー](#mcp-サーバー) を参照）。

既存の同名プロファイルが `$DSH_HOME/profiles` にある場合、初回に
`$DSH_HOME/profiles/<name>.dsh-nix-backup-<pid>` へ退避されます。

## web のポート

`webPort`（既定 `null`）は、`from = "web"` のプロファイルへ渡す `--port` の既定値です。

- `webPort = null`: `--port` を付けず、dsh の既定に任せます。
- `webPort = 8080`: 対象のプロファイルに `--port 8080` を付けます。
- `profiles.<name>.port = 9000`: そのプロファイルだけ上書きします。
- `profiles.<name>.port = null`: そのプロファイルには付けません。

キー名が `web` でなくても `from = "web"` なら対象です（例: `chat = { from = "web"; };`）。
`from = "web"` 以外では、`null` も含めて `port` の指定そのものがエラーです。

```sh
dsh web                 # webPort が null なら port なし
dsh web --port 9000     # 明示した port が優先
dsh web --dump-config   # port は付けない
```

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

## MCP サーバー

`mcpServers` に MCP サーバーを宣言すると、Nix が `@dsh-nix/mcp` という bundle を作り、
サーバーがあるプロファイルにだけインストールします。

```nix
(inputs.dsh-profile-nix.lib.mkDsh {
  inherit pkgs dsh;
  mcpServers = {
    exa = {
      url = "https://mcp.exa.ai/mcp";
      headers."x-api-key" = "\${credential:EXA_API_KEY}";
    };
    local = {
      command = "npx";
      args = [ "-y" "@modelcontextprotocol/server-github" ];
    };
  };
})
```

`url` か `command` のちょうど一方を指定します。`url` は Streamable HTTP、`command` は
stdio 接続になります。`headers` は `url`、`args` / `env` / `cwd` は `command` と組み合わせます。

プロファイル側の `mcpServers` はグローバルの同名エントリを丸ごと置き換えます。
部分マージはしません。プロファイル側で `null` を指定すると、そのサーバーを外します。

```nix
profiles.sandbox = {
  from = "web";
  mcpServers = {
    browser = { url = "http://127.0.0.1:3000/mcp"; };
    exa = null;
  };
};
```

`${credential:...}` を含む設定では、`expandTemplates` が自動で有効になります
（明示すれば上書きできます）。MCP サーバーが1つも無いプロファイルには bundle を作りません。

## AGENTS.md

`agentsMd` を渡すと、起動時に `$DSH_HOME/AGENTS.md` を管理 symlink にします。

```nix
(inputs.dsh-profile-nix.lib.mkDsh {
  inherit pkgs dsh;
  agentsMd = ./AGENTS.md;
})
```

- path / string / derivation を受け取ります。string はファイルの中身ではなく絶対パスです（`~` は展開されません）。
- `$DSH_HOME/AGENTS.md` が無ければ管理 symlink を作ります（管理状態は `$DSH_HOME/.dsh-nix-agents-stamp` に記録されます）。
- 既に管理されている場合は、内容が変わったときだけ貼り替えます。
- 管理外の `AGENTS.md` がある場合はエラーで起動を止めます。管理後に手で置き換えた場合も、管理対象の symlink でなければエラーになります。退避・削除するか `agentsMd = null` にしてから再実行してください。
- `agentsMd` を外しても既存の symlink と stamp は残ります。不要なら手動で削除してください。
- `$DSH_AGENTS_HOME`（共有エージェント設定、既定 `~/.agents`）配下の `AGENTS.md` は対象外です。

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

## 認証付き URL の取り出し

`dsh web` の出力から認証付き URL を取り出す `dsh-web-url` も入っています。標準入力
から `dsh web: <url>` の行を読みます。`dsh web` は終了しないので、1行ずつ渡します。

```sh
dsh web | while IFS= read -r line; do
  printf '%s\n' "$line"
  if url=$(printf '%s\n' "$line" | dsh-web-url --host 127.0.0.1); then
    printf '%s\n' "$url"
  fi
done
```

`--host` は URL のホスト部分だけを置き換えます（port と path/query はそのまま）。
port を含む値は受け取らず、エラーになります。
`--output` は URL を 0600 のファイルに書きます。URL は標準出力にも出ます。一致する
行が無ければ何も出さずに終了コード 1 で終わります。

URL をファイルに保存して dotfiles などから使う例です。

```sh
#!/usr/bin/env sh
set -eu
mkdir -p "$HOME/.cache/dsh"
dsh web | while IFS= read -r line; do
  printf '%s\n' "$line"
  if url=$(printf '%s\n' "$line" | dsh-web-url --host 127.0.0.1); then
    printf '%s\n' "$url" > "$HOME/.cache/dsh/web-url"
  fi
done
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
