const API = "/api";
let agents = [];
let token = sessionStorage.getItem("studioToken") || "";
let tokenPromptPromise = null;

function headers(extra = {}) {
  return { "Content-Type": "application/json", ...(token ? { "x-studio-token": token } : {}), ...extra };
}
async function api(url, options = {}) {
  const response = await fetch(API + url, { ...options, headers: headers(options.headers || {}) });
  if (response.status === 401) {
    if (!tokenPromptPromise) {
      tokenPromptPromise = Promise.resolve(prompt("Introduce el token local del estudio") || "")
        .then(value => {
          token = value;
          sessionStorage.setItem("studioToken", token);
          return token;
        })
        .finally(() => { tokenPromptPromise = null; });
    }
    await tokenPromptPromise;
    if (!token) throw new Error("Se requiere token para continuar.");
    return api(url, options);
  }
  const data = await response.json();
  if (!response.ok) throw new Error(data.error || "Error de API");
  return data;
}
const el = id => document.getElementById(id);
function safe(value) { return String(value ?? "").replace(/[&<>"']/g, c => ({ "&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;" }[c])); }

async function loadAll() {
  try {
    const [health, project, agentData, taskData] = await Promise.all([
      api("/health"), api("/project"), api("/agents"), api("/tasks")
    ]);
    agents = agentData.agents;
    el("connection").textContent = "Sistema operativo";
    el("projectTitle").textContent = project.title;
    el("agentCount").textContent = agentData.total;
    el("agentCounter").textContent = agentData.total + " ROLES";
    el("taskCount").textContent = taskData.total;
    el("pendingCount").textContent = taskData.tasks.filter(t => t.approvalStatus === "pending").length;
    el("storageLabel").textContent = health.storage;\n    const onlineWorkers = workerData.workers.filter(w => Date.now() - new Date(w.lastSeen).getTime() < 45000);\n    el("workerCount").textContent = onlineWorkers.length;\n    el("workerLabel").textContent = onlineWorkers.length ? onlineWorkers.map(w => w.workerId).join(", ") : "Dell sin conexión";
    renderAgents();
    renderTasks(taskData.tasks);
  } catch (error) {
    el("connection").textContent = "Sin conexión";
    el("formMessage").textContent = error.message;
  }
}
function renderAgents() {
  el("agents").innerHTML = agents.map(a => `<article class="agent"><div class="agent-top"><span class="agent-id">${safe(a.id)}</span><span class="agent-dept">${safe(a.department)}</span></div><strong>${safe(a.name)}</strong><small>${safe(a.description)}</small></article>`).join("");
  el("agentSelect").innerHTML = agents.map(a => `<option value="${safe(a.id)}">${safe(a.id)} · ${safe(a.name)}</option>`).join("");
}
function renderTasks(tasks) {
  if (!tasks.length) {
    el("tasks").innerHTML = '<tr><td colspan="6" class="empty">Todavía no hay tareas. Crea la primera desde el panel superior.</td></tr>';
    return;
  }
  el("tasks").innerHTML = tasks.map(t => {
    const approval = t.approvalStatus || "pending";
    const actions = approval === "pending"
      ? `<button class="button ghost" data-action="approve" data-id="${safe(t.id)}">Aprobar</button><button class="button ghost" data-action="reject" data-id="${safe(t.id)}">Rechazar</button>`
      : '<span class="muted">Registrado</span>';
    return `<tr><td>${safe(t.title)}<br><small>${safe(t.description)}</small></td><td>${safe(t.agentName)}</td><td>${safe(t.episode)}</td><td><span class="pill">${safe(t.status)}</span></td><td><span class="pill ${safe(approval)}">${safe(approval)}</span></td><td><div class="row-actions">${actions}</div></td></tr>`;
  }).join("");
}
el("taskForm").addEventListener("submit", async event => {
  event.preventDefault();
  const form = new FormData(event.currentTarget);
  const payload = Object.fromEntries(form.entries());
  el("formMessage").textContent = "Guardando tarea...";
  try {
    await api("/tasks", { method:"POST", body:JSON.stringify(payload) });
    event.currentTarget.reset();
    el("formMessage").textContent = "Tarea creada en la cola local.";
    await loadAll();
  } catch (error) { el("formMessage").textContent = error.message; }
});
el("tasks").addEventListener("click", async event => {
  const button = event.target.closest("button[data-action]");
  if (!button) return;
  button.disabled = true;
  try {
    await api(`/tasks/${encodeURIComponent(button.dataset.id)}/${button.dataset.action}`, { method:"POST", body:JSON.stringify({}) });
    await loadAll();
  } catch (error) { alert(error.message); button.disabled = false; }
});
el("refreshButton").addEventListener("click", loadAll);
el("tokenButton").addEventListener("click", () => {
  token = prompt("Token de acceso del estudio", token) || "";
  sessionStorage.setItem("studioToken", token);
  loadAll();
});
loadAll();
