import { createClient } from "@supabase/supabase-js";
import { randomUUID } from "node:crypto";
import { setTimeout as sleep } from "node:timers/promises";
import { z } from "zod";

const env = z.object({
  SUPABASE_URL: z.string().url(),
  SUPABASE_SERVICE_ROLE_KEY: z.string().min(1),
  WORKER_ID: z.string().min(3).max(100).default("swarm-worker"),
  WORKER_POLL_MS: z.coerce.number().int().min(1000).max(30000).default(3000)
}).parse(process.env);

const db = createClient(env.SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false }
});

type ClaimedTask = {
  id: string;
  task_type: "explore" | "excavate" | "refine" | "craft" | "deliver" | "quality_check";
  objective: Record<string, unknown>;
  resource_budget: Record<string, unknown>;
  guild_id: string;
  agent_unit_id: string | null;
};

let stopping = false;
process.on("SIGINT", () => { stopping = true; });
process.on("SIGTERM", () => { stopping = true; });

async function executeTask(task: ClaimedTask) {
  // M1 execution is deliberately simulation-only: no inventory, GOLD, ENERGY,
  // wallet, external API or blockchain mutation is performed by this worker.
  const startedAt = new Date().toISOString();
  switch (task.task_type) {
    case "explore":
      return { mode: "simulation", action: "exploration_report", discovered: [], note: "Exploration handler scaffold; map-node integration pending." };
    case "excavate":
      return { mode: "simulation", action: "excavation_report", extracted: [], note: "Excavation RPC integration pending; no resources were minted." };
    case "refine":
    case "craft":
      return { mode: "simulation", action: "production_report", produced: [], note: "Recipe and inventory transaction integration pending." };
    case "deliver":
      return { mode: "simulation", action: "delivery_report", delivered: false, note: "NPC/market delivery integration pending." };
    case "quality_check":
      return { mode: "simulation", action: "quality_report", passed: true, checks: ["task_payload"], note: "Full ledger and inventory assertions pending." };
  }
  return { mode: "simulation", note: "Unsupported task type." , startedAt };
}

async function main() {
  console.info(JSON.stringify({ event: "worker_started", workerId: env.WORKER_ID }));
  while (!stopping) {
    try {
      const { data, error } = await db.schema("game").rpc("claim_next_agent_task", {
        p_worker_id: env.WORKER_ID
      });
      if (error) throw error;
      if (!data?.claimed) {
        await sleep(env.WORKER_POLL_MS);
        continue;
      }

      const task = data.task as ClaimedTask;
      const executionId = randomUUID();
      console.info(JSON.stringify({ event: "task_claimed", taskId: task.id, taskType: task.task_type, agentId: task.agent_unit_id, executionId }));
      try {
        const result = await executeTask(task);
        const { error: finishError } = await db.schema("game").rpc("finish_agent_task", {
          p_task_id: task.id,
          p_success: true,
          p_result: { ...result, executionId, completedAt: new Date().toISOString() }
        });
        if (finishError) throw finishError;
        console.info(JSON.stringify({ event: "task_completed", taskId: task.id, executionId }));
      } catch (taskError) {
        const message = taskError instanceof Error ? taskError.message : "unknown_task_error";
        const { error: finishError } = await db.schema("game").rpc("finish_agent_task", {
          p_task_id: task.id,
          p_success: false,
          p_result: { executionId, error: message, failedAt: new Date().toISOString() }
        });
        if (finishError) console.error(JSON.stringify({ event: "task_finalize_failed", taskId: task.id, error: finishError.message }));
        console.error(JSON.stringify({ event: "task_failed", taskId: task.id, error: message }));
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : "unknown_worker_error";
      console.error(JSON.stringify({ event: "worker_poll_error", error: message }));
      await sleep(Math.max(env.WORKER_POLL_MS, 5000));
    }
  }
  console.info(JSON.stringify({ event: "worker_stopped", workerId: env.WORKER_ID }));
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
