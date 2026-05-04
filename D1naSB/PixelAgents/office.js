const canvas = document.getElementById('officeCanvas');
const ctx = canvas.getContext('2d');
ctx.imageSmoothingEnabled = false;

const TILE_SIZE = 32;
const MAP_W = 27;
const MAP_H = 17;

// Nuevos escritorios distribuidos en el Workspace (Lado izquierdo)
const desks = [];
for (let y of [3, 6, 9, 12, 15]) {
    for (let x of [2, 5, 8, 11, 14]) {
        desks.push({ x, y });
    }
}

let globalTime = 0;
let particles = [];

function assignDeskToAgent(agent) {
    let taken = agents.map(a => a.targetDesk).filter(d => d !== null);
    let freeDesk = desks.find(desk => !taken.some(t => t.x === desk.x && t.y === desk.y));
    if(!freeDesk) freeDesk = desks[Math.floor(Math.random() * desks.length)]; // Fallback
    agent.targetDesk = { x: freeDesk.x, y: freeDesk.y };
    
    // Si acaba de ser creado, aparecer en la puerta (0,0)
    if(agent.worldX === undefined) {
        agent.worldX = 0;
        agent.worldY = 0;
    }
}

function drawFloor() {
    for (let row = 0; row < MAP_H; row++) {
        for (let col = 0; col < MAP_W; col++) {
            let x = col * TILE_SIZE;
            let y = row * TILE_SIZE;
            
            // Workspace (Izquierda)
            if (col < 17) {
                ctx.fillStyle = ((col+row) % 2 === 0) ? '#a2aab2' : '#9ca4ac';
                ctx.fillRect(x, y, TILE_SIZE, TILE_SIZE);
                // Grid details
                ctx.fillStyle = 'rgba(255,255,255,0.1)';
                ctx.fillRect(x, y, TILE_SIZE, 1);
                ctx.fillRect(x, y, 1, TILE_SIZE);
            } 
            // Breakroom (Top Right)
            else if (col >= 17 && row < 8) {
                ctx.fillStyle = ((col+row) % 2 === 0) ? '#e6d8cc' : '#dfcebe';
                ctx.fillRect(x, y, TILE_SIZE, TILE_SIZE);
            } 
            // Server Room (Mid Right)
            else if (col >= 17 && row >= 8 && row < 13) {
                ctx.fillStyle = ((col+row) % 2 === 0) ? '#2b3a4a' : '#223040';
                ctx.fillRect(x, y, TILE_SIZE, TILE_SIZE);
                // Grid tech detail
                ctx.fillStyle = '#4c627a';
                ctx.fillRect(x+14, y+14, 4, 4);
            } 
            // Meeting Room (Bot Right)
            else {
                ctx.fillStyle = '#3a6285';
                ctx.fillRect(x, y, TILE_SIZE, TILE_SIZE);
                // Carpet texture
                if (Math.random() > 0.5) {
                    ctx.fillStyle = 'rgba(0,0,0,0.05)';
                    ctx.fillRect(x+4, y+4, 8, 8);
                }
            }
        }
    }
}

function drawWalls() {
    ctx.fillStyle = '#1e2430'; // Pared oscura base
    
    // Muro Exterior
    ctx.fillRect(0, 0, MAP_W * TILE_SIZE, TILE_SIZE);
    ctx.fillRect(0, 0, TILE_SIZE, MAP_H * TILE_SIZE);
    ctx.fillRect((MAP_W-1) * TILE_SIZE, 0, TILE_SIZE, MAP_H * TILE_SIZE);
    ctx.fillRect(0, (MAP_H-1) * TILE_SIZE, MAP_W * TILE_SIZE, TILE_SIZE);
    
    // Muro Separador Central
    ctx.fillRect(17 * TILE_SIZE, 0, TILE_SIZE, MAP_H * TILE_SIZE);
    
    // Muro entre Breakroom y Server room
    ctx.fillRect(17 * TILE_SIZE, 8 * TILE_SIZE, 10 * TILE_SIZE, TILE_SIZE);
    
    // Muro entre Server Room y Meeting Room
    ctx.fillRect(17 * TILE_SIZE, 13 * TILE_SIZE, 10 * TILE_SIZE, TILE_SIZE);

    // Decoración top wall (bordes azules)
    ctx.fillStyle = '#425870';
    ctx.fillRect(0, TILE_SIZE-4, MAP_W * TILE_SIZE, 4);
    
    // Puertas (Espacios vacíos en muros)
    ctx.fillStyle = '#a2aab2'; // Suelo del workspace para hacer hueco
    ctx.fillRect(17 * TILE_SIZE, 4 * TILE_SIZE, TILE_SIZE, TILE_SIZE); // Puerta Breakroom
    
    // Muro de cristal para Server Room
    ctx.fillStyle = 'rgba(88, 166, 255, 0.15)'; // Cristal
    ctx.fillRect(17 * TILE_SIZE, 8 * TILE_SIZE, TILE_SIZE, 5 * TILE_SIZE);
    ctx.fillStyle = '#425870'; // Marco de cristal
    for(let i=8; i<=12; i++) {
        ctx.fillRect(17 * TILE_SIZE, i * TILE_SIZE, TILE_SIZE, 2);
    }
    
    ctx.fillStyle = '#3a6285'; // Suelo meeting room
    ctx.fillRect(17 * TILE_SIZE, 15 * TILE_SIZE, TILE_SIZE, TILE_SIZE); // Puerta Meeting
}

function drawFurniture() {
    // ---- WORKSPACE DETAILS ----
    // Pizarra grande (Kanban Board)
    ctx.fillStyle = '#dcdcdc'; ctx.fillRect(1 * TILE_SIZE, 0 * TILE_SIZE + 10, 4 * TILE_SIZE, TILE_SIZE - 2);
    ctx.fillStyle = '#fff'; ctx.fillRect(1 * TILE_SIZE + 2, 0 * TILE_SIZE + 12, 4 * TILE_SIZE - 4, TILE_SIZE - 6);
    // Columnas Kanban
    ctx.fillStyle = '#e6edf3'; ctx.fillRect(1*TILE_SIZE+4, 14, 38, 24); ctx.fillRect(1*TILE_SIZE+44, 14, 38, 24); ctx.fillRect(1*TILE_SIZE+84, 14, 38, 24);
    // Post-its
    ctx.fillStyle = '#f85149'; ctx.fillRect(1*TILE_SIZE+8, 16, 8, 8); ctx.fillRect(1*TILE_SIZE+18, 16, 8, 8);
    ctx.fillStyle = '#d29922'; ctx.fillRect(1*TILE_SIZE+48, 16, 8, 8); ctx.fillRect(1*TILE_SIZE+48, 26, 8, 8);
    ctx.fillStyle = '#3fb950'; ctx.fillRect(1*TILE_SIZE+88, 16, 8, 8);
    ctx.fillStyle = '#161b22'; ctx.fillText("TODO  DOING  DONE", 1*TILE_SIZE+6, 12);

    // Pizarra Diagramas
    ctx.fillStyle = '#dcdcdc'; ctx.fillRect(6 * TILE_SIZE, 0 * TILE_SIZE + 10, 3 * TILE_SIZE, TILE_SIZE - 2);
    ctx.fillStyle = '#fff'; ctx.fillRect(6 * TILE_SIZE + 2, 0 * TILE_SIZE + 12, 3 * TILE_SIZE - 4, TILE_SIZE - 6);
    ctx.fillStyle = '#58a6ff'; ctx.fillRect(6 * TILE_SIZE + 10, 0 * TILE_SIZE + 16, 14, 8);
    ctx.fillStyle = '#d29922'; ctx.fillRect(6 * TILE_SIZE + 40, 0 * TILE_SIZE + 14, 20, 14);
    ctx.fillStyle = '#161b22'; ctx.fillRect(6 * TILE_SIZE + 24, 0 * TILE_SIZE + 20, 16, 2);

    // Estanterías (Bookshelves)
    for(let bx = 11; bx <= 13; bx += 2) {
        ctx.fillStyle = '#61391b'; ctx.fillRect(bx * TILE_SIZE, 0, TILE_SIZE*1.5, TILE_SIZE);
        ctx.fillStyle = '#8c5a35'; ctx.fillRect(bx * TILE_SIZE+2, 2, TILE_SIZE*1.5-4, TILE_SIZE-2);
        // Estantes
        ctx.fillStyle = '#4a2f1d'; ctx.fillRect(bx * TILE_SIZE+2, 12, TILE_SIZE*1.5-4, 2);
        ctx.fillRect(bx * TILE_SIZE+2, 24, TILE_SIZE*1.5-4, 2);
        // Libros
        ctx.fillStyle = '#a62d40'; ctx.fillRect(bx * TILE_SIZE+6, 4, 4, 8); ctx.fillRect(bx * TILE_SIZE+20, 16, 4, 8);
        ctx.fillStyle = '#3a6285'; ctx.fillRect(bx * TILE_SIZE+12, 4, 4, 8); ctx.fillRect(bx * TILE_SIZE+8, 16, 4, 8);
        ctx.fillStyle = '#3fb950'; ctx.fillRect(bx * TILE_SIZE+18, 4, 4, 8); ctx.fillRect(bx * TILE_SIZE+30, 16, 6, 8);
    }

    // Plantas
    let plants = [{x: 1, y: 1}, {x: 1, y: 15}, {x: 16, y: 1}, {x: 16, y: 15}, {x: 8, y: 8}];
    plants.forEach(p => {
        let px = p.x * TILE_SIZE + 16;
        let py = p.y * TILE_SIZE + 16;
        ctx.fillStyle = '#8c5a35'; // Maceta
        ctx.beginPath(); ctx.arc(px, py+8, 8, 0, Math.PI, false); ctx.fill();
        ctx.fillStyle = '#4a8241'; // Hojas
        ctx.beginPath(); ctx.arc(px-4, py, 6, 0, Math.PI*2); ctx.fill();
        ctx.beginPath(); ctx.arc(px+4, py, 6, 0, Math.PI*2); ctx.fill();
        ctx.beginPath(); ctx.arc(px, py-6, 6, 0, Math.PI*2); ctx.fill();
        ctx.fillStyle = '#5c9953'; // Hojas brillos
        ctx.beginPath(); ctx.arc(px, py-2, 4, 0, Math.PI*2); ctx.fill();
    });

    // Relojes zona superior
    [2, 3.5, 5, 6.5, 8].forEach(xOff => {
        let cx = xOff * TILE_SIZE + 16;
        let cy = 0 * TILE_SIZE + 16;
        ctx.fillStyle = '#fff';
        ctx.beginPath(); ctx.arc(cx, cy, 10, 0, Math.PI*2); ctx.fill();
        ctx.strokeStyle = '#000'; ctx.lineWidth = 2;
        ctx.beginPath(); ctx.arc(cx, cy, 10, 0, Math.PI*2); ctx.stroke();
        ctx.fillStyle = '#000';
        ctx.fillRect(cx-1, cy-6, 2, 6); // Manecilla
        ctx.fillRect(cx, cy-1, 4, 2);
    });

    // Escritorios
    desks.forEach(desk => {
        let x = desk.x * TILE_SIZE;
        let y = desk.y * TILE_SIZE;
        // Sombra
        ctx.fillStyle = 'rgba(0,0,0,0.3)'; ctx.fillRect(x+4, y+12, TILE_SIZE, 20);
        // Mesa principal
        ctx.fillStyle = '#c58b54'; ctx.fillRect(x, y+8, TILE_SIZE, 18);
        ctx.fillStyle = '#a8713d'; ctx.fillRect(x, y+24, TILE_SIZE, 2); // Borde
        // Monitor
        ctx.fillStyle = '#1e2430'; ctx.fillRect(x+6, y+2, 20, 14);
        ctx.fillStyle = '#58a6ff'; ctx.fillRect(x+8, y+4, 16, 10); // Pantalla
        // Teclado
        ctx.fillStyle = '#fff'; ctx.fillRect(x+8, y+20, 16, 4);
        // Taza café
        ctx.fillStyle = '#f9f9f9'; ctx.fillRect(x+26, y+14, 4, 5);
        ctx.fillStyle = '#61391b'; ctx.fillRect(x+27, y+14, 2, 2);
    });

    // ---- BREAKROOM (Top Right) ----
    // Mesas de cafetería
    [19, 23].forEach(bx => {
        [2, 5].forEach(by => {
            let tx = bx * TILE_SIZE;
            let ty = by * TILE_SIZE;
            ctx.fillStyle = 'rgba(0,0,0,0.2)'; ctx.fillRect(tx+2, ty+8, 28, 20); // sombra
            ctx.fillStyle = '#bfa184'; ctx.fillRect(tx, ty+4, TILE_SIZE, TILE_SIZE-8); // Mesa
            // Sillas
            ctx.fillStyle = '#9c734b'; 
            ctx.fillRect(tx-6, ty+10, 6, 12); // Silla izq
            ctx.fillRect(tx+32, ty+10, 6, 12); // Silla der
        });
    });
    // Nevera
    ctx.fillStyle = '#dcdcdc'; ctx.fillRect(25*TILE_SIZE, TILE_SIZE, TILE_SIZE, TILE_SIZE*2);
    ctx.fillStyle = '#fff'; ctx.fillRect(25*TILE_SIZE+4, TILE_SIZE+4, TILE_SIZE-8, TILE_SIZE*2-8);
    // Arcade
    ctx.fillStyle = '#223366'; ctx.fillRect(23*TILE_SIZE, TILE_SIZE, TILE_SIZE, TILE_SIZE*1.5);
    ctx.fillStyle = '#111'; ctx.fillRect(23*TILE_SIZE+4, TILE_SIZE+4, TILE_SIZE-8, 16);
    ctx.fillStyle = '#58a6ff'; ctx.fillRect(23*TILE_SIZE+6, TILE_SIZE+6, TILE_SIZE-12, 12);
    ctx.fillStyle = '#d29922'; ctx.fillRect(23*TILE_SIZE+4, TILE_SIZE+24, 24, 8); // Botones
    
    // ---- SERVER ROOM (Mid Right) ----
    const serverNames = ["MKB4K", "Bl0ck-HW3", "Z3N4", "4g3n"];
    // Racks
    for(let r=0; r<4; r++) {
        let sx = (19 + r*2) * TILE_SIZE;
        let sy = 9 * TILE_SIZE;
        ctx.fillStyle = '#161b22'; ctx.fillRect(sx, sy, TILE_SIZE*1.5, TILE_SIZE*3);
        ctx.fillStyle = '#30363d'; ctx.fillRect(sx+2, sy+2, TILE_SIZE*1.5-4, TILE_SIZE*3-4);
        
        // Etiqueta del servidor
        ctx.fillStyle = '#58a6ff'; ctx.font = "bold 9px monospace";
        ctx.fillText(serverNames[r], sx, sy - 6);
        
        // Luces LED animadas
        for(let led=0; led<6; led++) {
            let isOn = (Math.sin(globalTime * 0.1 + r*10 + led*5) > 0);
            ctx.fillStyle = isOn ? '#3fb950' : '#010409';
            ctx.fillRect(sx+6, sy+6 + led*14, 4, 4);
            
            let isOn2 = (Math.cos(globalTime * 0.15 + r*5 + led*7) > 0);
            ctx.fillStyle = isOn2 ? '#58a6ff' : '#010409';
            ctx.fillRect(sx+14, sy+6 + led*14, 4, 4);
            
            ctx.fillStyle = '#010409'; ctx.fillRect(sx+24, sy+6 + led*14, 16, 4); // Ventilación
        }
    }
    
    // Pantalla de Red Neuronal gigante (Estilo Obsidian Graph)
    ctx.fillStyle = '#010409'; ctx.fillRect(19*TILE_SIZE, 8*TILE_SIZE+4, 7*TILE_SIZE, TILE_SIZE-8);
    ctx.fillStyle = '#112233'; ctx.fillRect(19*TILE_SIZE+2, 8*TILE_SIZE+6, 7*TILE_SIZE-4, TILE_SIZE-12);
    
    // Nodos animados tipo Obsidian
    const numNodes = 15;
    let nodes = [];
    for(let n=0; n<numNodes; n++) {
        let nx = 19*TILE_SIZE + 10 + (n * 14) + Math.sin(globalTime*0.02 + n)*6;
        let ny = 8*TILE_SIZE + 16 + Math.cos(globalTime*0.03 + n*3)*8;
        nodes.push({x: nx, y: ny});
    }
    
    // Conectar nodos cercanos con líneas (edges)
    ctx.strokeStyle = 'rgba(127, 90, 240, 0.4)'; // Morado Obsidian
    ctx.lineWidth = 1;
    for(let i=0; i<nodes.length; i++) {
        for(let j=i+1; j<nodes.length; j++) {
            let dx = nodes[i].x - nodes[j].x;
            let dy = nodes[i].y - nodes[j].y;
            if(dx*dx + dy*dy < 400) { // Si están a menos de 20px
                ctx.beginPath(); ctx.moveTo(nodes[i].x, nodes[i].y); ctx.lineTo(nodes[j].x, nodes[j].y); ctx.stroke();
            }
        }
    }
    
    // Dibujar nodos (Puntos centrales cian, restos morados)
    for(let i=0; i<nodes.length; i++) {
        ctx.fillStyle = i % 4 === 0 ? '#2cb67d' : '#7f5af0'; 
        ctx.beginPath(); ctx.arc(nodes[i].x, nodes[i].y, i%4===0 ? 2.5 : 1.5, 0, Math.PI*2); ctx.fill();
    }

    // ---- MEETING ROOM (Bot Right) ----
    // Mesa grande
    ctx.fillStyle = 'rgba(0,0,0,0.3)'; ctx.fillRect(20*TILE_SIZE+4, 14*TILE_SIZE+8, 4*TILE_SIZE, 2*TILE_SIZE);
    ctx.fillStyle = '#8c5a35'; ctx.fillRect(20*TILE_SIZE, 14*TILE_SIZE+4, 4*TILE_SIZE, 2*TILE_SIZE);
    // Sillas
    ctx.fillStyle = '#a62d40';
    [20.5, 22, 23.5].forEach(cx => {
        ctx.fillRect(cx*TILE_SIZE, 14*TILE_SIZE-6, 16, 10); // Arriba
        ctx.fillRect(cx*TILE_SIZE, 16*TILE_SIZE+4, 16, 10); // Abajo
    });
    
    // Dispensador de Agua (Water cooler) en Breakroom
    ctx.fillStyle = '#dcdcdc'; ctx.fillRect(26*TILE_SIZE+4, TILE_SIZE*1.5, 16, 20); // base
    ctx.fillStyle = 'rgba(88,166,255,0.4)'; ctx.fillRect(26*TILE_SIZE+6, TILE_SIZE*1.5-12, 12, 12); // botella agua
    ctx.fillStyle = '#58a6ff'; ctx.fillRect(26*TILE_SIZE+8, TILE_SIZE*1.5+4, 2, 4); // grifo azul
    ctx.fillStyle = '#f85149'; ctx.fillRect(26*TILE_SIZE+14, TILE_SIZE*1.5+4, 2, 4); // grifo rojo
}

function drawAgentWithAnim(agent, screenX, screenY, time) {
    const w = 24, h = 28;
    const x = screenX + 4;
    const y = screenY + 2;
    
    let isBlinking = (Math.sin(time * 0.05 + agent.id) > 0.95);
    
    // Cuerpo Base
    ctx.fillStyle = agent.color || '#3fb950';
    ctx.fillRect(x, y+10, w, h-10); // Torso
    
    // Cabeza
    ctx.fillStyle = '#f0c695'; // Piel
    ctx.fillRect(x+2, y+2, 20, 14);
    
    // Animaciones según estado
    switch(agent.state) {
        case 'idle':
            let breathY = Math.sin(time * 0.05) * 1;
            ctx.fillStyle = agent.color;
            ctx.fillRect(x, y+10 + breathY, w, h-10 - breathY);
            
            ctx.fillStyle = '#010409';
            if(isBlinking) {
                ctx.fillRect(x+6, y+8, 4, 1); ctx.fillRect(x+14, y+8, 4, 1);
            } else {
                ctx.fillRect(x+6, y+6, 4, 4); ctx.fillRect(x+14, y+6, 4, 4);
            }
            break;
            
        case 'thinking':
            let eyebrowYThink = -1;
            ctx.fillStyle = '#010409';
            ctx.fillRect(x+6, y+4 + eyebrowYThink, 4, 1); // Ceja izq
            ctx.fillRect(x+14, y+3 + eyebrowYThink, 4, 1); // Ceja der (más arriba)
            
            if(!isBlinking) {
                ctx.fillRect(x+7, y+5, 2, 3); ctx.fillRect(x+15, y+5, 2, 3);
            } else {
                ctx.fillRect(x+6, y+6, 4, 1); ctx.fillRect(x+14, y+6, 4, 1);
            }
            
            ctx.fillStyle = '#1f2937';
            ctx.beginPath(); ctx.arc(x+24, y+4, 6, 0, Math.PI*2); ctx.fill();
            ctx.fillStyle = '#e3b341'; ctx.font = "bold 12px monospace"; ctx.fillText("?", x+21, y+8);
            break;
            
        case 'working':
            let eyebrowYWork = 1;
            ctx.fillStyle = '#010409';
            ctx.fillRect(x+6, y+4 + eyebrowYWork, 4, 1); // Cejas fruncidas
            ctx.fillRect(x+14, y+4 + eyebrowYWork, 4, 1);
            
            if(isBlinking) {
                ctx.fillRect(x+6, y+8, 4, 1); ctx.fillRect(x+14, y+8, 4, 1);
            } else {
                ctx.fillRect(x+6, y+6, 4, 4); ctx.fillRect(x+14, y+6, 4, 4);
            }
            // Boca parlante o sonrisa
            if (agent.bubbleTimer > 0) {
                let mouthW = 6 + Math.sin(time * 0.5) * 2;
                ctx.fillStyle = '#3b2b2a';
                ctx.fillRect(x+8, y+13, mouthW, 3);
            } else {
                ctx.fillStyle = '#010409';
                ctx.fillRect(x+8, y+12, 8, 2); ctx.fillRect(x+6, y+11, 2, 2); ctx.fillRect(x+16, y+11, 2, 2); // Sonrisa
            }
            
            // Brazo trabajando
            let armOscillation = (time % 10) < 5 ? 0 : 2;
            ctx.fillStyle = '#f0c695';
            ctx.fillRect(x+18, y+14 + armOscillation, 6, 4);
            
            if(agent.atDesk && Math.random() < 0.2) {
                particles.push({
                    x: x + 16, y: y + 16,
                    vx: (Math.random() - 0.5) * 2, vy: (Math.random() * -2) - 1,
                    life: 30, char: ['1','0','{','}',';'][Math.floor(Math.random()*5)],
                    color: agent.color || '#58a6ff'
                });
            }
            break;
    }
    
    // Boca parlante general (si habla en idle)
    if (agent.state === 'idle' && agent.bubbleTimer > 0) {
        let mouthW = 6 + Math.sin(time * 0.5) * 2;
        ctx.fillStyle = '#3b2b2a';
        ctx.fillRect(x+8, y+13, mouthW, 3);
    }
    
    // Caminar (8 frames)
    if(!agent.atDesk && (Math.abs(agent.vx) > 0 || Math.abs(agent.vy) > 0)) {
        let walkFrame = Math.floor(time / 5) % 8;
        ctx.fillStyle = '#161b22';
        
        let legL = y+h-4; let legR = y+h-4;
        let armL = y+14; let armR = y+14;

        if (walkFrame === 0 || walkFrame === 4) { legL = y+h-2; legR = y+h-2; }
        else if (walkFrame === 1 || walkFrame === 7) { legL = y+h-3; legR = y+h-2; armL = y+15; armR = y+13; }
        else if (walkFrame === 2 || walkFrame === 6) { legL = y+h-4; legR = y+h-2; armL = y+16; armR = y+12; }
        else if (walkFrame === 3 || walkFrame === 5) { legL = y+h-2; legR = y+h-4; armL = y+13; armR = y+15; }

        ctx.fillRect(x+4, legL, 6, 4); // Pierna Izq
        ctx.fillRect(x+14, legR, 6, 4); // Pierna Der
        
        // Brazos moviéndose
        ctx.fillStyle = agent.color || '#3fb950';
        ctx.fillRect(x-2, armL, 4, 8); // Brazo Izq
        ctx.fillRect(x+22, armR, 4, 8); // Brazo Der

    } else {
        ctx.fillStyle = '#161b22'; ctx.fillRect(x+4, y+h-4, 6, 4); ctx.fillRect(x+14, y+h-4, 6, 4);
    }
    
    // Labels UI: Área/Skill
    ctx.fillStyle = 'rgba(0,0,0,0.7)'; ctx.fillRect(screenX-6, screenY-18, 55, 14);
    ctx.fillStyle = '#58a6ff'; ctx.font = "bold 9px monospace"; 
    let label = agent.skillType ? agent.skillType.substring(0, 8) : agent.name.substring(0, 8);
    ctx.fillText(label, screenX-4, screenY-8);
    
    // Progress bar above head
    if(agent.progress > 0 && agent.progress < 100) {
        ctx.fillStyle = '#161b22'; ctx.fillRect(screenX-6, screenY-22, 55, 3);
        ctx.fillStyle = '#3fb950'; ctx.fillRect(screenX-6, screenY-22, (agent.progress/100)*55, 3);
    }
}

function updateAgentsMovement() {
    for(let agent of agents) {
        if(!agent.targetDesk) continue;
        const targetX = agent.targetDesk.x * TILE_SIZE;
        const targetY = agent.targetDesk.y * TILE_SIZE;
        let dx = targetX - agent.worldX;
        let dy = targetY - agent.worldY;
        
        agent.vx = 0; agent.vy = 0;
        if(Math.abs(dx) < 1 && Math.abs(dy) < 1) {
            agent.worldX = targetX; agent.worldY = targetY; agent.atDesk = true;
        } else {
            let speed = 1.5;
            agent.vx = Math.sign(dx) * Math.min(speed, Math.abs(dx));
            agent.vy = Math.sign(dy) * Math.min(speed, Math.abs(dy));
            agent.worldX += agent.vx; agent.worldY += agent.vy; agent.atDesk = false;
        }
    }
}

function drawParticles() {
    for(let i=particles.length-1; i>=0; i--) {
        let p = particles[i];
        p.x += p.vx; p.y += p.vy; p.life--;
        ctx.fillStyle = p.color || `rgba(88, 166, 255, ${p.life/30})`;
        ctx.globalAlpha = p.life/30;
        ctx.font = "10px monospace"; ctx.fillText(p.char, p.x, p.y);
        ctx.globalAlpha = 1.0;
        if(p.life <= 0) particles.splice(i, 1);
    }
}

function renderOffice() {
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    
    drawFloor();
    drawWalls();
    drawFurniture();
    
    let sortedAgents = [...agents].sort((a,b) => a.worldY - b.worldY);
    for(let agent of sortedAgents) {
        let screenX = agent.worldX;
        let screenY = agent.worldY;
        drawAgentWithAnim(agent, screenX, screenY, globalTime);
        
        if(agent.bubbleText && agent.bubbleTimer > 0) {
            ctx.font = "12px monospace";
            let metrics = ctx.measureText(agent.bubbleText);
            let bubbleW = Math.max(60, metrics.width + 16);
            ctx.fillStyle = "rgba(1, 4, 9, 0.9)"; ctx.fillRect(screenX+10, screenY-40, bubbleW, 22);
            ctx.strokeStyle = "#d29922"; ctx.strokeRect(screenX+10, screenY-40, bubbleW, 22);
            ctx.fillStyle = "#e6edf3"; ctx.fillText(agent.bubbleText, screenX+16, screenY-26);
            agent.bubbleTimer -= 1;
        }
    }
    
    drawParticles();
    globalTime++;
}

function startAnimation() {
    function loop() {
        updateAgentsMovement();
        renderOffice();
        requestAnimationFrame(loop);
    }
    requestAnimationFrame(loop);
}
