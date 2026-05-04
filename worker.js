require("dotenv").config();
const fs = require("fs");
const path = require("path");
const { runAgent } = require("./agent-brain");

const BASE_PATH =
  process.env.SEARCHBRAIN_BASE_PATH ||
  process.env.SECBRAIN_BASE_PATH ||
  path.resolve(__dirname);
const queuePath = path.join(BASE_PATH, "tasks", "queue.json");
const logPath = path.join(BASE_PATH, "logs", "activity.log");

// ===============================
// UTILIDADES
// ===============================
function ensureDirectory(filePath) {
  const dir = path.dirname(filePath);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

function safeReadJSON(filePath) {
  try {
    let raw = fs.readFileSync(filePath, "utf-8");
    raw = raw.replace(/^\uFEFF/, ""); // eliminar BOM
    return JSON.parse(raw);
  } catch (err) {
    console.error("❌ Error leyendo JSON:", err.message);
    return { tasks: [] };
  }
}

function safeWriteJSON(filePath, data) {
  try {
    ensureDirectory(filePath);
    fs.writeFileSync(filePath, JSON.stringify(data, null, 2));
  } catch (err) {
    console.error("❌ Error escribiendo JSON:", err.message);
  }
}

function log(message) {
  const line = `[${new Date().toISOString()}] ${message}\n`;
  try {
    ensureDirectory(logPath);
    fs.appendFileSync(logPath, line);
  } catch (err) {
    console.error("❌ Error escribiendo log:", err.message);
  }
  console.log(message);
}

// ===============================
// PREPARAR ARCHIVOS
// ===============================
function initFiles() {
  ensureDirectory(queuePath);
  ensureDirectory(logPath);

  if (!fs.existsSync(queuePath)) {
    safeWriteJSON(queuePath, { tasks: [] });
  }

  if (!fs.existsSync(logPath)) {
    fs.writeFileSync(logPath, "");
  }
}

initFiles();

// ===============================
// AGENTE IA
// ===============================

// ===============================
// MOTOR PRINCIPAL
// ===============================
async function processTasks() {
  const data = safeReadJSON(queuePath);

  if (!data.tasks || !Array.isArray(data.tasks)) {
    log("⚠ queue.json inválido, reseteando...");
    safeWriteJSON(queuePath, { tasks: [] });
    return;
  }

  let updated = false;

  for (const task of data.tasks) {
    try {
      if (task.status === "pending") {
        log(`⚡ Ejecutando: ${task.agent} → ${task.task}`);

        task.status = "working";
        task.startedAt = new Date().toISOString();
        task.progress = task.progress || 0;

        task.progress = 25;

        const result = await runAgent(task.agent, task.task);
        task.result = result;

        task.progress = 100;
        task.status = "done";
        task.finishedAt = new Date().toISOString();

        log(`✅ Finalizado: ${task.agent} → ${task.result}`);

        updated = true;
      }
    } catch (err) {
      task.status = "error";
      task.error = err.message;

      log(`❌ Error en tarea ${task.id}: ${err.message}`);
      updated = true;
    }
  }

  if (updated) {
    safeWriteJSON(queuePath, data);
  }
}

// ===============================
// WATCHER (más reactivo)
// ===============================
fs.watchFile(queuePath, { interval: 2000 }, () => {
  processTasks().catch((err) => console.error("Worker error:", err));
});

// ===============================
// LOOP FALLBACK
// ===============================
setInterval(() => {
  processTasks().catch((err) => console.error("Worker error:", err));
}, 5000);

log("🤖 Worker PRO activo...");
