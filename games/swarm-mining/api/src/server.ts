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

  const { data, error } = await db.schema("game").from("guilds")
    .insert({ owner_id: request.player.id, name: parsed.data.name })
    .select("id,name,rank,created_at").single();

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

  const [agents, inventory] = await Promise.all([
    db.schema("game").from("agent_units").select("id,agent_code,role,rank,status").eq("guild_id", guild.id),
    db.schema("game").from("inventory").select("resource_code,quantity,updated_at").eq("guild_id", guild.id)
  ]);
  if (agents.error || inventory.error) return reply.code(500).send({ error: "guild_state_failed" });
  return { guild, agents: agents.data, inventory: inventory.data };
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

app.setErrorHandler((error, request, reply) => {
  request.log.error({ err: error }, "unhandled request error");
  reply.code(500).send({ error: "internal_server_error" });
});

app.listen({ port: env.PORT, host: "0.0.0.0" }).catch((error) => {
  app.log.error(error);
  process.exit(1);
});
