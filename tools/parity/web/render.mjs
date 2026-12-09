import { createServer } from "node:http";
import { readdir, readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { extname, join, normalize } from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const [programPath, outputPath] = process.argv.slice(2);
if (!programPath || !outputPath) {
  console.error("Usage: node render.mjs <program.oui> <out.png>");
  process.exit(2);
}

const width = 1280;
const height = 800;
const here = fileURLToPath(new URL(".", import.meta.url));
const program = await readFile(programPath, "utf8");
const programJson = JSON.stringify(program).replace(/</g, "\\u003c");

const page = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=${width}, initial-scale=1">
  <link rel="stylesheet" href="/parity.css">
  <style>
    :root { color-scheme: light; }
    * { box-sizing: border-box; }
    html, body, #root { margin: 0; width: 100%; min-height: 100%; }
    body { background: #f8fafc; color: #172033; font-family: Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; }
    #root { padding: 30px 34px; }
  </style>
</head>
<body>
  <div id="root"></div>
  <script>
    window.__PARITY_PROGRAM__ = ${programJson};
  </script>
  <script src="/parity.js"></script>
</body>
</html>`;

const mime = {
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".map": "application/json; charset=utf-8",
};
const server = createServer(async (request, response) => {
  try {
    const url = new URL(request.url, "http://127.0.0.1");
    if (url.pathname === "/") {
      response.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      response.end(page);
      return;
    }
    const relative = normalize(url.pathname).replace(/^([/\\])+/, "");
    const file = join(here, relative);
    if (!file.startsWith(here)) throw new Error("invalid path");
    const body = await readFile(file);
    response.writeHead(200, { "content-type": mime[extname(file)] ?? "application/octet-stream" });
    response.end(body);
  } catch {
    response.writeHead(404);
    response.end("not found");
  }
});

const cacheParents = [
  process.env.PLAYWRIGHT_BROWSERS_PATH,
  process.env.XDG_CACHE_HOME,
  join(homedir(), ".cache"),
].filter((value) => value && value !== "0");
let cacheRoot;
let browserDirs = [];
for (const parent of cacheParents) {
  const candidate = join(parent, "ms-playwright");
  try {
    const entries = await readdir(candidate, { withFileTypes: true });
    const dirs = entries
      .filter((entry) => entry.isDirectory() && entry.name.startsWith("chromium_headless_shell-"))
      .map((entry) => entry.name)
      .sort();
    if (dirs.length) {
      cacheRoot = candidate;
      browserDirs = dirs;
      break;
    }
  } catch {
    // Try the next standard Playwright cache location.
  }
}
const executablePath = browserDirs.length
  ? join(cacheRoot, browserDirs.at(-1), "chrome-headless-shell-linux64", "chrome-headless-shell")
  : undefined;
const browser = await chromium.launch({ headless: true, executablePath });
try {
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const address = server.address();
  const pageView = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  pageView.on("pageerror", (error) => console.error(`[react] ${error.message}`));
  pageView.on("console", (message) => {
    if (message.type() === "error") console.error(message.text());
  });
  await pageView.goto(`http://127.0.0.1:${address.port}/`, { waitUntil: "networkidle" });
  await pageView.evaluate(() => document.fonts?.ready);
  await pageView.waitForTimeout(500);
  if ((await pageView.locator("#root").innerHTML()).trim().length === 0) {
    console.error("[react] renderer produced an empty root", await pageView.evaluate(() => ({
      body: document.body.innerHTML.slice(0, 500),
    })));
  }
  await pageView.screenshot({ path: outputPath, fullPage: false });
  await pageView.close();
} finally {
  await browser.close();
  await new Promise((resolve) => server.close(resolve));
}
