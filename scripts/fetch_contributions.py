"""Fetch GitHub contribution calendar and derive useful profile statistics."""
import json, os
from collections import defaultdict
from datetime import date, datetime, timedelta
import requests
from bs4 import BeautifulSoup

USER = os.getenv("GITHUB_USERNAME", "Dinamo-mrm")
URL = f"https://github.com/users/{USER}/contributions"


def streaks(days):
    active = {d["date"] for d in days if d["level"] > 0}
    today = date.today()
    current = 0
    cursor = today
    while cursor.isoformat() in active:
        current += 1
        cursor -= timedelta(days=1)
    longest = best_day = 0
    for d in days:
        longest = max(longest, d["level"])
        if d["level"] > best_day:
            best_day = d["level"]
    return current, longest, best_day


def main():
    response = requests.get(URL, timeout=30, headers={"User-Agent": "DinamoDev-profile-art/1.0"})
    response.raise_for_status()
    soup = BeautifulSoup(response.text, "html.parser")
    days = []
    for cell in soup.select("td[data-date]"):
        try:
            level = int(cell.get("data-level", "0"))
        except ValueError:
            level = 0
        days.append({"date": cell["data-date"], "level": level})
    if not days:
        raise RuntimeError("GitHub contribution calendar markup changed or is unavailable")
    days.sort(key=lambda item: item["date"])
    current, longest, best_day = streaks(days)
    monthly = defaultdict(int)
    for item in days:
        if item["level"]:
            monthly[item["date"][:7]] += 1
    payload = {
        "username": USER,
        "fetched_at": datetime.utcnow().isoformat(timespec="seconds") + "Z",
        "days": days[-371:],
        "total_active_days": sum(item["level"] > 0 for item in days),
        "current_streak": current,
        "longest_level": longest,
        "best_level": best_day,
        "monthly_active_days": dict(monthly),
    }
    os.makedirs("data", exist_ok=True)
    with open("data/contributions.json", "w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=2)
    print(f"Fetched {len(days)} contribution cells for {USER}")


if __name__ == "__main__":
    main()
