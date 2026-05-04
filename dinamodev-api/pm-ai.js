require("dotenv").config();
const fs = require("fs");
const OpenAI = require("openai");

const OPENAI_API_KEY = process.env.OPENAI_API_KEY;
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY;
const XAI_API_KEY = process.env.XAI_API_KEY;
const GOOGLE_API_KEY = process.env.GOOGLE_API_KEY;
const GOOGLE_PROJECT_ID = process.env.GOOGLE_PROJECT_ID;
const DEEPSEEK_API_KEY = process.env.DEEPSEEK_API_KEY;
const DEEPSEEK_API_BASE = process.env.DEEPSEEK_API_BASE;

const openaiClient = OPENAI_API_KEY
  ? new OpenAI({ apiKey: OPENAI_API_KEY })
  : null;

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

function hasProvider(name) {
  switch (name) {
    case "openai":
      return !!OPENAI_API_KEY;
    case "anthropic":
      return !!ANTHROPIC_API_KEY;
    case "grok":
      return !!XAI_API_KEY;
    case "gemini":
      return !!GOOGLE_API_KEY && !!GOOGLE_PROJECT_ID;
    case "deepseek":
      return !!DEEPSEEK_API_KEY && !!DEEPSEEK_API_BASE;
    default:
      return false;
  }
}

function getAvailableProviders() {
  return ["openai", "anthropic", "grok", "gemini", "deepseek"].filter(
    hasProvider
  );
}

function selectProvider(input) {
  const normalized = input.toLowerCase();

  if (normalized.includes("gemini") && hasProvider("gemini")) return "gemini";
  if (
    (normalized.includes("claude") || normalized.includes("anthropic")) &&
    hasProvider("anthropic")
  )
    return "anthropic";
  if (normalized.includes("grok") && hasProvider("grok")) return "grok";
  if (normalized.includes("deepseek") && hasProvider("deepseek"))
    return "deepseek";

  const fallback = getAvailableProviders();
  return fallback.length ? fallback[0] : null;
}

// ===============================
// PROMPT INTELIGENTE
// ===============================
const SYSTEM_PROMPT = `
Eres un Project Manager de un sistema de agentes.

Convierte instrucciones en tareas estructuradas.

Responde SOLO en JSON válido con este formato:

{
  "tasks": [
    {
      "agent": "designer | coder | analyst | writer",
      "task": "descripcion clara"
    }
  ]
}

Reglas:
- Divide tareas complejas en varias
- Usa el mejor agente para cada tarea
- Usa cualquier API disponible para generar la respuesta
- Si el comando menciona un proveedor, úsalo
- Si hay varias APIs, selecciona la primera disponible en este orden: OpenAI, Anthropic, Grok, Gemini, Deepseek
- NO expliques nada
- SOLO JSON
`;

async function callOpenAI(input) {
  if (!openaiClient) throw new Error("OpenAI no está configurado");

  const completion = await openaiClient.chat.completions.create({
    model: "gpt-4o-mini",
    messages: [
      { role: "system", content: SYSTEM_PROMPT },
      { role: "user", content: input }
    ],
    temperature: 0.3
  });

  return completion.choices[0].message.content;
}

async function callAnthropic(input) {
  if (!ANTHROPIC_API_KEY) throw new Error("Anthropic no está configurado");

  const response = await fetch("https://api.anthropic.com/v1/complete", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${ANTHROPIC_API_KEY}`
    },
    body: JSON.stringify({
      model: "claude-3.5",
      prompt: `\n
      Human: ${SYSTEM_PROMPT}\n\n${input}\n
      Assistant:`,
      max_tokens_to_sample: 900,
      temperature: 0.3
    })
  });

  const data = await response.json();
  return data.completion;
}

async function callGrok(input) {
  if (!XAI_API_KEY) throw new Error("Grok no está configurado");

  const response = await fetch("https://api.x.ai/v1/responses", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${XAI_API_KEY}`
    },
    body: JSON.stringify({
      model: "grok-4.20-reasoning",
      input: `${SYSTEM_PROMPT}\n\n${input}`
    })
  });

  const data = await response.json();
  return data.output?.[0]?.content?.[0]?.text || data.output?.[0]?.content || JSON.stringify(data);
}

async function callGemini(input) {
  if (!GOOGLE_API_KEY || !GOOGLE_PROJECT_ID)
    throw new Error("Google Gemini no está configurado");

  const url = `https://us-central1-aiplatform.googleapis.com/v1/projects/${GOOGLE_PROJECT_ID}/locations/us-central1/publishers/google/models/text-bison@001:generate?key=${GOOGLE_API_KEY}`;
  const response = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      prompt: `${SYSTEM_PROMPT}\n\n${input}`,
      temperature: 0.3,
      maxOutputTokens: 900
    })
  });

  const data = await response.json();
  return data?.candidates?.[0]?.content || JSON.stringify(data);
}

async function callDeepseek(input) {
  if (!DEEPSEEK_API_KEY || !DEEPSEEK_API_BASE)
    throw new Error("Deepseek no está configurado");

  const response = await fetch(`${DEEPSEEK_API_BASE}/chat/completions`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${DEEPSEEK_API_KEY}`
    },
    body: JSON.stringify({
      model: "gpt-4o-mini",
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        { role: "user", content: input }
      ],
      temperature: 0.3
    })
  });

  const data = await response.json();
  return data?.choices?.[0]?.message?.content || JSON.stringify(data);
}

async function generateTasks(input) {
  const provider = selectProvider(input);
  if (!provider) {
    throw new Error("No hay proveedor de IA configurado");
  }

  let text;
  switch (provider) {
    case "openai":
      text = await callOpenAI(input);
      break;
    case "anthropic":
      text = await callAnthropic(input);
      break;
    case "grok":
      text = await callGrok(input);
      break;
    case "gemini":
      text = await callGemini(input);
      break;
    case "deepseek":
      text = await callDeepseek(input);
      break;
    default:
      throw new Error(`Proveedor desconocido: ${provider}`);
  }

  text = text.replace(/```json|```/g, "").trim();

  try {
    return JSON.parse(text);
  } catch (e) {
    console.error("❌ Error parseando IA:", text);
    return { tasks: [] };
  }
}

// ===============================
// ROUTING + CREACIÓN
// ===============================
async function handleAICommand(input) {
  const ai = await generateTasks(input);
  const data = readQueue();

  const created = [];

  ai.tasks.forEach((t) => {
    const newTask = {
      id: Date.now() + Math.random(),
      agent: t.agent,
      task: t.task,
      status: "pending",
      progress: 0,
      createdAt: new Date().toISOString()
    };

    data.tasks.push(newTask);
    created.push(newTask);
  });

  writeQueue(data);

  return {
    message: "✅ tareas generadas",
    tasks: created
  };
}

module.exports = { handleAICommand };