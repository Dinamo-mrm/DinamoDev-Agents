let agents = [];
let nextId = 100;
let selectedAgentId = null;

// Inicialización
window.addEventListener('load', async () => {
    try {
        await initDB();
        let loadedAgents = await loadAllAgents();
        
        if (loadedAgents.length === 0) {
            console.log("DB vacía. Cargando skills por defecto...");
            loadedAgents = PREDEFINED_SKILLS.map((skill, index) => {
                return {
                    id: nextId++,
                    name: skill.name,
                    skillType: skill.skillType,
                    isExternal: false,
                    apiType: null,
                    apiKey: null,
                    model: null,
                    icon: skill.icon,
                    color: `#${Math.floor(Math.random()*0x88aaaa+0x447777).toString(16)}`,
                    shortStatus: "listo",
                    state: 'idle',
                    progress: 0,
                    currentTask: "",
                    history: [{ time: new Date().toLocaleTimeString(), action: "Agente inicializado en la oficina." }],
                    worldX: 0, worldY: 0,
                    targetDesk: null,
                    atDesk: false
                };
            });
            for(let a of loadedAgents) {
                await saveAgent(a);
            }
        } else {
            console.log(`Cargados ${loadedAgents.length} agentes desde IndexedDB.`);
            nextId = Math.max(...loadedAgents.map(a => a.id)) + 1;
        }

        // Eliminar cualquier Supervisor residual con API hardcodeada
        agents = loadedAgents.filter(a => !(a.name === "Supervisor" && a.apiKey && a.apiKey.includes("AIzaSy")));
        if (agents.length < loadedAgents.length) {
            let removed = loadedAgents.find(a => a.name === "Supervisor");
            if (removed) {
                const transaction = db.transaction([STORE_AGENTS], "readwrite");
                transaction.objectStore(STORE_AGENTS).delete(removed.id);
            }
        }

        // Inyectar nuevas skills si PREDEFINED_SKILLS tiene más que la DB (sincronización automática)
        const missingSkills = PREDEFINED_SKILLS.filter(ps => !agents.find(a => a.skillType === ps.skillType && !a.isExternal));
        if (missingSkills.length > 0) {
            for (let skill of missingSkills) {
                let newAgent = {
                    id: nextId++,
                    name: skill.name,
                    skillType: skill.skillType,
                    isExternal: false,
                    apiType: null,
                    apiKey: null,
                    model: null,
                    icon: skill.icon,
                    color: `#${Math.floor(Math.random()*0x88aaaa+0x447777).toString(16)}`,
                    shortStatus: "listo",
                    state: 'idle',
                    progress: 0,
                    history: [{ time: new Date().toLocaleTimeString(), action: "Agente sincronizado desde actualización." }],
                    worldX: 0, worldY: 0, targetDesk: null, atDesk: false
                };
                agents.push(newAgent);
                await saveAgent(newAgent);
            }
        }

        agents.forEach(agent => {
            if (agent.skillType === 'custom' && !agent.isExternal) {
                let found = PREDEFINED_SKILLS.find(s => s.name === agent.name);
                if (found) agent.skillType = found.skillType;
            }
            agent.skillData = getSkillByType(agent.skillType);
            assignDeskToAgent(agent);
        });

        updateAgentsListUI();
        if(agents.length) {
            selectAgent(agents[0].id);
        }

        addChatMsg("PixelOS", "✅ Oficina cargada con persistencia. Agentes mejorados y servidores conectados (G:, Obsidian, MiroFish).");
        
        setTimeout(async () => {
            let designer = agents.find(a => a.name.includes("Canvas Design") || a.skillType === "canvas-design");
            if (designer) {
                designer.bubbleText = "✅ ¡Nuevos planos integrados!";
                designer.bubbleTimer = 180;
                addChatMsg(designer.name, "He conectado la oficina con los servidores G: y el segundo cerebro Obsidian. Ahora MiroFish está disponible.");
                await saveLog(designer, "Integración con servidores completada.");
            }
        }, 3000);

        if(typeof startAnimation === 'function') {
            startAnimation();
        }
        // Cargar tareas completadas si la pestaña está activa
        if (document.getElementById('viewCompleted').style.display !== 'none') {
            await renderCompletedTasksUI();
        }
    } catch (e) {
        console.error("Error al iniciar agentes:", e);
    }
});

function selectAgent(id) {
    selectedAgentId = id;
    const agent = agents.find(a => a.id === id);
    if(agent) {
        document.getElementById('selectedAgentName').innerText = `${agent.icon} ${agent.name}`;
    } else {
        document.getElementById('selectedAgentName').innerText = '(ninguno)';
    }
    updateAgentsListUI();
    renderAgentHistory(agent);
}

function updateAgentsListUI() {
    const container = document.getElementById('agentsListContainer');
    if (document.getElementById('agentCountBadge')) document.getElementById('agentCountBadge').innerText = agents.length;
    
    if(!agents.length) { 
        container.innerHTML = '<div style="color:#7f8fa4; padding:8px;">— No hay agentes —</div>'; 
        return; 
    }
    
    let html = '';
    agents.forEach(agent => {
        let selectedClass = (selectedAgentId === agent.id) ? 'selected' : '';
        let apiBadge = (agent.skillData && agent.skillData.requiresApi) ? '<span class="badge-api required">API</span>' : '<span class="badge-api local">LOCAL</span>';
        let customBadge = (!agent.skillData && agent.isExternal) ? '<span class="badge-api required">EXT</span>' : apiBadge;
        
        html += `
        <div class="agent-card ${selectedClass}" data-id="${agent.id}" onclick="selectAgent(${agent.id})">
            <div class="agent-name">
                <span>${agent.icon} ${agent.name}</span>
                ${customBadge}
            </div>
            <div class="agent-status">
                <span>${agent.shortStatus || 'activo'}</span>
                <span>${agent.progress}%</span>
            </div>
            <div class="progress-container">
                <div class="progress-bar" style="width: ${agent.progress}%"></div>
            </div>
        </div>`;
    });
    container.innerHTML = html;
}

function renderAgentHistory(agent) {
    const historyContainer = document.getElementById('historyLog');
    if(!agent) {
        historyContainer.innerHTML = '';
        return;
    }
    let html = '';
    const logs = agent.history || [];
    logs.slice().reverse().forEach(log => {
        html += `<div class="log-entry"><span class="log-time">[${log.time}]</span> ${log.action}</div>`;
    });
    historyContainer.innerHTML = html;
}

async function updateAgentProgress(agent, percent, status) {
    agent.progress = Math.min(100, Math.max(0, percent));
    if(status) agent.shortStatus = status;
    if(percent >= 100) {
        agent.state = 'idle';
        agent.shortStatus = 'completado';
        await saveLog(agent, `Tarea completada al 100%`);
        
        const taskObj = {
            id: Date.now() + Math.floor(Math.random()*1000),
            agentId: agent.id,
            agentName: agent.name,
            taskDescription: agent.currentTask || "Tarea finalizada",
            completedAt: new Date().toISOString(),
            details: agent.history.slice(-1)[0]?.action || "Completado exitosamente"
        };
        await saveCompletedTask(taskObj);
        agent.currentTask = "";
        
        if (typeof renderCompletedTasksUI === 'function') renderCompletedTasksUI();
    }
    updateAgentsListUI();
    await saveAgent(agent);
}

async function notifySupervisor(finishedAgent) {
    // Supervisor opcional, solo si existe un agente llamado Supervisor con API key válida
    let supervisor = agents.find(a => a.name === "Supervisor" && a.apiKey && a.apiType);
    if(!supervisor || supervisor.id === finishedAgent.id) return;
    
    supervisor.state = 'thinking';
    supervisor.bubbleText = "👀 Revisando...";
    supervisor.bubbleTimer = 60;
    let prompt = `El agente ${finishedAgent.name} acaba de terminar una tarea. Escribe un mensaje muy corto (máx 15 palabras) validando o felicitando su trabajo como si fueras su estricto pero justo supervisor.`;
    let reply = await callExternalAPI(supervisor, prompt);
    supervisor.state = 'working';
    supervisor.shortStatus = "supervisando";
    supervisor.bubbleText = reply.substring(0, 70);
    supervisor.bubbleTimer = 180;
    addChatMsg(supervisor.name, `Sobre ${finishedAgent.name}: ${reply}`);
    await saveLog(supervisor, `Supervisó tarea de ${finishedAgent.name}.`);
    updateAgentsListUI();
}

function addChatMsg(sender, text) {
    const chatDiv = document.getElementById('chatLog');
    const msgDiv = document.createElement('div');
    msgDiv.innerHTML = `<strong style="color:#58a6ff;">[${sender}]:</strong> ${text}`;
    chatDiv.appendChild(msgDiv);
    chatDiv.scrollTop = chatDiv.scrollHeight;
    if(chatDiv.children.length > 50) chatDiv.removeChild(chatDiv.children[0]);
}

async function sendToAgent() {
    const input = document.getElementById('chatInput');
    const msg = input.value.trim();
    if(!msg) return;
    const agent = agents.find(a => a.id === selectedAgentId);
    if(!agent) { addChatMsg("Sistema", "Selecciona un agente."); return; }
    
    addChatMsg("Tú → "+agent.name, msg);
    input.value = '';
    agent.state = 'thinking';
    agent.shortStatus = "🤔 pensando...";
    agent.bubbleText = "🤔 ...";
    agent.bubbleTimer = 60;
    await saveLog(agent, `Mensaje recibido: "${msg.substring(0, 30)}..."`);
    updateAgentsListUI();

    setTimeout(async () => {
        let reply = "No configurado.";
        if(agent.isExternal && agent.apiKey) {
            reply = await callExternalAPI(agent, msg);
        } else if(agent.skillData) {
            if(agent.skillData.requiresApi && !agent.apiKey) {
                reply = agent.skillData.needsApiMessage || "⚠️ Skill requiere API Key.";
            } else {
                reply = agent.skillData.process(msg, agent.apiKey);
            }
        }
        agent.state = 'working';
        agent.shortStatus = "✅ respondiendo";
        agent.bubbleText = reply.substring(0, 70);
        agent.bubbleTimer = 120;
        
        if(msg.toLowerCase().includes("crea") || msg.toLowerCase().includes("haz") || msg.toLowerCase().includes("analiza") || msg.toLowerCase().includes("dame")) {
            agent.currentTask = msg;
            agent.progress = 10;
            await saveLog(agent, `Iniciando tarea: ${msg.substring(0,20)}... Progreso 10%`);
            simulateProgress(agent);
        } else {
            await saveLog(agent, `Respuesta enviada.`);
        }
        addChatMsg(agent.name, reply.substring(0, 300));
        updateAgentsListUI();
        renderAgentHistory(agent);
    }, 1000);
}

function simulateProgress(agent) {
    if(agent.progressInterval) clearInterval(agent.progressInterval);
    agent.progressInterval = setInterval(() => {
        if(agent.progress < 100) {
            let add = Math.floor(Math.random() * 20) + 10;
            updateAgentProgress(agent, agent.progress + add, "trabajando...");
        } else {
            clearInterval(agent.progressInterval);
            agent.bubbleText = "✅ ¡Terminado!";
            agent.bubbleTimer = 100;
        }
    }, 2000);
}

async function callExternalAPI(agent, message) {
    try {
        if(!agent.apiKey && agent.apiType !== 'custom') return "⚠️ Falta API Key para el agente externo.";
        
        if(agent.apiType === 'openai') {
            const res = await fetch('https://api.openai.com/v1/chat/completions', {
                method:'POST', headers:{'Content-Type':'application/json','Authorization':`Bearer ${agent.apiKey}`},
                body:JSON.stringify({model: agent.model || 'gpt-3.5-turbo', messages:[{role:'user',content:message}]})
            });
            const data = await res.json();
            if(!res.ok) return `Error OpenAI: ${data.error?.message || res.statusText}`;
            return data.choices?.[0]?.message?.content || "Respuesta vacía de OpenAI.";
        } else if(agent.apiType === 'gemini') {
            const modelToUse = agent.model || 'gemini-1.5-flash-latest';
            const url = `https://generativelanguage.googleapis.com/v1beta/models/${modelToUse}:generateContent?key=${agent.apiKey}`;
            const res = await fetch(url, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ contents: [{ parts: [{ text: message }] }] })
            });
            const data = await res.json();
            if(!res.ok) return `Error Gemini: ${data.error?.message || res.statusText}`;
            return data.candidates?.[0]?.content?.parts?.[0]?.text || "Respuesta vacía de Gemini.";
        } else if(agent.apiType === 'anthropic') {
            const res = await fetch('https://api.anthropic.com/v1/messages', {
                method: 'POST',
                headers: { 'x-api-key': agent.apiKey, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
                body: JSON.stringify({ model: agent.model || 'claude-3-haiku-20240307', max_tokens: 1024, messages: [{ role: 'user', content: message }] })
            });
            const data = await res.json();
            if(!res.ok) return `Error Anthropic: ${data.error?.message || res.statusText}`;
            return data.content?.[0]?.text || "Respuesta vacía de Anthropic.";
        } else {
            return `[API Custom (Simulada)]: Recibí tu mensaje: "${message}" (conectado a servidor G:/)`;
        }
    } catch(e) {
        return `⚠️ Error: ${e.message}`;
    }
}

async function executePMCommand() {
    const cmd = document.getElementById('pmCommand').value.trim();
    if(!cmd) return;
    addChatMsg("👔 PM", `Orden: ${cmd}`);
    document.getElementById('pmCommand').value = '';
    const lowerCmd = cmd.toLowerCase();

    if(lowerCmd.includes("crear") && lowerCmd.includes("agente")) {
        let newSkill = { 
            name: "🧠 New Agent", skillType: "custom", icon: "✨", requiresApi: false,
            process: (input) => "✨ Nuevo agente procesando: " + input 
        };
        if(lowerCmd.includes("seguridad")) {
            newSkill.name = "🛡️ Security Agent";
            newSkill.skillType = "security";
            newSkill.icon = "🔒";
            newSkill.process = (input) => "🔒 Análisis de seguridad: Revisión de vulnerabilidades completada. " + input;
        }
        let newAgent = {
            id: nextId++,
            name: newSkill.name,
            skillType: newSkill.skillType,
            skillData: newSkill,
            isExternal: false,
            icon: newSkill.icon,
            color: `#${Math.floor(Math.random()*0x88aaaa+0x447777).toString(16)}`,
            shortStatus: "listo",
            state: 'idle',
            progress: 0,
            currentTask: "",
            history: [{ time: new Date().toLocaleTimeString(), action: "Agente creado por Project Manager." }],
            worldX: 0, worldY: 0, targetDesk: null, atDesk: false
        };
        assignDeskToAgent(newAgent);
        agents.push(newAgent);
        await saveAgent(newAgent);
        addChatMsg("Sistema", `✨ Nuevo agente "${newSkill.name}" creado.`);
        updateAgentsListUI();
    } 
    else if(lowerCmd.includes("estado") || lowerCmd.includes("reporte")) {
        let report = `📊 Reporte: ${agents.length} agentes. `;
        let working = agents.filter(a => a.progress > 0 && a.progress < 100).length;
        report += `${working} trabajando actualmente. Proyectos en G: sincronizados.`;
        addChatMsg("Project Manager", report);
    } 
    else if(lowerCmd.includes("asignar") && lowerCmd.includes("tarea")) {
        let match = lowerCmd.match(/asignar tarea (?:a|para) (.+?)(?: (?:con|de) (\d+)%)?$/i);
        let targetAgent = null;
        let progressToSet = 5;
        if (match) {
            let nameQuery = match[1].toLowerCase().trim();
            targetAgent = agents.find(a => a.name.toLowerCase().includes(nameQuery) || (a.skillType && a.skillType.toLowerCase().includes(nameQuery)));
            if (match[2]) progressToSet = parseInt(match[2], 10);
        }
        if(!targetAgent && agents.length > 0) targetAgent = agents[0];
        if(targetAgent) {
            targetAgent.currentTask = cmd;
            addChatMsg("Project Manager", `📌 Tarea asignada a ${targetAgent.name}`);
            targetAgent.bubbleText = "📋 Tarea recibida";
            targetAgent.bubbleTimer = 100;
            targetAgent.state = 'working';
            targetAgent.progress = progressToSet;
            await saveLog(targetAgent, `PM asignó nueva tarea: "${cmd}"`);
            simulateProgress(targetAgent);
            updateAgentsListUI();
        }
    } 
    else {
        let targetAgent = agents.find(a => a.state === 'idle' && !a.isExternal);
        if(!targetAgent && agents.length > 0) targetAgent = agents[Math.floor(Math.random() * agents.length)];
        if(targetAgent) {
            targetAgent.currentTask = cmd;
            addChatMsg("Project Manager", `📋 Analizando orden... Tarea "${cmd.substring(0, 30)}..." asignada a ${targetAgent.name}.`);
            targetAgent.bubbleText = "📝 Nueva orden PM";
            targetAgent.bubbleTimer = 100;
            targetAgent.state = 'working';
            targetAgent.progress = 5;
            await saveLog(targetAgent, `PM derivó orden directa: "${cmd}"`);
            simulateProgress(targetAgent);
            updateAgentsListUI();
        } else {
            addChatMsg("Project Manager", `No hay agentes disponibles para procesar la orden.`);
        }
    }
}

// Modal logic para agentes externos
const modal = document.getElementById('agentModal');
if (document.getElementById('openModalBtn')) {
    document.getElementById('openModalBtn').onclick = () => { modal.style.display = 'flex'; };
    document.getElementById('closeModalBtn').onclick = () => { modal.style.display = 'none'; };
    document.getElementById('confirmAgentBtn').onclick = async () => {
        let name = document.getElementById('agentName').value.trim();
        let type = document.getElementById('agentType').value;
        let apiKey = document.getElementById('apiKey').value.trim();
        let model = document.getElementById('modelName').value.trim();
        if(!name) { alert("Nombre requerido"); return; }
        let newAgent = {
            id: nextId++,
            name: name,
            isExternal: true,
            apiType: type,
            apiKey: apiKey,
            model: model,
            icon: "🌐",
            color: `#${Math.floor(Math.random()*0x88aaaa+0x447777).toString(16)}`,
            shortStatus: "conectado",
            state: 'idle',
            progress: 0,
            currentTask: "",
            history: [{ time: new Date().toLocaleTimeString(), action: "Agente externo vinculado." }],
            worldX: 0, worldY: 0, targetDesk: null, atDesk: false
        };
        assignDeskToAgent(newAgent);
        agents.push(newAgent);
        await saveAgent(newAgent);
        updateAgentsListUI();
        modal.style.display = 'none';
        addChatMsg("Sistema", `➕ Agente externo "${name}" vinculado.`);
        document.getElementById('apiKey').value = '';
        document.getElementById('agentName').value = '';
    };
}

async function renderCompletedTasksUI() {
    const container = document.getElementById('completedTasksLog');
    if (!container) return;
    try {
        const tasks = await loadCompletedTasks();
        if (tasks.length === 0) {
            container.innerHTML = '<div style="color:#7f8fa4; padding:15px; text-align:center;">No hay tareas completadas aún.</div>';
            return;
        }
        let html = '';
        tasks.forEach(task => {
            let d = new Date(task.completedAt);
            html += `<div class="log-entry" style="margin-bottom:8px; padding-bottom:8px; border-bottom:1px solid #30363d;">
                        <div style="color:#58a6ff; font-weight:bold;">✅ ${task.agentName}</div>
                        <div style="font-size:11px; margin:4px 0;">"${task.taskDescription}"</div>
                        <div class="log-time" style="font-size:10px;">${d.toLocaleDateString()} ${d.toLocaleTimeString()} - ${task.details}</div>
                    </div>`;
        });
        container.innerHTML = html;
    } catch (e) {
        console.error("Error al cargar tareas completadas:", e);
    }
}

// Listeners
if (document.getElementById('sendChatBtn')) {
    document.getElementById('sendChatBtn').addEventListener('click', sendToAgent);
    document.getElementById('chatInput').addEventListener('keypress', (e) => { if(e.key === 'Enter') sendToAgent(); });
    document.getElementById('execPmBtn').addEventListener('click', executePMCommand);
}