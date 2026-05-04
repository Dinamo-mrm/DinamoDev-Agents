# core/planner.py
import openai

def plan_task(objective):
    prompt = f"""
    Divide este objetivo en pasos para generar dinero online:
    {objective}

    Usa palabras clave como:
    - contenido
    - monetizar
    """

    res = openai.ChatCompletion.create(
        model="gpt-4o",
        messages=[{"role":"user","content":prompt}]
    )

    return [x for x in res["choices"][0]["message"]["content"].split("\n") if x.strip()]