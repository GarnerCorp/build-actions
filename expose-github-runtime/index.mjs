import { randomBytes } from "node:crypto";
import { appendFileSync } from "node:fs";

const envFile = process.env.GITHUB_ENV;
if (!envFile) {
  process.exit(0);
}

const delimiter = `delimiter_${randomBytes(16).toString("hex")}`;
const vars = [
  "ACTIONS_CACHE_URL",
  "ACTIONS_RESULTS_URL",
  "ACTIONS_RUNTIME_TOKEN",
  "ACTIONS_RUNTIME_URL",
  "ACTIONS_CACHE_SERVICE_V2",
];

for (const name of vars) {
  const value = process.env[name];
  if (!value) continue;
  if (name === "ACTIONS_RUNTIME_TOKEN") {
    console.log(`::add-mask::${value}`);
  }
  appendFileSync(envFile, `${name}<<${delimiter}\n${value}\n${delimiter}\n`);
}
