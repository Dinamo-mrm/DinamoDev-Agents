require("dotenv").config();
const os = require("node:os");

const API = (process.env.STUDIO_API_URL || "http://127.0.0.1:3088").replace(/\/$/, "");
const TOKEN = process.env.STUDIO_API_TOKEN || "";
const WORKER_ID = process.env.WORKER_ID || os.hostname().toLowerCase().replace(/[^a-z0-9._-]/g, "-");
const INTERVAL = Math.max(5000, Number(process.env.WORKER_HEARTBEAT_MS || 15000));
const CAPABILITIES = (process.env.WORKER_CAPABILITIES || "asset-validation,ffmpeg-candidate,blender-candidate")
  .split(",").map(value => value.trim()).filter(Boolean);

async function heartbeat() {
  const response = await fetch(API + "/api/workers/heartbeat", {
    method: "POST",
    headers: {
      "content-type": "application/json",
      ...(TOKEN ? { "x-studio-token": TOKEN } : {})
    },
    body: JSON.stringify({
      workerId: WORKER_ID,
      hostname: os.hostname(),
      platform: process.platform + " " + os.release(),
      capabilities: CAPABILITIES
    })
  });
  if (!response.ok) throw new Error("Heartbeat HTTP " + response.status + ": " + await response.text());
  const data = await response.json();
  console.log(new Date().toISOString(), "worker online:", data.worker.workerId);
}

let stopped = false;
async function loop() {
  while (!stopped) {
    try { await heartbeat(); }
    catch (error) { console.error(new Date().toISOString(), error.message); }
    await new Promise(resolve => setTimeout(resolve, INTERVAL));
  }
}
function stop() { stopped = true; console.log("Worker heartbeat stopping..."); }
process.on("SIGINT", stop);
process.on("SIGTERM", stop);
console.log("Starting Film Studio worker heartbeat:", WORKER_ID, "->", API);
loop();
