require("dotenv").config();
const express = require("express");
const cors = require("cors");
const fs = require("node:fs/promises");
const path = require("node:path");
const crypto = require("node:crypto");

const app = express();
const HOST = process.env.HOST || "127.0.0.1";
const PORT = Number(process.env.PORT || 3088);
const ROOT = path.resolve(__dirname, "..", "..");
const DATA_DIR = path.resolve(ROOT, process.env.STUDIO_DATA_DIR || "./data");
const DATA_FILE = path.join(DATA_DIR, "film-studio.json");
const ASSET_ROOT = path.resolve(ROOT, process.env.STUDIO_ASSET_ROOT || "./assets");
const TOKEN = process.env.STUDIO_API_TOKEN || "";

app.disable("x-powered-by");
app.use(cors({ origin: ["http://127.0.0.1:3088", "http://localhost:3088"] }));
app.use(express.json({ limit: "1mb" }));

const agentCatalog = require(path.join(ROOT, "agents", "agents.json"));

let storeInitialization;
async function ensureStore() {
  if (!storeInitialization) {
    storeInitialization = (async () => {
      await fs.mkdir(DATA_DIR, { recursive: true });
      try {
        await fs.access(DATA_FILE);
      } catch (error) {
        if (error.code !== "ENOENT") throw error;
        const initial = {
      project: {
        id: "GAFS-001",
        title: "Cóndores no entierran todos los días",
        format: "12 episodios × 15 minutos",
        visualStyle: "Cine hiperrealista de época",
        rightsStatus: "Investigación; licencia de adaptación no confirmada",
        productionMode: "IA-first supervisada"
      },
      tasks: [],
      approvals: [],
      workers: [],
          createdAt: new Date().toISOString()
        };
        await writeStore(initial);
      }
    })();
  }
  await storeInitialization;
}
async function readStore() {
  await ensureStore();
  return JSON.parse(await fs.readFile(DATA_FILE, "utf8"));
}

async function writeStore(store) {
  await fs.mkdir(DATA_DIR, { recursive: true });
  const temp = DATA_FILE + ".tmp";
  await fs.writeFile(temp, JSON.stringify(store, null, 2), "utf8");
  await fs.rename(temp, DATA_FILE);
}

function requireToken(req, res, next) {
  if (!TOKEN) return next();
  const supplied = req.get("x-studio-token") || "";
  if (supplied.length !== TOKEN.length ||
      !crypto.timingSafeEqual(Buffer.from(supplied), Buffer.from(TOKEN))) {
    return res.status(401).json({ error: "Token de estudio inválido." });
  }
  next();
}

app.use("/api", requireToken);

app.get("/api/health", async (_req, res) => {
  res.json({
    status: "ok",
    service: "gardeazabal-ai-film-studio",
    storage: DATA_DIR,
    assetRoot: ASSET_ROOT,
    supabaseConfigured: Boolean(process.env.SUPABASE_URL && process.env.SUPABASE_SERVICE_ROLE_KEY),
    externalGenerationEnabled: process.env.ENABLE_EXTERNAL_GENERATION === "true",
    localGenerationEnabled: process.env.ENABLE_LOCAL_GENERATION === "true",
    timestamp: new Date().toISOString()
  });
});

app.get("/api/project", async (_req, res) => {
  const store = await readStore();
  res.json(store.project);
});

app.get("/api/agents", (_req, res) => {
  res.json({ total: agentCatalog.length, agents: agentCatalog });
});


app.get("/api/workers", async (_req, res) => {
  const store = await readStore();
  res.json({ total: (store.workers || []).length, workers: store.workers || [] });
});

app.post("/api/workers/heartbeat", async (req, res) => {
  const { workerId, hostname = "unknown", platform = "unknown", capabilities = [] } = req.body || {};
  if (typeof workerId !== "string" || !/^[a-zA-Z0-9._-]{3,80}$/.test(workerId)) {
    return res.status(400).json({ error: "workerId inválido." });
  }
  const store = await readStore();
  store.workers = store.workers || [];
  const heartbeat = {
    workerId,
    hostname: String(hostname).slice(0, 120),
    platform: String(platform).slice(0, 80),
    capabilities: Array.isArray(capabilities) ? capabilities.slice(0, 30).map(v => String(v).slice(0, 80)) : [],
    lastSeen: new Date().toISOString(),
    status: "online"
  };
  const index = store.workers.findIndex(worker => worker.workerId === workerId);
  if (index >= 0) store.workers[index] = heartbeat;
  else store.workers.push(heartbeat);
  await writeStore(store);
  res.json({ ok: true, worker: heartbeat });
});

app.get("/api/tasks", async (_req, res) => {
  const store = await readStore();
  res.json({ total: store.tasks.length, tasks: store.tasks.slice().reverse() });
});

app.post("/api/tasks", async (req, res) => {
  const { title, description = "", agentId = "AG01", episode = "EP01", priority = "normal" } = req.body || {};
  if (typeof title !== "string" || title.trim().length < 3) {
    return res.status(400).json({ error: "El título debe tener al menos 3 caracteres." });
  }
  const agent = agentCatalog.find(item => item.id === agentId);
  if (!agent) return res.status(400).json({ error: "Agente desconocido." });

  const store = await readStore();
  const task = {
    id: crypto.randomUUID(),
    title: title.trim(),
    description: String(description).slice(0, 5000),
    agentId,
    agentName: agent.name,
    episode,
    priority: ["low", "normal", "high"].includes(priority) ? priority : "normal",
    status: "queued",
    approvalStatus: "pending",
    progress: 0,
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString()
  };
  store.tasks.push(task);
  await writeStore(store);
  res.status(201).json({ task });
});

app.post("/api/tasks/:id/approve", async (req, res) => {
  const store = await readStore();
  const task = store.tasks.find(item => item.id === req.params.id);
  if (!task) return res.status(404).json({ error: "Tarea no encontrada." });
  task.approvalStatus = "approved";
  task.approvedAt = new Date().toISOString();
  task.updatedAt = new Date().toISOString();
  store.approvals.push({ id: crypto.randomUUID(), taskId: task.id, decision: "approved", createdAt: task.approvedAt });
  await writeStore(store);
  res.json({ task });
});

app.post("/api/tasks/:id/reject", async (req, res) => {
  const store = await readStore();
  const task = store.tasks.find(item => item.id === req.params.id);
  if (!task) return res.status(404).json({ error: "Tarea no encontrada." });
  task.approvalStatus = "rejected";
  task.status = "blocked";
  task.updatedAt = new Date().toISOString();
  store.approvals.push({ id: crypto.randomUUID(), taskId: task.id, decision: "rejected", note: String(req.body?.note || "").slice(0, 1000), createdAt: task.updatedAt });
  await writeStore(store);
  res.json({ task });
});

app.use(express.static(path.join(ROOT, "apps", "dashboard")));
app.get("*", (_req, res) => res.sendFile(path.join(ROOT, "apps", "dashboard", "index.html")));

app.listen(PORT, HOST, async () => {
  await fs.mkdir(ASSET_ROOT, { recursive: true });
  console.log(`GARDEAZABAL AI FILM STUDIO listening at http://${HOST}:${PORT}`);
  console.log(`Metadata store: ${DATA_FILE}`);
  console.log(`Asset root: ${ASSET_ROOT}`);
});
