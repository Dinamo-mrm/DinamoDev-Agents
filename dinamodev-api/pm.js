const fs = require("fs");

const QUEUE = "G:/SecBrain/tasks/queue.json";

// ===============================
// UTIL
// ===============================
function readQueue() {
  try {
    return JSON.parse(fs.readFileSync(QUEUE, "utf-8"));
  } catch {
    return { tasks: [] };
  }
}

function writeQueue(data) {
  fs.writeFileSync(QUEUE, JSON.stringify(data, null, 2));
}

// ===============================
// PARSER SIMPLE (NLP básico)
// ===============================
function parseCommand(input) {
  input = input.toLowerCase();

  // asignar tarea
  if (input.includes("asignar")) {
    const agentMatch = input.match(/a (\w+)/);
    const progressMatch = input.match(/(\d+)%/);

    return {
      type: "assign",
      agent: agentMatch ? agentMatch[1] : "unknown",
      progress: progressMatch ? parseInt(progressMatch[1]) : 0,
      task: input
    };
  }

  // crear agente
  if (input.includes("crear agente")) {
    const match = input.match(/agente (\w+)/);
    return {
      type: "create_agent",
      agent: match ? match[1] : "generic"
    };
  }

  // reporte
  if (input.includes("reporte")) {
    return { type: "report" };
  }

  return { type: "unknown" };
}

// ===============================
// EJECUTOR PM
// ===============================
function handleCommand(input) {
  const cmd = parseCommand(input);
  const data = readQueue();

  switch (cmd.type) {
    case "assign":
      const newTask = {
        id: Date.now(),
        agent: cmd.agent,
        task: cmd.task,
        status: "pending",
        progress: cmd.progress || 0
      };

      data.tasks.push(newTask);
      writeQueue(data);

      return `📌 Tarea asignada a ${cmd.agent}`;

    case "create_agent":
      return `🤖 Agente ${cmd.agent} creado (simulado)`;

    case "report":
      const summary = data.tasks.map(t =>
        `${t.agent}: ${t.progress || 0}% (${t.status})`
      ).join("\n");

      return "📊 Estado:\n" + summary;

    default:
      return "❓ Comando no reconocido";
  }
}

module.exports = { handleCommand };