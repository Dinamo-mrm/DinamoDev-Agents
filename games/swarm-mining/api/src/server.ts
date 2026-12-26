import Fastify from "fastify";
import cors from "@fastify/cors";
import { createClient, SupabaseClient } from "@supabase/supabase-js";
import { z } from "zod";

const env = z.object({
  PORT: z.coerce.number().int().positive().default(3010),
  CORS_ORIGIN: z.string().default("http://localhost:8060"),
  SUPABASE_URL: z.string().url(),
  SUPABASE_ANON_KEY: z.string().min(1),
  SUPABASE_SERVICE_ROLE_KEY: z.string().min(1)
}).parse(process.env);

const db: SupabaseClient = createClient(
  env.SUPABASE_URL,
  env.SUPABASE_SERVICE_ROLE_KEY,
  { auth: { persistSession: false, autoRefreshToken: false } }
);

const app = Fastify({ logger: true, bodyLimit: 64 * 1024 });
await app.register(cors, {
  origin: env.CORS_ORIGIN.split(",").map((v) => v.trim()),
  methods: ["GET", "POST"],
  allowedHeaders: ["Authorization", "Content-Type", "Idempotency-Key"]
});

type Player = { id: string; email?: string };
declare module "fastify" {
  interface FastifyRequest { player?: Player }
}

async function requirePlayer(request: any, reply: any) {
  const header = request.headers.authorization;
  if (!header?.startsWith("Bearer ")) {
    return reply.code(401).send({ error: "missing_bearer_token" });
  }
  const token = header.slice(7);
  const authClient = createClient(env.SUPABASE_URL, env.SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const { data, error } = await authClient.auth.getUser(token);
  if (error || !data.user) {
    return reply.code(401).send({ error: "invalid_session" });
  }
  request.player = { id: data.user.id, email: data.user.email };
}

const guildSchema = z.object({ name: z.string().trim().min(3).max(40) });
const excavateSchema = z.object({
  guildId: z.string().uuid(),
  nodeId: z.string().uuid(),
  toolCode: z.string().trim().min(1).max(40)
});

app.get("/health", async () => ({
  status: "ok",
  service: "swarm-mining-game-api",
  version: "0.1.0"
}));

app.post("/v1/guilds", { preHandler: requirePlayer }, async (request: any, reply) => {
  const parsed = guildSchema.safeParse(request.body);
  if (!parsed.success) return reply.code(400).send({ error: "invalid_payload", details: parsed.error.flatten() });

  const { data, error } = await db.schema("game").rpc("create_guild_with_starter_agents", {
    p_user_id: request.player.id,
    p_name: parsed.data.name
  });

  if (error?.code === "23505") return reply.code(409).send({ error: "guild_already_exists" });
  if (error) {
    request.log.error({ err: error }, "guild creation failed");
    return reply.code(500).send({ error: "guild_creation_failed" });
  }
  return reply.code(201).send(data);
});

app.get("/v1/guilds/:guildId/state", { preHandler: requirePlayer }, async (request: any, reply) => {
  const id = z.string().uuid().safeParse(request.params.guildId);
  if (!id.success) return reply.code(400).send({ error: "invalid_guild_id" });

  const { data: guild, error } = await db.schema("game").from("guilds")
    .select("id,name,rank,created_at").eq("id", id.data)
    .eq("owner_id", request.player.id).maybeSingle();
  if (error) return reply.code(500).send({ error: "guild_lookup_failed" });
  if (!guild) return reply.code(404).send({ error: "guild_not_found" });

  const [agents, inventory, discoveries] = await Promise.all([
    db.schema("game").from("agent_units").select("id,agent_code,role,rank,status").eq("guild_id", guild.id),
    db.schema("game").from("inventory").select("resource_code,quantity,updated_at").eq("guild_id", guild.id),
    db.schema("game").from("guild_discoveries").select("node_id,discovered_at").eq("guild_id", guild.id).order("discovered_at", { ascending: false })
  ]);
  if (agents.error || inventory.error || discoveries.error) return reply.code(500).send({ error: "guild_state_failed" });
  return { guild, agents: agents.data, inventory: inventory.data, discoveries: discoveries.data };
});

app.get("/v1/inventory", { preHandler: requirePlayer }, async (request: any, reply) => {
  const guildId = z.string().uuid().safeParse(request.query.guildId);
  if (!guildId.success) return reply.code(400).send({ error: "invalid_guild_id" });

  const { data: guild } = await db.schema("game").from("guilds")
    .select("id").eq("id", guildId.data).eq("owner_id", request.player.id).maybeSingle();
  if (!guild) return reply.code(404).send({ error: "guild_not_found" });

  const { data, error } = await db.schema("game").from("inventory")
    .select("resource_code,quantity,updated_at").eq("guild_id", guildId.data);
  if (error) return reply.code(500).send({ error: "inventory_lookup_failed" });
  return { items: data };
});

app.post("/v1/mining/excavate", { preHandler: requirePlayer }, async (request: any, reply) => {
  const parsed = excavateSchema.safeParse(request.body);
  if (!parsed.success) return reply.code(400).send({ error: "invalid_payload", details: parsed.error.flatten() });

  const idempotencyKey = request.headers["idempotency-key"];
  if (typeof idempotencyKey !== "string" || idempotencyKey.length < 16 || idempotencyKey.length > 128) {
    return reply.code(400).send({ error: "idempotency_key_required" });
  }

  const { data, error } = await db.schema("game").rpc("excavate_node", {
    p_user_id: request.player.id,
    p_guild_id: parsed.data.guildId,
    p_node_id: parsed.data.nodeId,
    p_tool_code: parsed.data.toolCode,
    p_idempotency_key: idempotencyKey
  });
  if (error) {
    request.log.warn({ err: error }, "excavation rejected");
    return reply.code(error.code === "P0001" ? 409 : 500).send({ error: "excavation_failed", message: error.message });
  }
  return reply.code(200).send(data);
});


const sellOrderSchema = z.object({
  guildId: z.string().uuid(),
  resourceCode: z.string().trim().min(1).max(40),
  quantity: z.number().positive().max(1000000),
  unitPrice: z.number().positive().max(1000000)
});
const acceptOrderSchema = z.object({ guildId: z.string().uuid() });
function getIdempotencyKey(request: any): string | null {
  const key = request.headers["idempotency-key"];
  return typeof key === "string" && key.length >= 16 && key.length <= 128 ? key : null;
}

app.get("/v1/market/orders", { preHandler: requirePlayer }, async (_request, reply) => {
  const { data, error } = await db.schema("game").from("market_orders")
    .select("id,guild_id,resource_code,side,quantity,unit_price,status,created_at,expires_at")
    .eq("side", "sell").eq("status", "open")
    .order("created_at", { ascending: true }).limit(100);
  if (error) {
    reply.code(500);
    return { error: "market_lookup_failed" };
  }
  return { orders: data };
});

app.post("/v1/market/orders", { preHandler: requirePlayer }, async (request: any, reply) => {
  const parsed = sellOrderSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!parsed.success) return reply.code(400).send({ error: "invalid_payload", details: parsed.error.flatten() });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("create_sell_order", {
    p_user_id: request.player.id, p_guild_id: parsed.data.guildId,
    p_resource_code: parsed.data.resourceCode, p_quantity: parsed.data.quantity,
    p_unit_price: parsed.data.unitPrice, p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "market order rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "market_order_failed" });
  }
  return reply.code(201).send(data);
});

app.post("/v1/market/orders/:orderId/accept-npc", { preHandler: requirePlayer }, async (request: any, reply) => {
  const orderId = z.string().uuid().safeParse(request.params.orderId);
  const parsed = acceptOrderSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!orderId.success || !parsed.success) return reply.code(400).send({ error: "invalid_payload" });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("accept_npc_sell_order", {
    p_user_id: request.player.id, p_guild_id: parsed.data.guildId,
    p_order_id: orderId.data, p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "NPC market settlement rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "npc_market_settlement_failed", message: error.message });
  }
  return reply.code(200).send(data);
});

app.post("/v1/market/orders/:orderId/accept", { preHandler: requirePlayer }, async (request: any, reply) => {
  const orderId = z.string().uuid().safeParse(request.params.orderId);
  const parsed = acceptOrderSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!orderId.success || !parsed.success) return reply.code(400).send({ error: "invalid_payload" });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("accept_sell_order", {
    p_user_id: request.player.id, p_buyer_guild_id: parsed.data.guildId,
    p_order_id: orderId.data, p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "market settlement rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "market_settlement_failed" });
  }
  return reply.code(200).send(data);
});


const startDungeonSchema = z.object({
  guildId: z.string().uuid(),
  dungeonCode: z.string().trim().regex(/^[a-z0-9_]{3,40}$/),
  dungeonRank: z.enum(["E", "D", "C", "B", "A", "S"]),
  agentIds: z.array(z.string().uuid()).min(1).max(4)
});
app.post("/v1/dungeons/expeditions", { preHandler: requirePlayer }, async (request: any, reply) => {
  const parsed = startDungeonSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!parsed.success) return reply.code(400).send({ error: "invalid_payload", details: parsed.error.flatten() });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("start_dungeon_expedition", {
    p_user_id: request.player.id, p_guild_id: parsed.data.guildId,
    p_dungeon_code: parsed.data.dungeonCode, p_dungeon_rank: parsed.data.dungeonRank,
    p_agent_ids: parsed.data.agentIds, p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "dungeon expedition rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "dungeon_expedition_failed", message: error.message });
  }
  return reply.code(data?.replayed ? 200 : 201).send(data);
});

app.get("/v1/dungeons/expeditions", { preHandler: requirePlayer }, async (request: any, reply) => {
  const guildId = z.string().uuid().safeParse(request.query.guildId);
  if (!guildId.success) return reply.code(400).send({ error: "invalid_guild_id" });
  const { data: guild } = await db.schema("game").from("guilds").select("id")
    .eq("id", guildId.data).eq("owner_id", request.player.id).maybeSingle();
  if (!guild) return reply.code(404).send({ error: "guild_not_found" });
  const { data, error } = await db.schema("game").from("dungeon_expeditions")
    .select("id,dungeon_code,dungeon_rank,party_agent_ids,status,energy_cost,started_at,resolves_at,resolved_at,reward_resource_code,reward_quantity")
    .eq("guild_id", guildId.data).order("created_at", { ascending: false }).limit(100);
  if (error) return reply.code(500).send({ error: "dungeon_expedition_lookup_failed" });
  return { expeditions: data };
});

app.post("/v1/dungeons/expeditions/:expeditionId/resolve", { preHandler: requirePlayer }, async (request: any, reply) => {
  const expeditionId = z.string().uuid().safeParse(request.params.expeditionId);
  if (!expeditionId.success) return reply.code(400).send({ error: "invalid_expedition_id" });
  const { data: expedition } = await db.schema("game").from("dungeon_expeditions")
    .select("id,guild_id").eq("id", expeditionId.data).maybeSingle();
  if (!expedition) return reply.code(404).send({ error: "expedition_not_found" });
  const { data: guild } = await db.schema("game").from("guilds").select("id")
    .eq("id", expedition.guild_id).eq("owner_id", request.player.id).maybeSingle();
  if (!guild) return reply.code(404).send({ error: "expedition_not_found" });
  return reply.code(409).send({ error: "combat_turns_required", message: "Use the combat turn endpoint to resolve this expedition." });
});

const dungeonCombatSchema = z.object({ action: z.enum(["attack", "defend", "skill"]) });
app.post("/v1/dungeons/expeditions/:expeditionId/combat/turn", { preHandler: requirePlayer }, async (request: any, reply) => {
  const expeditionId = z.string().uuid().safeParse(request.params.expeditionId);
  const parsed = dungeonCombatSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!expeditionId.success || !parsed.success) return reply.code(400).send({ error: "invalid_combat_payload" });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("play_dungeon_combat_turn", {
    p_user_id: request.player.id,
    p_expedition_id: expeditionId.data,
    p_action: parsed.data.action,
    p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "dungeon combat turn rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "dungeon_combat_failed", message: error.message });
  }
  return reply.code(200).send(data);
});

const createTaskSchema = z.object({
  guildId: z.string().uuid(),
  taskType: z.enum(["explore", "excavate", "refine", "craft", "deliver", "quality_check"]),
  objective: z.record(z.unknown()).default({}),
  resourceBudget: z.object({
    gold: z.number().min(0).max(10).default(0),
    energy: z.number().min(0).max(30).default(0)
  }).default({}),
  priority: z.number().int().min(1).max(100).default(50)
}).superRefine((task, ctx) => {
  if (task.taskType === "refine" || task.taskType === "craft") {
    const recipeCode = task.objective.recipeCode;
    const batches = task.objective.batches;
    if (recipeCode !== undefined && (typeof recipeCode !== "string" || !/^[a-z0-9_]{3,40}$/.test(recipeCode))) {
      ctx.addIssue({ code: z.ZodIssueCode.custom, path: ["objective", "recipeCode"], message: "invalid_recipe_code" });
    }
    if (batches !== undefined && (typeof batches !== "number" || !Number.isFinite(batches) || batches <= 0 || batches > 1000 || Math.round(batches * 10000) !== batches * 10000)) {
      ctx.addIssue({ code: z.ZodIssueCode.custom, path: ["objective", "batches"], message: "batches_must_be_between_0_and_1000_with_max_4_decimals" });
    }
    if (task.resourceBudget.energy < 2 * (typeof batches === "number" ? batches : 1)) {
      ctx.addIssue({ code: z.ZodIssueCode.custom, path: ["resourceBudget", "energy"], message: "refine_energy_budget_insufficient" });
    }
    return;
  }
  if (task.taskType !== "excavate") return;
  if (task.resourceBudget.energy < 5) {
    ctx.addIssue({
      code: z.ZodIssueCode.custom,
      path: ["resourceBudget", "energy"],
      message: "excavate_requires_at_least_5_energy"
    });
  }
  const nodeId = task.objective.nodeId;
  if (typeof nodeId !== "string" || !z.string().uuid().safeParse(nodeId).success) {
    ctx.addIssue({
      code: z.ZodIssueCode.custom,
      path: ["objective", "nodeId"],
      message: "excavate_requires_valid_node_id"
    });
  }
});
const taskStatusSchema = z.object({
  guildId: z.string().uuid(),
  status: z.enum(["queued", "paused", "cancelled"])
});

app.post("/v1/agent-tasks", { preHandler: requirePlayer }, async (request: any, reply) => {
  const parsed = createTaskSchema.safeParse(request.body);
  const key = getIdempotencyKey(request);
  if (!parsed.success) return reply.code(400).send({ error: "invalid_payload", details: parsed.error.flatten() });
  if (!key) return reply.code(400).send({ error: "idempotency_key_required" });
  const { data, error } = await db.schema("game").rpc("create_agent_task", {
    p_user_id: request.player.id,
    p_guild_id: parsed.data.guildId,
    p_task_type: parsed.data.taskType,
    p_objective: parsed.data.objective,
    p_resource_budget: parsed.data.resourceBudget,
    p_priority: parsed.data.priority,
    p_idempotency_key: key
  });
  if (error) {
    request.log.warn({ err: error }, "agent task creation rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "agent_task_creation_failed", message: error.message });
  }
  return reply.code(data?.replayed ? 200 : 201).send(data);
});

app.get("/v1/agent-tasks", { preHandler: requirePlayer }, async (request: any, reply) => {
  const guildId = z.string().uuid().safeParse(request.query.guildId);
  if (!guildId.success) return reply.code(400).send({ error: "invalid_guild_id" });
  const { data: guild } = await db.schema("game").from("guilds").select("id")
    .eq("id", guildId.data).eq("owner_id", request.player.id).maybeSingle();
  if (!guild) return reply.code(404).send({ error: "guild_not_found" });
  const { data, error } = await db.schema("game").from("agent_tasks")
    .select("id,agent_unit_id,task_type,status,priority,objective,resource_budget,result,started_at,finished_at,created_at")
    .eq("guild_id", guildId.data).order("created_at", { ascending: false }).limit(100);
  if (error) return reply.code(500).send({ error: "agent_task_lookup_failed" });
  return { tasks: data };
});

app.post("/v1/agent-tasks/:taskId/control", { preHandler: requirePlayer }, async (request: any, reply) => {
  const taskId = z.string().uuid().safeParse(request.params.taskId);
  const parsed = taskStatusSchema.safeParse(request.body);
  if (!taskId.success || !parsed.success) return reply.code(400).send({ error: "invalid_payload" });
  const { data, error } = await db.schema("game").rpc("set_agent_task_status", {
    p_user_id: request.player.id,
    p_guild_id: parsed.data.guildId,
    p_task_id: taskId.data,
    p_status: parsed.data.status
  });
  if (error) {
    request.log.warn({ err: error }, "agent task control rejected");
    return reply.code(error.code === "P0001" ? 409 : 400).send({ error: "agent_task_control_failed", message: error.message });
  }
  return { task: data };
});

app.setErrorHandler((error, request, reply) => {
  request.log.error({ err: error }, "unhandled request error");
  reply.code(500).send({ error: "internal_server_error" });
});

app.listen({ port: env.PORT, host: "0.0.0.0" }).catch((error) => {
  app.log.error(error);
  process.exit(1);
});
