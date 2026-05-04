# agents/content_agent.py
import openai
import datetime

def generate_content(topic):
    print("✍️ Generando contenido...")

    prompt = f"""
    Escribe un artículo SEO optimizado sobre:
    {topic}

    Incluye:
    - título llamativo
    - subtítulos
    - llamada a la acción
    """

    res = openai.ChatCompletion.create(
        model="gpt-4o",
        messages=[{"role":"user","content":prompt}]
    )

    content = res["choices"][0]["message"]["content"]

    filename = f"content_{datetime.datetime.now().timestamp()}.md"

    with open(filename, "w", encoding="utf-8") as f:
        f.write(content)

    print(f"✅ Guardado en {filename}")
    return filename