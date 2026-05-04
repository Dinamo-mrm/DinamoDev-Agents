const express = require("express");
const router = express.Router();
const fs = require("fs-extra");
const path = require("path");
const { runHermes } = require("./hermes");

const BASE = "G:/SecBrain";

router.post("/", async (req, res) => {
  const { agent, task, progress } = req.body;

  try {
    const file = path.join(BASE, "tasks", agent + ".json");

    await fs.ensureDir(path.dirname(file));
    await fs.writeJson(file, {
      agent,
      task,
      progress,
      time: new Date()
    });

    const prompt = `
Eres un Project Manager AI.

Asigna la tarea "${task}" al agente "${agent}" con progreso ${progress}%.
Responde en una sola línea.
`;

const response = await runHermes(prompt);

    await fs.appendFile(
  path.join(BASE, "logs", "log.txt"),
  `[${new Date().toLocaleTimeString()}] ${agent}: ${task}\n`
);

    res.json({ ok: true, response });

  } catch (e) {
    res.status(500).json({ error: e.toString() });
  }
});

module.exports = router;
