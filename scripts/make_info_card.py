"""Generate the DinamoDev terminal/neofetch information card."""
import html
import os

USER = os.getenv("GITHUB_USERNAME", "Dinamo-mrm")
rows = [
    ("Role", "AI Systems Architect"),
    ("Stack", "Python · Node · Supabase"),
    ("Focus", "Agents · Automation · SecBrain"),
    ("Infra", "Toshiba SERVER · Dell WORKER"),
    ("Mission", "Build → Test → Ship"),
]

svg = [f'''<svg xmlns="http://www.w3.org/2000/svg" width="490" height="270" viewBox="0 0 490 270">
<style>text{{font-family:ui-monospace,SFMono-Regular,Menlo,monospace}}</style>
<rect width="100%" height="100%" rx="14" fill="#0d1117" stroke="#30363d"/>
<circle cx="25" cy="25" r="5" fill="#ff5f56"/><circle cx="42" cy="25" r="5" fill="#ffbd2e"/><circle cx="59" cy="25" r="5" fill="#27c93f"/>
<text x="82" y="29" fill="#8b949e" font-size="11">neofetch · {html.escape(USER)}</text>
<text x="24" y="64" fill="#39d353" font-size="18">dinamodev@github</text>
<text x="24" y="82" fill="#30363d" font-size="11">────────────────────────────────────────</text>''']
for i, (key, value) in enumerate(rows):
    y = 112 + i * 29
    svg.append(f'<text x="24" y="{y}" fill="#69f0a0" font-size="12">{key:<9}</text><text x="135" y="{y}" fill="#c9d1d9" font-size="12">{html.escape(value)}</text><g opacity="0"><animate attributeName="opacity" from="0" to="1" dur=".35s" begin="{i * .14:.2f}s" fill="freeze"/></g>')
svg.append('<text x="24" y="255" fill="#8b949e" font-size="10">status: online · mode: autonomous engineering</text></svg>')
with open("info-card.svg", "w", encoding="utf-8") as handle:
    handle.write("".join(svg))
