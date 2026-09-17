<div align="center">

# `Dinamo-mrm` · AI Systems Builder

<code>dinamodev@github ~ $ ./contributions.sh</code>

<img src="./contrib-heatmap.svg" width="860" alt="Animated GitHub contribution heatmap" />

<br><br>

<code>dinamodev@github ~ $ whoami</code>

<table><tr>
<td valign="top"><img src="./avi-ascii.svg" width="370" alt="ASCII identity card" /></td>
<td valign="top"><img src="./info-card.svg" width="490" alt="Developer information card" /></td>
</tr></table>

<p>
<a href="https://github.com/Dinamo-mrm">GitHub</a> ·
<a href="https://github.com/Dinamo-mrm/DinamoDev-Agents">DinamoDev Agents</a>
</p>

</div>

## Local generation

```bash
python -m pip install -r scripts/requirements.txt
python scripts/fetch_contributions.py
python scripts/render_heatmap_svg.py
python scripts/make_info_card.py
```

The contribution calendar is collected from GitHub's public HTML endpoint and requires no token. The workflow refreshes the generated assets daily.
