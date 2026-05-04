// Definición de skills locales mejoradas con acceso a datos simulados de servidores
const PREDEFINED_SKILLS = [
    { 
        id: 1, name: "🎨 Algorithmic Art", skillType: "algorithmic-art", shortDesc: "Arte generativo p5.js", icon: "🎨", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("gradiente")) {
                return `🌀 Generando código p5.js: Aplicando gradientes lineales y radiales usando la función lerpColor() con interpolación suave de parámetros estéticos.`;
            }
            if (lower.includes("círculo") || lower.includes("ruido") || lower.includes("animación") || lower.includes("partícula")) {
                return `🌀 Generando código p5.js: Usando ruido Perlin en un lienzo de 800x600 con miles de partículas en flujo. La gravedad simulada se aplicará hacia el centro. (Inspirado en servidor G:\\DinaW7W\\Bl0ck-HW3)`;
            }
            return "🎨 ¿Qué concepto artístico exploramos hoy? Prueba pedir 'ruido', 'partículas' o 'gradiente'.";
        }
    },
    { 
        id: 2, name: "🎨 Canvas Design", skillType: "canvas-design", shortDesc: "Diseño visual y composición", icon: "🖌️", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("minimalista")) return "📐 Diseño Minimalista: Usa fondo blanco (#ffffff), tipografía Inter en gris oscuro (#333), y márgenes generosos de 40px. (Inspirado en carpeta D1naSB)";
            if (lower.includes("cyberpunk") || lower.includes("neon")) return "🌃 Cyberpunk Design: Fondo negro oscuro (#0d0d1a), acentos neón (#00ffcc, #ff00ff) y bordes resplandecientes. (Referencia: PixelAgents Pro)";
            return "🖌️ Analizando composición: Te sugiero mantener un balance asimétrico y la regla de los tercios. ¿Qué estilo buscas?";
        }
    },
    { 
        id: 3, name: "🎨 Theme Factory", skillType: "theme-factory", shortDesc: "Aplicación de temas UI", icon: "🌈", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("ocean")) return "🌊 Tema Ocean aplicado: Paleta de azules profundos (#003366) y cyan (#00cccc). Tipografía limpia sin serifas. (Sincronizado con .obsidian)";
            if (lower.includes("pastel")) return "🌸 Tema Pastel aplicado: Tonos suaves como lavanda (#e6e6fa) y menta (#98ff98). Estética amigable.";
            return "🌈 Constructor de temas listo. Pide un tema como 'ocean', 'pastel' o 'dark mode'.";
        }
    },
    { 
        id: 4, name: "🧑‍💻 Frontend Design", skillType: "frontend-design", shortDesc: "Estructuras HTML/CSS", icon: "✨", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("botón") || lower.includes("boton")) {
                return "✨ Código generado:\n`<button style=\"padding:10px 20px; background:#58a6ff; color:#fff; border-radius:5px; border:none;\">Click</button>`\n(Estilo basado en UI/UX Pro Max)";
            }
            if (lower.includes("tarjeta") || lower.includes("card")) {
                return "✨ Código de tarjeta:\n`<div style=\"border:1px solid #ccc; padding:15px; border-radius:8px; box-shadow:0 2px 5px rgba(0,0,0,0.1);\"><h3>Título</h3><p>Contenido</p></div>`";
            }
            return "✨ UI Architect listo. Pídeme que diseñe un 'botón', 'tarjeta' o 'menú'.";
        }
    },
    { 
        id: 5, name: "📄 DocX Creator", skillType: "docx", shortDesc: "Documentos Word", icon: "📝", requiresApi: false,
        process: (input) => {
            if(input.length > 20) return `📄 Estructurando documento sobre: "${input.substring(0, 20)}...". Agregando título principal, índice y 3 secciones corporativas estándar. (Documento guardado en G:/D1naSB)`;
            return "📄 Creador DocX: Dame un tema o título y armaré la estructura del documento.";
        }
    },
    { 
        id: 6, name: "📊 XLSX Analyst", skillType: "xlsx", shortDesc: "Análisis numérico", icon: "📊", requiresApi: false,
        process: (input) => {
            const numbers = input.match(/\d+(?:\.\d+)?/g);
            if (numbers && numbers.length > 1) {
                let sum = numbers.reduce((a,b)=>a+parseFloat(b),0);
                let avg = sum / numbers.length;
                return `📊 Análisis: Se detectaron ${numbers.length} valores. Suma = ${sum}, Promedio = ${avg.toFixed(2)}. ¿Exporto los resultados a Excel? (Hoja de cálculo vinculada a servidor G:)`;
            }
            return "📊 Analista de datos esperando. Introduce una serie de números separados por comas para analizarlos.";
        }
    },
    { 
        id: 7, name: "📑 PDF Processor", skillType: "pdf", shortDesc: "Metadatos PDF", icon: "📑", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if(lower.includes("extraer") || lower.includes("leer")) return "📑 Simulando extracción... Se detectaron 5 páginas, 3 tablas y título: 'Reporte Anual'. Texto extraído guardado en portapapeles. (PDF almacenado en carpeta data)";
            return "📑 Procesador PDF activo. ¿Quieres 'extraer' texto, leer metadatos o unir archivos?";
        }
    },
    { 
        id: 8, name: "📽️ PPTX Presenter", skillType: "pptx", shortDesc: "Estructura de presentaciones", icon: "📽️", requiresApi: false,
        process: (input) => {
            if(input.length > 10) return `🎬 Propuesta de 5 slides para "${input.substring(0,15)}": 1) Portada, 2) Problema, 3) Solución, 4) Casos de Éxito, 5) Contacto. (Presentación guardada en G:\\DinaW7W\\Z3N4)`;
            return "🎬 Dame el tema de tu charla y te propondré una estructura ganadora para tus diapositivas.";
        }
    },
    { 
        id: 9, name: "🧪 WebApp Tester", skillType: "webapp-testing", shortDesc: "Pruebas Playwright simuladas", icon: "🧪", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if(lower.includes("login") || lower.includes("acceso")) return "🧪 [Playwright] Simulación: Navegando a /login. Ingresando credenciales de prueba. Click en submit. Assertion: Dashboard visible ✅ (Tiempo: 1.2s) - Proyecto MiroFish validado.";
            return "🧪 Ingeniero de QA. Solicita probar un flujo como 'login', 'checkout' o 'registro'.";
        }
    },
    { 
        id: 10, name: "🎬 Slack GIF Creator", skillType: "slack-gif-creator", shortDesc: "Storyboard para GIFs", icon: "🎬", requiresApi: false,
        process: (input) => {
            if (input.includes("feliz") || input.includes("celebrar")) return "🎥 GIF propuesto: Personaje pixel art saltando con confeti. 12 frames, bucle infinito, fondo transparente. (Basado en agente animado)";
            return "🎥 Describe la emoción o mensaje que quieres transmitir y diseñaré el storyboard del GIF.";
        }
    },
    { 
        id: 11, name: "📝 Doc Co-Author", skillType: "doc-coauthoring", shortDesc: "Edición y clarificación", icon: "✍️", requiresApi: false,
        process: (input) => {
            if(input.length > 20) return "✍️ Revisión: Sugiero cambiar el tono a uno más asertivo y dividir el segundo párrafo en viñetas para mayor claridad. (Documento almacenado en Obsidian como segundo cerebro)";
            return "✍️ Co-autor listo. Pega un párrafo de tu texto y te ayudaré a refinarlo o cambiarle el tono.";
        }
    },
    { 
        id: 12, name: "🏢 Internal Comms", skillType: "internal-comms", shortDesc: "Comunicados corporativos", icon: "🏢", requiresApi: false,
        process: (input) => {
            if(input.length > 15) return `📢 Borrador: "Estimado equipo, nos complace informarles sobre: ${input}. Saludos cordiales, RRHH." (Comunicado sincronizado con servidor G:/core)`;
            return "📢 Redactor de comunicados corporativos. Dime cuál es el asunto a informar.";
        }
    },
    // NUEVAS SKILLS PRIORITARIAS (basadas en los enlaces proporcionados)
    { 
        id: 13, name: "📓 Obsidian Markdown", skillType: "obsidian-markdown", shortDesc: "Gestión de notas y segundo cerebro", icon: "📓", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("crear nota") || lower.includes("nueva nota")) {
                return "📓 Creando nota en Obsidian: 'Nota desde Pixel Agents'. Contenido: " + input + ". Almacenada en vault .obsidian.";
            }
            if (lower.includes("buscar")) return "📓 Buscando en segundo cerebro: Encontradas 3 notas relacionadas.";
            return "📓 Segundo cerebro activo. Usa 'crear nota' o 'buscar' para interactuar con Obsidian.";
        }
    },
    { 
        id: 14, name: "🧠 Brainstorming", skillType: "brainstorming", shortDesc: "Estructuración de ideas", icon: "💡", requiresApi: false,
        process: (input) => {
            if (input.length > 10) return `💡 Lluvia de ideas sobre "${input}": 1) Investigación preliminar, 2) Prototipo rápido, 3) Validación con usuarios. ¿Qué fase prefieres?`;
            return "💡 Facilitador de ideas. Proporcióname un tema y te ayudaré a desglosarlo.";
        }
    },
    { 
        id: 15, name: "🦍 Caveman Code", skillType: "caveman", shortDesc: "Código ultra conciso", icon: "🦍", requiresApi: false,
        process: (input) => {
            return "⚡ CAVE MODE: " + input.split(' ').slice(0,12).join(' ').toLowerCase() + " -> solución: optimizar, minimizar tokens, evitar over-engineering. Código resultante: `x=>x*2` (funcional y breve).";
        }
    },
    { 
        id: 16, name: "📈 SEO Audit", skillType: "seo-audit", shortDesc: "Optimización para buscadores", icon: "📈", requiresApi: false,
        process: (input) => {
            return "🔍 SEO Audit: Analizando sitio. Recomiendo mejorar meta descripciones, usar encabezados jerárquicos y optimizar imágenes. La velocidad de carga mejoraría con lazy loading. (Informe guardado en G:\\DinaW7W\\MKB4K)";
        }
    },
    { 
        id: 17, name: "🐙 Create PR (GitHub)", skillType: "create-pr", shortDesc: "Automatización Pull Requests", icon: "🐙", requiresApi: true, needsApiMessage: "Necesitas token de GitHub para usar Create PR. Vincula un agente externo con API key de GitHub.",
        process: (input, apiKey=null) => {
            if (!apiKey) return "⚠️ Se requiere API Key de GitHub para crear pull requests. Conéctalo desde el botón '+'.";
            return "🐙 Pull request creado en el repositorio MiroFish. Revisa los cambios en GitHub.";
        }
    },
    { 
        id: 18, name: "📓 Notion API", skillType: "notion-api", shortDesc: "Integración con Notion", icon: "📓", requiresApi: true, needsApiMessage: "Skill Notion requiere API Key. Añade agente externo con clave de Notion.",
        process: (input, apiKey=null) => {
            if (!apiKey) return "⚠️ Notion API necesita clave. Conéctalo externamente.";
            return "📓 Conectando a Notion: Página creada en tu workspace con el contenido: " + input.substring(0,50);
        }
    },
    { 
        id: 19, name: "🐳 Docker Expert", skillType: "docker-expert", shortDesc: "Optimización contenedores", icon: "🐳", requiresApi: false,
        process: (input) => {
            return "🐳 Dockerfile optimizado: multi-stage build, imagen alpine, capas reducidas. (Proyecto alojado en G:/venv)";
        }
    },
    { 
        id: 20, name: "⚡ Fixing Motion Performance", skillType: "motion-performance", shortDesc: "Rendimiento de animaciones", icon: "⚡", requiresApi: false,
        process: (input) => {
            return "🎬 Optimización de animaciones: usa transform y opacity, evita layout thrashing. Aplicado a la oficina pixel. (Referencia: UI/UX Pro Max)";
        }
    },
    // Agente especial para el repositorio MiroFish
    { 
        id: 21, name: "🐟 MiroFish Agent", skillType: "mirofish", shortDesc: "Gestión del proyecto MiroFish", icon: "🐟", requiresApi: false,
        process: (input) => {
            let lower = input.toLowerCase();
            if (lower.includes("clonar")) return "🐟 Clonando repositorio https://github.com/666ghj/MiroFish en G:\\DinaW7W\\D1naSB\\4g3n... (simulado).";
            if (lower.includes("revisar código")) return "🐟 Revisando código del proyecto MiroFish: se encontraron 3 issues potenciales de rendimiento. Sugiero optimizar bucles y usar caché.";
            if (lower.includes("desplegar")) return "🐟 Desplegando MiroFish en entorno de pruebas... (simulado). Acceso mediante red neuronal reflejada con el gráfico de .obsidian.";
            return "🐟 Agente MiroFish listo. Órdenes: 'clonar repositorio', 'revisar código', 'desplegar'.";
        }
    }
];

function getSkillByType(skillType) {
    return PREDEFINED_SKILLS.find(s => s.skillType === skillType) || null;
}