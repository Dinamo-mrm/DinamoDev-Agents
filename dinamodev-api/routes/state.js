const express = require("express");
const fs = require("fs");
const router = express.Router();

const BASE = "G:/SecBrain";

// estado de tareas
router.get("/tasks", (req, res) => {
  try {
    const data = fs.readFileSync(`${BASE}/tasks/queue.json`, "utf-8");
    res.json(JSON.parse(data));
  } catch (e) {
    res.json({ tasks: [] });
  }
});

// logs
router.get("/logs", (req, res) => {
  try {
    const data = fs.readFileSync(`${BASE}/logs/activity.log`, "utf-8");
    res.send(data);
  } catch (e) {
    res.send("");
  }
});

module.exports = router;