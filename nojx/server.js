import http from "node:http";
import fs from "node:fs";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";

const PORT = Number(process.env.PORT || 3000);
const TIMEOUT = Number(process.env.NOJX_TIMEOUT || 15000);
const FAST = process.env.NOJX_FAST === "1";
// Docker keeps the CLI at /app/bin/cli.js; a dev checkout installs the published
// package under nojx/node_modules instead.
const LOCAL_BIN = fileURLToPath(new URL("./node_modules/nojx/bin/cli.js", import.meta.url));
const BIN = process.env.NOJX_BIN || (fs.existsSync(LOCAL_BIN) ? LOCAL_BIN : "/app/bin/cli.js");
const KILL_AFTER = TIMEOUT + 5000;

function readBody(req) {
  return new Promise((resolve, reject) => {
    let body = "";
    req.on("data", (chunk) => (body += chunk));
    req.on("end", () => resolve(body));
    req.on("error", reject);
  });
}

function json(res, status, payload) {
  res.writeHead(status, { "content-type": "application/json" });
  res.end(JSON.stringify(payload));
}

function scrape(url, selectors) {
  return new Promise((resolve, reject) => {
    const args = [BIN, url];
    if (FAST) args.push("--fast-scrape");
    args.push("--scrape", JSON.stringify(selectors));

    const child = spawn(process.execPath, args, { stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";

    const timer = setTimeout(() => {
      child.kill("SIGKILL");
      reject(new Error("nojx timed out"));
    }, KILL_AFTER);

    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.stderr.on("data", (chunk) => (stderr += chunk));
    child.on("error", (error) => {
      clearTimeout(timer);
      reject(error);
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      if (code !== 0) {
        reject(new Error(stderr.trim() || `nojx exited with code ${code}`));
        return;
      }
      try {
        resolve(JSON.parse(stdout));
      } catch {
        reject(new Error("nojx returned non-JSON output"));
      }
    });
  });
}

const server = http.createServer(async (req, res) => {
  if (req.method === "GET" && req.url === "/health") {
    json(res, 200, { status: "ok" });
    return;
  }

  if (req.method === "POST" && req.url === "/scrape") {
    let payload;
    try {
      payload = JSON.parse(await readBody(req));
    } catch {
      json(res, 400, { error: "request body must be JSON" });
      return;
    }

    const { url, selectors } = payload || {};
    if (typeof url !== "string" || url.length === 0) {
      json(res, 400, { error: "url is required" });
      return;
    }
    if (!selectors || typeof selectors !== "object" || Array.isArray(selectors)) {
      json(res, 400, { error: "selectors object is required" });
      return;
    }

    try {
      json(res, 200, await scrape(url, selectors));
    } catch (error) {
      json(res, 502, { error: error.message });
    }
    return;
  }

  json(res, 404, { error: "not found" });
});

server.listen(PORT, () => {
  console.log(`nojx service listening on :${PORT}${FAST ? " (fast)" : ""}`);
});
