#!/usr/bin/env -S node --experimental-websocket --no-warnings
// Pictures of the playground's browser build, taken by headless Chrome.
//
//   tools/shot.mjs [--size 960x540] OUT.png 'pose=kick_2&still=1' [OUT2.png 'pose=stand&yaw=0' ...]
//
// Needs the page built (tools/playground.sh web --no-serve). It serves playground/build/web
// to this machine only, opens each address in one headless Chrome, waits until the viewer
// says it has drawn (main/main.script sets window.playground_ready), and saves the window.
// CHROME=... picks the browser.
// SHOT_LOG=1 prints what the page prints.
//
// tap=X,Y;X,Y in a query is this tool's own: once the viewer has drawn, a finger taps each of
// those places in turn (window pixels from the top left) before the picture is taken, as a
// phone's finger does: for checking what the buttons do.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, readFileSync, rmSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, extname, join, normalize, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const repo = resolve(dirname(fileURLToPath(import.meta.url)), "..");
let web = join(repo, "playground/build/web");
const chrome = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const args = process.argv.slice(2);
let [width, height] = [960, 540];
while (args[0] === "--size" || args[0] === "--web") {
  if (args[0] === "--size") [width, height] = args[1].split("x").map(Number);
  else web = resolve(args[1]); // (a page built somewhere else: tools/playground.sh web --out)
  args.splice(0, 2);
}
if (!args.length || args.length % 2) {
  console.error("usage: tools/shot.mjs [--size WxH] [--web FOLDER] OUT.png QUERY [OUT.png QUERY ...]");
  process.exit(2);
}
if (!existsSync(join(web, "index.html"))) {
  console.error(`shot.mjs: no page in ${web} (run tools/playground.sh web --no-serve)`);
  process.exit(1);
}

const TYPES = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".json": "application/json" };
const server = createServer((req, res) => {
  const path = normalize(join(web, decodeURIComponent(new URL(req.url, "http://x").pathname)));
  if (!path.startsWith(web) || !existsSync(path)) {
    res.writeHead(404).end();
    return;
  }
  res.writeHead(200, { "Content-Type": TYPES[extname(path)] || "application/octet-stream" }).end(readFileSync(path));
});
await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
const port = server.address().port;

const profile = mkdtempSync(join(tmpdir(), "playground_shot."));
const browser = spawn(chrome, ["--headless=new", "--no-first-run", "--disable-extensions", "--hide-scrollbars",
  "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--force-device-scale-factor=1",
  `--window-size=${width},${height}`, "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));
let failed = 0;
try {
  // Chrome prints where its debugger listens
  const wsUrl = await new Promise((ok, no) => {
    let text = "";
    browser.stderr.on("data", (d) => {
      text += d;
      const m = text.match(/DevTools listening on (ws:\/\/\S+)/);
      if (m) ok(m[1]);
    });
    browser.on("exit", () => no(new Error("Chrome exited: " + text.slice(-300))));
    setTimeout(() => no(new Error("Chrome did not start")), 20000);
  });
  const debugPort = new URL(wsUrl).port;
  const targets = await (await fetch(`http://127.0.0.1:${debugPort}/json`)).json();
  const page = targets.find((t) => t.type === "page");
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = no; });
  let next = 0;
  const waiting = new Map();
  const errors = [];
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.id && waiting.has(m.id)) {
      waiting.get(m.id)(m);
      waiting.delete(m.id);
    } else if (m.method === "Runtime.exceptionThrown") {
      errors.push(m.params.exceptionDetails.text);
    } else if (m.method === "Runtime.consoleAPICalled" && process.env.SHOT_LOG && m.params.type !== "error") {
      console.error("page: " + m.params.args.map((a) => a.value).join(" ")); // (SHOT_LOG=1: what the page prints)
    } else if (m.method === "Runtime.consoleAPICalled" && m.params.type === "error") {
      errors.push(m.params.args.map((a) => a.value).join(" "));
    }
  };
  const send = (method, params = {}) => new Promise((ok) => {
    const id = ++next;
    waiting.set(id, ok);
    ws.send(JSON.stringify({ id, method, params }));
  });
  await send("Page.enable");
  await send("Runtime.enable");
  await send("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: 1, mobile: false });
  await send("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 5 });
  for (let i = 0; i < args.length; i += 2) {
    let [out, query] = [args[i], args[i + 1]];
    const taps = [];
    query = query.split("&").filter((part) => {
      if (!part.startsWith("tap=")) return true;
      for (const at of part.slice(4).split(";")) taps.push(at.split(",").map(Number));
      return false;
    }).join("&");
    errors.length = 0;
    await send("Page.navigate", { url: `http://127.0.0.1:${port}/index.html?${query}` });
    let ready = false;
    for (let t = 0; t < 300 && !ready; t++) {
      await sleep(100);
      const r = await send("Runtime.evaluate", { expression: "window.playground_ready === 1" });
      ready = r.result?.result?.value === true;
    }
    if (!ready) {
      console.error(`shot.mjs: ${out}: the viewer never drew (${errors.join("; ") || "no errors reported"})`);
      failed++;
      continue;
    }
    for (const [x, y] of taps) {
      await sleep(300);
      await send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x, y, id: 1 }] });
      await sleep(90);
      await send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
    }
    await sleep(taps.length ? 400 : 150);
    const shot = await send("Page.captureScreenshot", { format: "png" });
    mkdirSync(dirname(resolve(out)), { recursive: true });
    writeFileSync(out, Buffer.from(shot.result.data, "base64"));
    console.log(out + (errors.length ? "   (page errors: " + errors.join("; ") + ")" : ""));
  }
  ws.close();
} finally {
  browser.kill();
  server.close();
  await sleep(200);
  rmSync(profile, { recursive: true, force: true });
}
process.exit(failed ? 1 : 0);
