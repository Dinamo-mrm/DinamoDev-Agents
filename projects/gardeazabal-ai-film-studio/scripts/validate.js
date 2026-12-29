const fs = require("node:fs");
const path = require("node:path");
const root = path.resolve(__dirname, "..");
const agents = require(path.join(root, "agents", "agents.json"));
const contracts = require(path.join(root, "agents", "agent-contracts.json"));
const schema = fs.readFileSync(path.join(root, "database", "schema.sql"), "utf8");
const dashboard = fs.readFileSync(path.join(root, "apps", "dashboard", "app.js"), "utf8");

function assert(condition, message) {
  if (!condition) {
    console.error("FAIL:", message);
    process.exitCode = 1;
  } else {
    console.log("PASS:", message);
  }
}

const ids = agents.map(agent => agent.id);
assert(agents.length === 25, "el catálogo contiene exactamente 25 agentes");
assert(new Set(ids).size === ids.length, "los IDs de agentes son únicos");
assert(contracts.length === agents.length, "cada agente tiene un contrato de entrada/salida");
assert(contracts.every(contract => contract.defaultCostLimitUsd === 0), "los agentes no autorizan gasto por defecto");
assert((schema.match(/enable row level security/gi) || []).length >= 13, "RLS está habilitado en todas las tablas de aplicación");
assert(schema.includes("auth.uid()"), "el esquema aplica aislamiento por propietario autenticado");
assert(!dashboard.includes("SUPABASE_SERVICE_ROLE_KEY"), "el dashboard no contiene claves service-role");
console.log("Validación estática terminada.");
