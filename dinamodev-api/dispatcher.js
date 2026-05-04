javascript id="dispatcher-runtime"
const fs = require("fs");
const path = require("path");

const queuePath = "G:/SecBrain/tasks/queue.json";

function loadQueue() {
  return JSON.parse(fs.readFileSync(queuePath, "utf-8"));
}

function saveQueue(data) {
  fs.writeFileSync(queuePath, JSON.stringify(data, null, 2));
}

function addTask(task) {
  const queue = loadQueue();
  task.id = Date.now();
  task.status = "pending";
  queue.tasks.push(task);
  saveQueue(queue);
  console.log("📥 Task añadida:", task);
}

module.exports = { addTask };