const DB_NAME = 'PixelAgentsDB';
const DB_VERSION = 2;
const STORE_AGENTS = 'agents';
const STORE_COMPLETED_TASKS = 'completedTasks';

let db;

function initDB() {
    return new Promise((resolve, reject) => {
        const request = indexedDB.open(DB_NAME, DB_VERSION);
        request.onupgradeneeded = (event) => {
            const database = event.target.result;
            if (!database.objectStoreNames.contains(STORE_AGENTS)) {
                database.createObjectStore(STORE_AGENTS, { keyPath: 'id' });
            }
            if (!database.objectStoreNames.contains(STORE_COMPLETED_TASKS)) {
                database.createObjectStore(STORE_COMPLETED_TASKS, { keyPath: 'id' });
            }
        };
        request.onsuccess = (event) => {
            db = event.target.result;
            resolve(db);
        };
        request.onerror = (event) => {
            console.error("Error inicializando IndexedDB:", event.target.error);
            reject(event.target.error);
        };
    });
}

function loadAllAgents() {
    return new Promise((resolve, reject) => {
        if (!db) return reject("DB no inicializada");
        const transaction = db.transaction([STORE_AGENTS], "readonly");
        const store = transaction.objectStore(STORE_AGENTS);
        const request = store.getAll();
        request.onsuccess = (event) => resolve(event.target.result || []);
        request.onerror = (event) => reject(event.target.error);
    });
}

function saveAgent(agent) {
    return new Promise((resolve, reject) => {
        if (!db) return reject("DB no inicializada");
        const transaction = db.transaction([STORE_AGENTS], "readwrite");
        const store = transaction.objectStore(STORE_AGENTS);
        const agentToSave = {
            id: agent.id,
            name: agent.name,
            isExternal: agent.isExternal,
            apiType: agent.apiType,
            apiKey: agent.apiKey,
            model: agent.model,
            icon: agent.icon,
            color: agent.color,
            skillType: agent.skillType || (agent.skillData ? agent.skillData.skillType : 'custom'),
            shortStatus: agent.shortStatus,
            state: agent.state,
            progress: agent.progress || 0,
            currentTask: agent.currentTask || "",
            history: agent.history || [],
            worldX: agent.worldX,
            worldY: agent.worldY,
            targetDesk: agent.targetDesk,
            atDesk: agent.atDesk
        };
        const request = store.put(agentToSave);
        request.onsuccess = () => resolve();
        request.onerror = (e) => reject(e.target.error);
    });
}

async function saveLog(agent, action) {
    if (!agent.history) agent.history = [];
    const timestamp = new Date().toLocaleTimeString();
    agent.history.push({ time: timestamp, action: action });
    if (agent.history.length > 50) agent.history.shift();
    await saveAgent(agent);
}

function saveCompletedTask(task) {
    return new Promise((resolve, reject) => {
        if (!db) return reject("DB no inicializada");
        const transaction = db.transaction([STORE_COMPLETED_TASKS], "readwrite");
        const store = transaction.objectStore(STORE_COMPLETED_TASKS);
        const request = store.put(task);
        request.onsuccess = () => resolve();
        request.onerror = (e) => reject(e.target.error);
    });
}

function loadCompletedTasks() {
    return new Promise((resolve, reject) => {
        if (!db) return reject("DB no inicializada");
        const transaction = db.transaction([STORE_COMPLETED_TASKS], "readonly");
        const store = transaction.objectStore(STORE_COMPLETED_TASKS);
        const request = store.getAll();
        request.onsuccess = (event) => {
            let tasks = event.target.result || [];
            tasks.sort((a, b) => new Date(b.completedAt) - new Date(a.completedAt));
            resolve(tasks);
        };
        request.onerror = (event) => reject(event.target.error);
    });
}