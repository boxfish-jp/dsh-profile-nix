import {
  cpSync,
  existsSync,
  mkdirSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";

const templates = {
  web: ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app"],
  headless: ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-headless"],
  acp: ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-acp-app"],
  sdk: ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-sdk-app"],
  "sdk-minimal": ["@deepseek-ai/dsh-sdk-minimal"],
};

const args = process.argv.slice(2);

if (process.env.FAKE_DSH_PRINT_ARGS !== undefined) {
  process.stdout.write(`${args.join("\n")}\n`);
  process.exit(0);
}

const home = process.env.DSH_HOME;
if (home === undefined) {
  console.error("fake dsh: DSH_HOME is required");
  process.exit(1);
}

const profileDirectory = (name) => join(home, "profiles", name);
const manifestPath = (name) => join(profileDirectory(name), "package.json");

const readManifest = (name) => JSON.parse(readFileSync(manifestPath(name), "utf8"));
const writeManifest = (name, manifest) =>
  writeFileSync(manifestPath(name), `${JSON.stringify(manifest, undefined, 2)}\n`);

const init = (name, from) => {
  if (existsSync(manifestPath(name))) return;
  const bundles = from === undefined ? templates[name] : templates[from];
  if (bundles === undefined) {
    console.error(`fake dsh: unknown profile template ${JSON.stringify(from ?? name)}`);
    process.exit(1);
  }
  const dir = profileDirectory(name);
  mkdirSync(dir, { recursive: true });
  writeFileSync(
    join(dir, "package.json"),
    `${JSON.stringify(
      {
        name: `dsh-profile-${name}`,
        private: true,
        dependencies: {},
        dsh: { profile: { bundles: [...bundles] } },
      },
      undefined,
      2,
    )}\n`,
  );
  writeFileSync(join(dir, "cordis.patch.yml"), "[]\n");
  writeFileSync(join(dir, "pnpm-workspace.yaml"), "packages:\n  - .\n");
};

const protocolOf = (spec) =>
  ["link:", "file:"].find((protocol) => spec.startsWith(protocol));

const add = (name, spec) => {
  const protocol = protocolOf(spec);
  if (protocol === undefined) {
    process.stdout.write(`${args.join("\n")}\n`);
    process.exit(0);
  }
  const source = spec.slice(protocol.length);
  const plugin = JSON.parse(readFileSync(join(source, "package.json"), "utf8"));
  if (!existsSync(manifestPath(name))) init(name);
  const destination = join(profileDirectory(name), "node_modules", ...plugin.name.split("/"));
  mkdirSync(dirname(destination), { recursive: true });
  rmSync(destination, { recursive: true, force: true });
  if (protocol === "link:") symlinkSync(source, destination, "dir");
  else cpSync(source, destination, { recursive: true });
  const manifest = readManifest(name);
  manifest.dependencies = { ...(manifest.dependencies ?? {}), [plugin.name]: `${protocol}${source}` };
  if (plugin.dsh?.bundle?.patch !== undefined) {
    const bundles = manifest.dsh?.profile?.bundles ?? [];
    if (!bundles.includes(plugin.name)) bundles.push(plugin.name);
    manifest.dsh = { ...manifest.dsh, profile: { ...manifest.dsh?.profile, bundles } };
  }
  writeManifest(name, manifest);
};

const profileIndex = args.findIndex((argument) => argument === "--profile");
const profile =
  profileIndex >= 0
    ? args[profileIndex + 1]
    : args.find((argument) => argument.startsWith("--profile="))?.slice("--profile=".length);

if (args[0] === "plugin") {
  if (profile === undefined) {
    console.error("fake dsh: --profile is required");
    process.exit(1);
  }
  const addIndex = args.indexOf("add");
  if (addIndex < 0) {
    process.stdout.write(`${args.join("\n")}\n`);
    process.exit(0);
  }
  add(profile, args[addIndex + 1]);
  process.exit(0);
}

if (profile === undefined) {
  process.stdout.write(`${args.join("\n")}\n`);
  process.exit(0);
}

const fromIndex = args.findIndex((argument) => argument === "--from-default-profile");
const from = fromIndex >= 0 ? args[fromIndex + 1] : undefined;

if (args.includes("--dump-config") || args.includes("--dump-config-schema")) {
  init(profile, from);
  const bundles = readManifest(profile).dsh?.profile?.bundles ?? [];
  process.stdout.write(bundles.map((bundle) => `# == ${bundle}\n`).join(""));
  process.exit(0);
}

process.stdout.write(`${args.join("\n")}\n`);
