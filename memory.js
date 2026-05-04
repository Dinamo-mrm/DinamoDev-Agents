require("dotenv").config();
const fs = require("fs");
const path = require("path");
const OpenAI = require("openai");

const OPENAI_API_KEY = process.env.OPENAI_API_KEY;
const GOOGLE_API_KEY = process.env.GOOGLE_API_KEY || process.env.GEMINI_API_KEY;
const GEMINI_BASE_URL =
  process.env.GEMINI_BASE_URL || "https://generativelanguage.googleapis.com/v1beta/openai";

const openaiClient = OPENAI_API_KEY
  ? new OpenAI({ apiKey: OPENAI_API_KEY })
  : null;

const MEMORY_FILE =
  process.env.VECTOR_MEMORY_FILE || path.join(__dirname, "memory", "vector.json");

function ensureDirectory(filePath) {
  const dir = path.dirname(filePath);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

function ensureMemoryFile() {
  ensureDirectory(MEMORY_FILE);
  if (!fs.existsSync(MEMORY_FILE)) {
    fs.writeFileSync(MEMORY_FILE, JSON.stringify([]));
  }
}

function getEmbeddingProvider() {
  if (OPENAI_API_KEY) return "openai";
  if (GOOGLE_API_KEY) return "gemini";
  return "dummy"; // Fallback to dummy
}

async function callOpenAIEmbedding(text) {
  if (!openaiClient) throw new Error("OpenAI no está configurado");
  const res = await openaiClient.embeddings.create({
    model: "text-embedding-3-small",
    input: text
  });
  return res.data[0].embedding;
}

async function callGeminiEmbedding(text) {
  const url = `${GEMINI_BASE_URL}/embeddings`;
  const body = {
    model: "textembedding-gecko-001",
    input: text
  };

  const response = await fetch(url, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${GOOGLE_API_KEY}`
    },
    body: JSON.stringify(body)
  });

  const data = await response.json();
  if (!data.data || !data.data[0]?.embedding) {
    throw new Error(`Gemini embedding error: ${JSON.stringify(data)}`);
  }

  return data.data[0].embedding;
}

async function embed(text) {
  const provider = getEmbeddingProvider();
  if (provider === "openai") return callOpenAIEmbedding(text);
  if (provider === "gemini") return callGeminiEmbedding(text);
  if (provider === "dummy") return new Array(1536).fill(0).map(() => Math.random() - 0.5); // Dummy embedding
  throw new Error("Ningún proveedor de embeddings disponible");
}

async function saveMemory(text) {
  ensureMemoryFile();
  const vector = await embed(text);
  const db = JSON.parse(fs.readFileSync(MEMORY_FILE, "utf-8"));

  db.push({
    text,
    vector,
    date: new Date().toISOString()
  });

  fs.writeFileSync(MEMORY_FILE, JSON.stringify(db, null, 2));
}

function cosine(a, b) {
  let dot = 0;
  let magA = 0;
  let magB = 0;

  for (let i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    magA += a[i] * a[i];
    magB += b[i] * b[i];
  }

  return magA === 0 || magB === 0 ? 0 : dot / (Math.sqrt(magA) * Math.sqrt(magB));
}

async function searchMemory(query) {
  ensureMemoryFile();
  const db = JSON.parse(fs.readFileSync(MEMORY_FILE, "utf-8"));
  const qVec = await embed(query);

  const scored = db.map((item) => ({
    text: item.text,
    score: cosine(qVec, item.vector)
  }));

  return scored
    .sort((a, b) => b.score - a.score)
    .slice(0, 3)
    .map((x) => x.text);
}

module.exports = { saveMemory, searchMemory };
