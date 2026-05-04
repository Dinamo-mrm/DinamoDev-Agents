require("dotenv").config();
const OpenAI = require("openai");
const { searchMemory, saveMemory } = require("./memory");

const OPENAI_API_KEY = process.env.OPENAI_API_KEY;
const GOOGLE_API_KEY = process.env.GOOGLE_API_KEY || process.env.GEMINI_API_KEY;
const GEMINI_BASE_URL =
  process.env.GEMINI_BASE_URL || "https://generativelanguage.googleapis.com/v1beta/openai";
const XAI_API_KEY = process.env.XAI_API_KEY;
const ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY;
const DEEPSEEK_API_KEY = process.env.DEEPSEEK_API_KEY;
const DEEPSEEK_API_BASE = process.env.DEEPSEEK_API_BASE;

const openaiClient = OPENAI_API_KEY
  ? new OpenAI({ apiKey: OPENAI_API_KEY })
  : null;

function getChatProvider() {
  if (OPENAI_API_KEY) return "openai";
  if (GOOGLE_API_KEY) return "gemini";
  if (XAI_API_KEY) return "grok";
  if (ANTHROPIC_API_KEY) return "anthropic";
  if (DEEPSEEK_API_KEY && DEEPSEEK_API_BASE) return "deepseek";
  return "dummy"; // Fallback to dummy if no provider
}

async function callOpenAIChat(system, task) {
  if (!openaiClient) throw new Error("OpenAI no está configurado");
  const res = await openaiClient.chat.completions.create({
    model: "gpt-4o-mini",
    messages: [
      { role: "system", content: system },
      { role: "user", content: task }
    ],
    temperature: 0.7
  });
  return res.choices[0].message.content;
}

async function callGeminiChat(system, task) {
  const url = `${GEMINI_BASE_URL}/chat/completions`;
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${GOOGLE_API_KEY}`
    },
    body: JSON.stringify({
      model: "gpt-4o-mini",
      messages: [
        { role: "system", content: system },
        { role: "user", content: task }
      ],
      temperature: 0.7
    })
  });
  const data = await res.json();
  if (!data.choices || !data.choices[0]?.message?.content) {
    throw new Error(`Gemini chat error: ${JSON.stringify(data)}`);
  }
  return data.choices[0].message.content;
}

async function callGrokChat(system, task) {
  const url = "https://api.x.ai/v1/responses";
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${XAI_API_KEY}`
    },
    body: JSON.stringify({
      model: "grok-4.20-reasoning",
      input: `${system}\n\n${task}`
    })
  });
  const data = await res.json();
  return data.output?.[0]?.content?.[0]?.text || data.output?.[0]?.content || JSON.stringify(data);
}

async function callAnthropicChat(system, task) {
  const url = "https://api.anthropic.com/v1/complete";
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${ANTHROPIC_API_KEY}`
    },
    body: JSON.stringify({
      model: "claude-3.5",
      prompt: `Human: ${system}\n\n${task}\nAssistant:`,
      max_tokens_to_sample: 900,
      temperature: 0.7
    })
  });
  const data = await res.json();
  return data.completion || JSON.stringify(data);
}

async function callDeepseekChat(system, task) {
  const url = `${DEEPSEEK_API_BASE}/chat/completions`;
  const res = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${DEEPSEEK_API_KEY}`
    },
    body: JSON.stringify({
      model: "gpt-4o-mini",
      messages: [
        { role: "system", content: system },
        { role: "user", content: task }
      ],
      temperature: 0.7
    })
  });
  const data = await res.json();
  return data.choices?.[0]?.message?.content || JSON.stringify(data);
}

async function runAgent(agent, task) {
  const memory = await searchMemory(task);

  const SYSTEM = `
Eres un agente ${agent}.

Usa el contexto si es útil:
${memory.join("\n")}

Responde de forma útil y concreta.
`;

  const provider = getChatProvider();
  let output;

  switch (provider) {
    case "openai":
      output = await callOpenAIChat(SYSTEM, task);
      break;
    case "gemini":
      output = await callGeminiChat(SYSTEM, task);
      break;
    case "grok":
      output = await callGrokChat(SYSTEM, task);
      break;
    case "anthropic":
      output = await callAnthropicChat(SYSTEM, task);
      break;
    case "deepseek":
      output = await callDeepseekChat(SYSTEM, task);
      break;
    case "dummy":
      output = `Simulación: Como agente ${agent}, he completado la tarea "${task}".`;
      break;
    default:
      throw new Error(`Proveedor desconocido: ${provider}`);
  }

  await saveMemory(`${agent} | ${task} -> ${output}`);

  return output;
}

module.exports = { runAgent };
