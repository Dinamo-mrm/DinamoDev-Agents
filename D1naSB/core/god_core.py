# core/god_core.py
from core.planner import plan_task
from agents.content_agent import generate_content
from agents.money_agent import monetize
from agents.learning_agent import learn

def run(objective):
    print(f"\n👑 OBJETIVO: {objective}")

    steps = plan_task(objective)

    results = []

    for step in steps:
        print(f"\n➡️ {step}")

        if "contenido" in step:
            result = generate_content(step)

        elif "monetizar" in step:
            result = monetize(step)

        else:
            result = f"Paso ejecutado: {step}"

        results.append(result)

    learn(objective, results)