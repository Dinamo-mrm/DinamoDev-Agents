import json, os, html
from collections import defaultdict
PALETTE=["#161b22","#0e4429","#006d32","#26a641","#39d353","#69f0a0"]
W,H=860,170

def main():
    with open("data/contributions.json",encoding="utf-8") as f: data=json.load(f)
    days=data["days"][-371:]
    by_date={d["date"]:d["level"] for d in days}
    from datetime import date,timedelta
    end=date.today(); start=end-timedelta(days=364)
    cells=[]
    for i in range(365):
        d=start+timedelta(days=i); x=30+(i//7)*15; y=28+(i%7)*15
        lvl=by_date.get(d.isoformat(),0); delay=(i//7)*0.025+(i%7)*0.01
        cells.append(f'<rect x="{x}" y="{y}" width="11" height="11" rx="2" fill="{PALETTE[min(lvl,5)]}" opacity="0"><animate attributeName="opacity" from="0" to="1" dur=".35s" begin="{delay:.2f}s" fill="freeze"/></rect>')
    svg=f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}"><style>text{{font-family:ui-monospace,monospace}}</style><rect width="100%" height="100%" rx="12" fill="#0d1117" stroke="#30363d"/><text x="30" y="18" fill="#8b949e" font-size="11">{html.escape(data["username"])} · contribution activity</text>{''.join(cells)}<text x="30" y="153" fill="#8b949e" font-size="10">Less</text>'''
    for i,c in enumerate(PALETTE): svg+=f'<rect x="62" y="145" width="11" height="11" rx="2" fill="{c}"/><text x="{80+i*0}" y="0"/>' if i==0 else f'<rect x="{62+i*15}" y="145" width="11" height="11" rx="2" fill="{c}"/>'
    svg+='''<text x="155" y="153" fill="#8b949e" font-size="10">More</text></svg>'''
    with open("contrib-heatmap.svg","w",encoding="utf-8") as f:f.write(svg)
if __name__=="__main__":main()
