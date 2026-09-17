"""Render a self-contained animated GitHub-style contribution heatmap."""
import html, json
from datetime import date, timedelta

PALETTE = ["#161b22", "#0e4429", "#006d32", "#26a641", "#39d353", "#69f0a0"]
WIDTH, HEIGHT = 860, 190


def main():
    with open("data/contributions.json", encoding="utf-8") as handle:
        data = json.load(handle)
    by_date = {item["date"]: item["level"] for item in data["days"]}
    end = date.today()
    start = end - timedelta(days=364)
    cells = []
    for index in range(365):
        current = start + timedelta(days=index)
        x = 30 + (index // 7) * 15
        y = 32 + (index % 7) * 15
        level = min(by_date.get(current.isoformat(), 0), 5)
        delay = (index // 7) * 0.018 + (index % 7) * 0.008
        cells.append(
            f'<rect x="{x}" y="{y}" width="11" height="11" rx="2" fill="{PALETTE[level]}" opacity="0">'
            f'<animate attributeName="opacity" from="0" to="1" dur="0.28s" begin="{delay:.3f}s" fill="freeze"/></rect>'
        )
    legend = ''.join(f'<rect x="{690 + i*15}" y="164" width="11" height="11" rx="2" fill="{color}"/>' for i, color in enumerate(PALETTE))
    total = sum(1 for item in data["days"] if item["level"] > 0)
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" viewBox="0 0 {WIDTH} {HEIGHT}">
<style>text{{font-family:ui-monospace,SFMono-Regular,Menlo,monospace}}</style>
<rect width="100%" height="100%" rx="14" fill="#0d1117" stroke="#30363d"/>
<text x="30" y="19" fill="#8b949e" font-size="11">{html.escape(data["username"])} · live contribution activity</text>
{''.join(cells)}
<text x="30" y="178" fill="#8b949e" font-size="10">{total} active days · streak {data.get('current_streak', 0)} days</text>
<text x="650" y="173" fill="#8b949e" font-size="10">Less</text>{legend}<text x="795" y="173" fill="#8b949e" font-size="10">More</text>
</svg>'''
    with open("contrib-heatmap.svg", "w", encoding="utf-8") as handle:
        handle.write(svg)


if __name__ == "__main__":
    main()
