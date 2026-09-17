"""Fetch public GitHub contribution calendar without a token."""
import json, os, re
from datetime import datetime
import requests
from bs4 import BeautifulSoup

USER = os.getenv("GITHUB_USERNAME", "Dinamo-mrm")
URL = f"https://github.com/users/{USER}/contributions"

def main():
    r = requests.get(URL, timeout=30, headers={"User-Agent":"profile-art-bot/1.0"})
    r.raise_for_status()
    soup = BeautifulSoup(r.text, "html.parser")
    days=[]
    for cell in soup.select("td.ContributionCalendar-day[data-date]"):
        days.append({"date":cell.get("data-date"), "level":int(cell.get("data-level",0))})
    if not days:
        for cell in soup.select("td[data-date]"):
            days.append({"date":cell.get("data-date"), "level":int(cell.get("data-level",0))})
    if not days: raise RuntimeError("No contribution cells found; GitHub markup may have changed")
    total=sum(d["level"]>0 for d in days)
    payload={"username":USER,"fetched_at":datetime.utcnow().isoformat()+"Z","days":days,"active_days":total}
    os.makedirs("data",exist_ok=True)
    with open("data/contributions.json","w",encoding="utf-8") as f: json.dump(payload,f,indent=2)
    print(f"Fetched {len(days)} days for {USER}")
if __name__=="__main__": main()
