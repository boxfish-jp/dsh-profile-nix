import { execFileSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  readlinkSync,
  rmSync,
  symlinkSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, isAbsolute, join, resolve, sep } from "node:path";

const name = process.env.PROFILE_NAME;
const from = process.env.PROFILE_FROM;
const home = process.env.DSH_HOME;
const bundles = JSON.parse(process.env.PROFILE_BUNDLES ?? "[]");
const plugins = JSON.parse(process.env.PROFILE_PLUGINS ?? "[]");
const skillsBundle = process.env.PROFILE_SKILLS_BUNDLE ?? "";

if (name === undefined || from === undefined || home === undefined) {
  throw new Error("PROFILE_NAME, PROFILE_FROM, and DSH_HOME are required");
}

const run = (args) => {
  try {
    return execFileSync("dsh", args, {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "pipe"],
    });
  } catch (error) {
    process.stderr.write(String(error.stdout ?? ""));
    process.stderr.write(String(error.stderr ?? ""));
    throw new Error(`dsh ${args.join(" ")} failed`);
  }
};

const forEachSymlink = (root, visit) => {
  for (const entry of readdirSync(root, { withFileTypes: true })) {
    const path = join(root, entry.name);
    if (entry.isSymbolicLink()) visit(path);
    else if (entry.isDirectory()) forEachSymlink(path, visit);
  }
};

const isWithin = (root, path) => path === root || path.startsWith(`${root}${sep}`);

const makeExternalLinksAbsolute = (profileDirectory) => {
  forEachSymlink(profileDirectory, (link) => {
    const target = readlinkSync(link);
    if (isAbsolute(target)) return;
    const absolute = resolve(dirname(link), target);
    if (isWithin(profileDirectory, absolute)) return;
    unlinkSync(link);
    symlinkSync(absolute, link);
  });
};

mkdirSync(join(home, "profiles"), { recursive: true });
const profileDirectory = join(home, "profiles", name);

if (from === name) run(["--profile", name, "--dump-config"]);
else run(["--profile", name, "--from-default-profile", from, "--dump-config"]);

for (const plugin of plugins) {
  run(["plugin", "--profile", name, "--offline", "add", `link:${plugin}`]);
}
if (skillsBundle !== "") {
  run(["plugin", "--profile", name, "--offline", "add", `link:${skillsBundle}`]);
}

makeExternalLinksAbsolute(profileDirectory);

const manifestPath = join(profileDirectory, "package.json");
if (!existsSync(manifestPath)) {
  throw new Error(`${profileDirectory} has no package.json after initialization`);
}

if (bundles.length > 0) {
  const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
  const current = manifest.dsh?.profile?.bundles ?? [];
  for (const bundle of bundles) {
    if (!current.includes(bundle)) current.push(bundle);
  }
  manifest.dsh = {
    ...manifest.dsh,
    profile: { ...manifest.dsh?.profile, bundles: current },
  };
  writeFileSync(manifestPath, `${JSON.stringify(manifest, undefined, 2)}\n`);
}

const dump = run(["--profile", name, "--dump-config"]);
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const loadedBundles = new Set(
  [...dump.matchAll(/^# == (.+)$/gm)].map((match) => match[1].trim()),
);
const missingBundles = (manifest.dsh?.profile?.bundles ?? []).filter(
  (bundle) => !loadedBundles.has(bundle),
);
if (missingBundles.length > 0) {
  throw new Error(
    `profile ${name}: bundle(s) were not loaded: ${missingBundles.join(", ")}`,
  );
}
rmSync(join(profileDirectory, ".plugin-manager"), { recursive: true, force: true });
