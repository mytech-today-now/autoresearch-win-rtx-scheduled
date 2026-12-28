#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { basename, join, relative } from "node:path";

const root = process.cwd();
const allowedPackage = "ai-powered";
const disallowedPackages = new Set([
  "@anthropic-ai/sdk",
  "anthropic",
  "openai",
  "lumaai",
  "@azure/openai",
  "@google/generative-ai",
]);
const directProviderPackages = Array.from(disallowedPackages);
const directProviderImportPatterns = [
  ...directProviderPackages.flatMap((name) => {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    return [
      new RegExp(`\\bimport\\s+(?:[^'"\\n]+\\s+from\\s+)?["']${escaped}["']`),
      new RegExp(`\\bimport\\s*\\(\\s*["']${escaped}["']`),
      new RegExp(`\\bexport\\s+(?:[^'"\\n]+\\s+from\\s+)?["']${escaped}["']`),
      new RegExp(`\\brequire\\s*\\(\\s*["']${escaped}["']`),
    ];
  }),
  /Augment Code AI/i,
];
const pythonProviderLiteralPatterns = directProviderPackages.map((name) => {
  const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  // Python comments and string literals should not be able to hide a banned
  // provider name, so treat the raw provider token as suspicious in .py files.
  return /^[A-Za-z0-9_]+$/.test(name)
    ? new RegExp(`\\b${escaped}\\b`, "i")
    : new RegExp(escaped, "i");
});
const providerCredentialPatterns = [
  /\bAI_PROVIDER\s*=/,
  /\bOPENAI_API_KEY\b/,
  /\bANTHROPIC_API_KEY\b/,
  /\bAZURE_OPENAI_API_KEY\b/,
];
const launcherSource = "scripts/launch.ps1";
const launcherCopyPattern = /^scripts\/launch copy(?: \d+)?\.ps1$/i;
const testHarnessPattern = /^(?:tests\/|scripts\/test-)/i;
const excludedDirs = new Set([
  ".git",
  ".augment",
  ".beads",
  ".agents",
  ".venv",
  "ai-prompts",
  "env",
  "node_modules",
  "openspec",
  "venv",
]);
const sourceExtensions = new Set([
  ".ps1",
  ".psm1",
  ".psd1",
  ".mjs",
  ".js",
  ".ts",
  ".py",
  ".json",
  ".toml",
  ".yaml",
  ".yml",
]);

function fail(message) {
  console.error(message);
  process.exitCode = 1;
}

function readJson(path) {
  return JSON.parse(readFileSync(path, "utf8"));
}

function dependencyNames(section) {
  return Object.keys(section ?? {});
}

function isLauncherCopy(path) {
  return launcherCopyPattern.test(path);
}

function shouldCheckProviderCredentials(path) {
  // Copied launchers remain governed launcher variants, so they keep the
  // approved launcher-style credential forwarding exemption even though they
  // are still scanned for direct provider usage and other risky literals.
  return path !== launcherSource && !isLauncherCopy(path) && !testHarnessPattern.test(path);
}

function isEnvironmentFile(path) {
  return basename(path).toLowerCase().startsWith(".env");
}

function isPermittedEnvironmentTemplate(path) {
  return basename(path).toLowerCase() === ".env.example";
}

function isCiEnvironment() {
  const value = process.env.CI?.trim();
  return Boolean(value) && !/^(?:0|false|no)$/i.test(value);
}

function verifyTrackedEnvironmentFiles() {
  const result = spawnSync("git", ["ls-files", "--cached", "-z"], {
    cwd: root,
    maxBuffer: 32 * 1024 * 1024,
  });

  if (result.error || result.status !== 0) {
    const stderr = result.stderr?.toString("utf8").trim() ?? "";
    const hasNoGitMetadata =
      result.error?.code === "ENOENT" || /not a git repository/i.test(stderr);
    if (hasNoGitMetadata) {
      const message =
        "Tracked environment-file policy could not be evaluated because Git metadata is unavailable.";
      if (isCiEnvironment()) {
        fail(`${message} Run verification from a Git worktree in CI.`);
      } else {
        console.warn(`${message} Continuing outside CI.`);
      }
      return false;
    }

    const detail = result.error?.code
      ? `Git could not start (${result.error.code}).`
      : `git ls-files failed with exit code ${result.status}.`;
    fail(`Could not inspect Git tracked paths: ${detail}`);
    return false;
  }

  const trackedPaths = result.stdout.toString("utf8").split("\0").filter(Boolean);
  for (const trackedPath of trackedPaths) {
    if (!isEnvironmentFile(trackedPath) || isPermittedEnvironmentTemplate(trackedPath)) {
      continue;
    }
    fail(`Tracked environment file is prohibited: ${JSON.stringify(trackedPath)}`);
  }
  return true;
}

function verifyManifest() {
  const manifest = readJson(join(root, "package.json"));
  const direct = [
    ...dependencyNames(manifest.dependencies),
    ...dependencyNames(manifest.optionalDependencies),
    ...dependencyNames(manifest.peerDependencies),
  ];
  if (!direct.includes(allowedPackage)) {
    fail(`package.json must declare ${allowedPackage}`);
  }
  for (const name of direct) {
    if (disallowedPackages.has(name)) {
      fail(`package.json declares disallowed AI package ${name}`);
    }
  }
}

function verifyLockfile() {
  const lockPath = join(root, "package-lock.json");
  if (!existsSync(lockPath)) {
    fail("package-lock.json is missing");
    return;
  }
  const lock = readJson(lockPath);
  const rootPackage = lock.packages?.[""] ?? {};
  const rootDeps = dependencyNames(rootPackage.dependencies);
  if (!rootDeps.includes(allowedPackage)) {
    fail(`package-lock.json root must declare ${allowedPackage}`);
  }
  for (const name of rootDeps) {
    if (disallowedPackages.has(name)) {
      fail(`package-lock.json root declares disallowed AI package ${name}`);
    }
  }
}

function shouldScan(path) {
  const name = path.split(/[\\/]/).pop() ?? "";
  if (name === "verify-ai-provider.mjs") return false;
  if (name === "package-lock.json") return false;
  if (isEnvironmentFile(path)) return false;
  const dot = name.lastIndexOf(".");
  const ext = dot >= 0 ? name.slice(dot).toLowerCase() : "";
  return sourceExtensions.has(ext);
}

function walk(dir, files = []) {
  for (const entry of readdirSync(dir)) {
    if (
      excludedDirs.has(entry) ||
      entry.startsWith(".test-tmp-") ||
      isEnvironmentFile(entry)
    ) {
      continue;
    }
    const path = join(dir, entry);
    const info = statSync(path);
    if (info.isDirectory()) {
      walk(path, files);
    } else if (info.isFile() && shouldScan(path)) {
      files.push(path);
    }
  }
  return files;
}

function verifySourceAndConfig() {
  for (const file of walk(root)) {
    const rel = relative(root, file).replace(/\\/g, "/");
    const text = readFileSync(file, "utf8");
    const lines = text.split(/\r?\n/);
    const checkProviderCredentials = shouldCheckProviderCredentials(rel);
    const isPythonSource = rel.toLowerCase().endsWith(".py");
    for (let index = 0; index < lines.length; index += 1) {
      const line = lines[index];
      if (directProviderImportPatterns.some((pattern) => pattern.test(line))) {
        fail(`${rel}:${index + 1} contains disallowed direct provider usage`);
        continue;
      }
      if (
        isPythonSource &&
        pythonProviderLiteralPatterns.some((pattern) => pattern.test(line))
      ) {
        fail(`${rel}:${index + 1} contains disallowed direct provider usage`);
        continue;
      }
      if (
        checkProviderCredentials &&
        providerCredentialPatterns.some((pattern) => pattern.test(line))
      ) {
        fail(`${rel}:${index + 1} contains disallowed provider configuration`);
      }
    }
  }
}

const trackedPathPolicyAvailable = verifyTrackedEnvironmentFiles();
verifyManifest();
verifyLockfile();
verifySourceAndConfig();

if (process.exitCode) {
  process.exit(process.exitCode);
}
const skippedPolicyMessage = trackedPathPolicyAvailable
  ? ""
  : " Tracked environment-file policy was not evaluated because Git metadata was unavailable.";
console.log(
  `Provider verification passed: ai-powered is the only direct AI interface.${skippedPolicyMessage}`,
);
