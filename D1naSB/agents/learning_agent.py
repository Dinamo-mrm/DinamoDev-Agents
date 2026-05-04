# agents/learning_agent.py
import json
import os

LOG_FILE = "data/logs.json"

def learn(objective, results):
    print("🧬 Aprendiendo...")

    data = {
        "objective": objective,
        "results": results
    }

    if not os.path.exists(LOG_FILE):
        with open(LOG_FILE, "w") as f:
            json.dump([], f)

    with open(LOG_FILE, "r+") as f:
        logs = json.load(f)
        logs.append(data)
        f.seek(0)
        json.dump(logs, f, indent=2)

    print("📊 Memoria actualizada")