import os
USER=os.getenv('GITHUB_USERNAME','Dinamo-mrm')
rows=[('Role','AI Systems Architect'),('Stack','Python · Node · Supabase'),('Focus','Agents · Automation · SecBrain'),('Mode','Build → Test → Ship')]
svg=['<svg xmlns="http://www.w3.org/2000/svg" width="490" height="250"><rect width="100%" height="100%" rx="12" fill="#0d1117" stroke="#30363d"/><text x="24" y="32" fill="#39d353" font-family="monospace" font-size="18">dinamodev@github</text><text x="24" y="53" fill="#8b949e" font-family="monospace" font-size="11">────────────────────────────────</text>']
for i,(k,v) in enumerate(rows):
 y=88+i*36; svg.append(f'<text x="24" y="{y}" fill="#69f0a0" font-family="monospace" font-size="13">{k:10}</text><text x="130" y="{y}" fill="#c9d1d9" font-family="monospace" font-size="13">{v}</text><animate attributeName="opacity" from="0" to="1" dur=".3s" begin="{i*.15}s" fill="freeze"/>')
svg.append('</svg>');open('info-card.svg','w',encoding='utf8').write(''.join(svg))
if __name__=='__main__': pass
