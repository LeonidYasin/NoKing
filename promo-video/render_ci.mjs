#!/usr/bin/env node
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { spawn, execSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.join(__dirname, "out");
fs.mkdirSync(OUT_DIR, { recursive: true });

const FPS = 30;
const manifest = JSON.parse(fs.readFileSync(path.join(__dirname, "manifest.json"), "utf8"));
const totalDur = Number(manifest.total_duration_sec);
const totalFrames = Math.ceil(totalDur * FPS);

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png",
  ".m4a": "audio/mp4",
  ".css": "text/css; charset=utf-8",
};

const server = http.createServer((req, res) => {
  const cleanUrl = (req.url || "/").split("?")[0];
  const rel = cleanUrl === "/" ? "stage.html" : cleanUrl.replace(/^\/+/, "");
  const filePath = path.resolve(__dirname, rel);
  if (!filePath.startsWith(__dirname) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    res.writeHead(404);
    res.end("Not found");
    return;
  }
  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, { "Content-Type": MIME[ext] || "application/octet-stream" });
  fs.createReadStream(filePath).pipe(res);
});

await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
const { port } = server.address();
const baseUrl = `http://127.0.0.1:${port}`;
console.log(`[stage] HTTP server listening on ${baseUrl}; totalFrames=${totalFrames} (${totalDur}s @ ${FPS}fps)`);

const browser = await chromium.launch({
  headless: true,
  args: [
    "--no-sandbox",
    "--disable-dev-shm-usage",
    "--use-gl=angle",
    "--use-angle=swiftshader",
    "--enable-webgl",
    "--ignore-gpu-blocklist",
  ],
});

const page = await browser.newPage({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1 });
await page.goto(`${baseUrl}/stage.html`, { waitUntil: "networkidle" });
await page.waitForFunction(() => window.__STAGE_READY__ === true, { timeout: 30000 });
// Ensure all 6 Nano Banana backdrops decoded cleanly
await page.evaluate(async () => {
  const imgs = Array.from(document.querySelectorAll("img"));
  await Promise.all(imgs.map((img) => img.decode().catch(() => {})));
});

const outVideo = path.join(OUT_DIR, "charter_v1_0_presentation.mp4");
const audioPath = path.join(__dirname, manifest.master_m4a || "audio/master_mix.m4a");

const ffArgs = [
  "-y",
  "-f", "image2pipe",
  "-vcodec", "mjpeg",
  "-r", String(FPS),
  "-i", "-",
  "-i", audioPath,
  "-c:v", "libx264",
  "-pix_fmt", "yuv420p",
  "-preset", "medium",
  "-crf", "18",
  "-movflags", "+faststart",
  "-c:a", "copy",
  "-shortest",
  outVideo,
];

const ff = spawn("ffmpeg", ffArgs, { stdio: ["pipe", "inherit", "pipe"] });
let ffErr = "";
ff.stderr.on("data", (chunk) => {
  ffErr += chunk.toString();
  if (ffErr.length > 4000) ffErr = ffErr.slice(-4000);
});

const ffExit = new Promise((resolve, reject) => {
  ff.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}:\n${ffErr}`))));
});

const tStart = Date.now();
for (let frame = 0; frame < totalFrames; frame++) {
  const tSec = Math.min(totalDur, frame / FPS);
  await page.evaluate((t) => window.seekToTime(t), tSec);
  const frameBuf = await page.screenshot({ type: "jpeg", quality: 96 });
  const canContinue = ff.stdin.write(frameBuf);
  if (!canContinue) {
    await new Promise((res) => ff.stdin.once("drain", res));
  }
  if (frame % 300 === 0 || frame === totalFrames - 1) {
    const elapsed = ((Date.now() - tStart) / 1000).toFixed(1);
    console.log(`[render] frame ${frame + 1}/${totalFrames} (t=${tSec.toFixed(2)}s, wall=${elapsed}s)`);
  }
}

ff.stdin.end();
await ffExit;
await browser.close();
server.close();

// Post-render verification & 3x3 contact sheet per autonomous-video SKILL.md
const probeJson = JSON.parse(
  execSync(`ffprobe -v error -show_entries format=duration,size:stream=codec_type,codec_name,width,height,r_frame_rate -of json "${outVideo}"`, { encoding: "utf8" })
);
const videoDur = Number(probeJson.format.duration);
const audioDur = Number(
  execSync(`ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "${audioPath}"`, { encoding: "utf8" }).trim()
);
const deltaSec = Math.abs(videoDur - audioDur);

// Generate 9 evenly spaced timestamps across [1.5s, videoDur - 1.5s] and tile 3x3 contact sheet
const sheetPath = path.join(OUT_DIR, "contact_sheet.jpg");
const tileDir = path.join(OUT_DIR, "tiles");
fs.mkdirSync(tileDir, { recursive: true });
for (let i = 0; i < 9; i++) {
  const ts = 1.5 + (i * Math.max(1, videoDur - 3.0)) / 8;
  const tileFile = path.join(tileDir, `tile_${i}.jpg`);
  const tsLabel = `${String(Math.floor(ts / 60)).padStart(2, "0")}\\:${(ts % 60).toFixed(1).padStart(4, "0")}`;
  execSync(
    `ffmpeg -y -ss ${ts.toFixed(3)} -i "${outVideo}" -frames:v 1 -vf "scale=640:-2,drawtext=text='${tsLabel}':x=16:y=16:fontsize=24:fontcolor=white:box=1:boxcolor=black@0.65:boxborderw=6" "${tileFile}"`,
    { stdio: "ignore" }
  );
}
execSync(
  `ffmpeg -y -pattern_type glob -i "${tileDir}/tile_*.jpg" -filter_complex "tile=3x3" "${sheetPath}"`,
  { stdio: "ignore" }
);

const metrics = {
  video_path: "promo-video/out/charter_v1_0_presentation.mp4",
  contact_sheet_path: "promo-video/out/contact_sheet.jpg",
  video_duration_sec: Number(videoDur.toFixed(3)),
  audio_duration_sec: Number(audioDur.toFixed(3)),
  duration_delta_sec: Number(deltaSec.toFixed(3)),
  size_bytes: Number(probeJson.format.size),
  streams: probeJson.streams,
  status: deltaSec <= 0.6 ? "PASS" : "WARN_DURATION_DELTA",
};

fs.writeFileSync(path.join(OUT_DIR, "metrics.json"), JSON.stringify(metrics, null, 2));
console.log("=== RENDER METRICS ===");
console.log(JSON.stringify(metrics, null, 2));
if (deltaSec > 1.0) {
  process.exit(1);
}
