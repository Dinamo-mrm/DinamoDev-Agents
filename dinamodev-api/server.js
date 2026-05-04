const express = require("express");
const cors = require("cors");
const stateRoutes = require("./routes/state");
const { handleCommand } = require("./pm");
const { handleAICommand } = require("./pm-ai");

const app = express();
app.use(cors());
app.use(express.json());
app.use("/api", stateRoutes);

app.get("/", (req, res) => {
  res.send("DinamoDev API OK");
});

app.post("/api/task", (req, res) => {
  res.json({ ok: true, msg: "recibido" });
});

// endpoint PM
app.post("/pm", (req, res) => {
  const input = req.body.command;
  const result = handleCommand(input);
  res.json({ response: result });
});

// endpoint IA
app.post("/pm/ai", async (req, res) => {
  try {
    const result = await handleAICommand(req.body.command);
    res.json(result);
  } catch (e) {
    res.status(500).json({ error: e.message });
  }
});

app.listen(3000, '0.0.0.0', () => {
  console.log("API corriendo en http://0.0.0.0:3000");
});