"""Self-contained HTML for the pre-package review. No remote scripts, art or fonts."""

import base64
import html
from collections import Counter

from loot_sources import BOSSES, SOURCES, WOWHEAD, icy_url, method_url, primary_url


def esc(s):
    return html.escape(str(s), quote=True)


def link(url, label):
    return f'<a target="_blank" rel="noopener noreferrer" href="{esc(url)}">{esc(label)}</a>'


def item_link(uid, name):
    if not uid:
        return esc(name)
    return link(f"{WOWHEAD}item={uid}", name) + f' <small>#{uid}</small>'


def percent(item):
    if not item or not item["count"]:
        return None
    return 100 * item["count"] / item["sample"]


def rate(item):
    value = percent(item)
    if value is None:
        return '<span class="muted">—</span>'
    digits = 2 if value < 1 else 1
    return f'{value:.{digits}f}% <small>{item["count"]:,} / {item["sample"]:,}</small>'


def difference(row):
    a, b = percent(row["old"]), percent(row["new"])
    if a is None or b is None:
        return "—"
    diff = b - a
    if abs(diff) < .0000001:
        return "—"
    if abs(diff) < .005:
        return ("+" if diff > 0 else "−") + "&lt;0.01"
    return f'{diff:+.2f}'.replace("-", "−")


def item_row(row):
    status, boss, src = row["status"], row["boss"], row["source"]
    encounter = link(primary_url(src), BOSSES[boss]) if src else "All bosses"
    if boss == 11:
        encounter += f'<small>{esc(SOURCES[src][1])}</small>'
    item = row["new"] or row["old"]
    fields = [item["kind"] or "Unknown type", item["slot"], f'ilvl {item["level"]}', item["classes"]]
    detail = " · ".join(esc(s) for s in fields if s)
    return (f'<tr data-status="{status}" data-boss="{boss}"><td>{item_link(row["id"], row["name"])}'
            f'<small>{detail}</small></td><td>{encounter}</td><td>{rate(row["old"])}</td>'
            f'<td>{rate(row["new"])}</td><td>{difference(row)}</td>'
            f'<td><span class="tag {status}">{status}</span></td></tr>')


def note(n):
    b = n["boss"]
    return (f'<li><strong>{item_link(n["id"], n["name"])}</strong> · {esc(BOSSES[b])}'
            f'<p>{esc(n["message"])}</p><small>{link(icy_url(b), "Icy Veins")} &nbsp; '
            f'{link(method_url(b), "Method")}</small></li>')


def source_row(s):
    b, source = s["boss"], s["source"]
    new = f'{s["after"]:,}' if s["after"] else "Unavailable"
    state = "Held" if s["held"] else "Checked"
    return (f'<tr><td>{b:02} &nbsp;{esc(BOSSES[b])}</td><td>{link(primary_url(source), s["name"])}</td>'
            f'<td>{s["before"]:,} → {new}</td><td>{s["items"]} → {s["found"] or "—"}</td>'
            f'<td>{link(icy_url(b), "Icy Veins")} &nbsp; {link(method_url(b), "Method")}</td>'
            f'<td>{state}</td></tr>')


def render(report, code, logo):
    rows = report["rows"]
    stats = Counter(r["status"] for r in rows)
    issues = report["findings"]
    known = report["known"]
    failures = report["errors"]
    held = stats["Missing"] + stats["Held"] + stats["Unavailable"] + stats["Candidate"]
    if failures:
        title = "Incomplete source check"
    elif stats["New"] or stats["Updated"]:
        title = "Loot changes to review"
    elif held or issues:
        title = "Source differences to review"
    else:
        title = "No loot changes"
    cards = [("New drops", stats["New"]), ("Updated records", stats["Updated"]),
             ("Held or missing", held), ("Unchanged", stats["Same"] + stats["Quest"])]
    metrics = "".join(f'<div><b>{n}</b>{label}</div>' for label, n in cards)
    order = ["New", "Candidate", "Missing", "Held", "Updated", "Unavailable", "Same", "Quest"]
    ordered = sorted(rows, key=lambda r: (order.index(r["status"]), r["boss"], r["name"].casefold()))
    table = "".join(item_row(r) for r in ordered)
    source_table = "".join(source_row(s) for s in report["sources"])
    problems = "".join(f'<li>{link(e["url"], "Source page")} · {esc(e["reason"])}</li>' for e in failures)
    problems += "".join(note(n) for n in issues)
    notice = f'<section class="warn"><h2>Check before approving</h2><ul>{problems}</ul></section>' if problems else ""
    exceptions = "".join(note(n) for n in known)
    options = "".join(f'<option value="{i}">{esc(name)}</option>' for i, name in enumerate(BOSSES))
    choices = "".join(f'<option value="{s}">{s} ({stats[s]})</option>' for s in order if stats[s])
    display = " selected" if stats["Updated"] + stats["New"] + held else ""
    icon = base64.b64encode(logo).decode("ascii")
    delta = esc(report["patch"]) if report["patch"] else "No file edits proposed."
    checked = report["checked"][:19].replace("T", " ") + " UTC"
    measured = sum(1 for r in rows if r["old"] and r["old"]["count"])
    instructions = ("Resolve missing sources before applying updates." if failures else
                    "Review the proposed edits before approval. Held tables stay as installed." if report["patch"] else
                    "The current loot file can stay as it is. Packaging still needs approval.")
    if stats["Candidate"]:
        instructions += " New items marked Candidate need verification and are excluded from the proposed edits."
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>Lock In! · Hyjal loot review</title><style>{STYLE}</style></head>
<body><main>
<header><img alt="" width="48" height="48" src="data:image/png;base64,{icon}">
<div><strong>Lock In! &nbsp; / &nbsp; Hyjal Summit</strong><small>v{esc(report["version"])} &nbsp;·&nbsp; Checked {esc(checked)}</small></div>
<code>Review {esc(code)}</code></header>
<h1>{title}</h1><p class="intro">{instructions}</p>
<div class="stats">{metrics}</div>
<div class="line"><span>Wowhead {report["wowhead"]}/{len(SOURCES)} tables</span>
<span>Icy Veins {report["icy"]}/13 bosses</span><span>Method {report["method"]}/13 bosses</span>
<span>{report["current"]} installed → {report["proposed"]} proposed</span></div>
{notice}
<details><summary>Known exceptions ({len(known)})</summary><ul>{exceptions}</ul>
<p>Undying Leaf stays in the shared quest list. The number of eligible players is unknown.</p></details>
<details><summary>Sources and sample sizes ({len(SOURCES)})</summary><div class="scroll">
<table><thead><tr><th>Encounter</th><th>Wowhead</th><th>Sample size</th><th>Items</th>
<th>Guides</th><th>Status</th></tr></thead><tbody>{source_table}</tbody></table></div></details>
<details><summary>Proposed file edits ({len(report["files"])})</summary><pre>{delta}</pre></details>
<section class="catalog"><h2>Item comparison</h2>
<div class="controls">
<label>Search<input type="search" id="search" placeholder="Item name, ID, type or boss"></label>
<label>Encounter<select id="boss"><option value="">All encounters</option>{options}</select></label>
<label>Show<select id="filter"><option value="">All items</option>
<option value="changes"{display}>Differences</option>{choices}</select></label>
<button type="button" id="reset">Reset</button></div>
<p class="help">The installed snapshot from {esc(report["snapshot"])} has {measured} measured rates.
Each rate uses its source’s own sample. The change column shows percentage points.
A dash means no usable rate or no change. Counts are shown as drops / records.</p>
<div class="scroll"><table class="items"><caption aria-live="polite" id="count">{len(rows)} rows</caption>
<thead><tr><th>Item</th><th>Encounter</th><th>Installed</th><th>Wowhead</th><th>Change</th><th>Status</th></tr></thead>
<tbody id="rows">{table}</tbody></table></div><p id="empty" hidden>No matches. Try another item or reset the filters.</p></section>
<footer>Local release review · No ZIP, upload or game save is created by this report.</footer>
</main><script>{SCRIPT}</script></body></html>
"""


STYLE = """
*{box-sizing:border-box}body{margin:0;background:#101319;color:#e6ebef;font:15px/1.5 "Segoe UI",sans-serif;
font-variant-numeric:tabular-nums;color-scheme:dark}main{max-width:1180px;padding:28px 4vw 44px;margin:auto}
header,.line,.controls{display:flex;align-items:center;gap:15px;flex-wrap:wrap}header{padding-bottom:20px;
border-bottom:1px solid #41444d}header strong{font-size:17px}header code{margin-left:auto;font-size:13px;color:#c4cede}
h1,h2,p{margin:0}h1{font-size:clamp(29px,4vw,42px);letter-spacing:-1.2px;margin:28px 0 2px;color:#ffe2a0}
h2{font-size:22px;margin-bottom:12px}.intro,.help,small,.muted,footer{color:#b8c2cc}small{font-size:13px;display:block}
strong small,td:first-child>a+small{display:inline;color:#9faec2;font-weight:400;margin-left:4px}
.stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin:24px 0 16px}
.stats div,.warn{background:#1d232d;border:1px solid #323c49;border-radius:10px;padding:14px 18px;color:#c2cbd6}
.stats b{display:block;line-height:1.18;font-size:31px;font-weight:600;color:#fafbff;margin-bottom:4px}
.line{font-size:14px;color:#c7d8eb;margin-bottom:25px;gap:8px 25px}.line span:last-child{margin-left:auto}
details{border-top:1px solid #333a45}summary{padding:13px 2px;font-weight:600;cursor:pointer;color:#e5d7bf}
details[open]{padding-bottom:16px}li{margin:10px 0}li p{color:#c4d0dd}ul{padding-left:24px}
.warn{border-color:#865938;background:#2d2118;margin-bottom:20px}.warn h2{color:#ffda99}.warn li{overflow-wrap:anywhere}
a{color:#aed7ff;text-decoration:none}a:hover,summary:hover{text-decoration:underline}pre{overflow:auto;
background:#0c0f14;border-radius:6px;padding:16px;max-height:400px;white-space:pre-wrap;overflow-wrap:anywhere}
.catalog{margin-top:18px;border-top:1px solid #52545b;padding-top:25px}.controls{align-items:end;gap:12px}
label{display:grid;gap:5px;color:#ced6e2;font-size:13px;flex:1}label:first-child{flex:2}
input,select,button{border-radius:6px;border:1px solid #4b586b;background:#1b222c;padding:9px 12px;font:15px "Segoe UI",sans-serif;
min-width:0;width:100%;height:42px}button{width:auto;cursor:pointer;color:#ffe2a0}button:hover{background:#353e4d}
:focus-visible{outline:2px solid #f7ce73;outline-offset:2px}.help,#empty{font-size:14px;margin:16px 0}
.scroll{overflow:auto}table{width:100%;text-align:left;border-collapse:collapse;font-size:14px}
caption{text-align:left;padding-bottom:9px;color:#bbc8da}thead{background:#232b37;color:#d3dce7}
td,th{padding:12px 10px;border-bottom:1px solid #303944;vertical-align:middle}td{min-width:100px}
.items td:first-child{min-width:230px}.items td:first-child a{font-size:15px;font-weight:600}
.items td:nth-child(3),.items td:nth-child(4),.items td:nth-child(5){white-space:nowrap}
tbody tr:hover{background:#1c232e}.tag{border-radius:4px;padding:4px 8px;background:#29333e;color:#c5d5e7}
.New,.Updated{color:#9aefd0;background:#153931}.Held,.Missing,.Unavailable,.Candidate{color:#ffbd97;background:#482a1e}
footer{font-size:13px;margin-top:26px}@media(max-width:720px){.stats{grid-template-columns:1fr 1fr}.stats div{padding:12px}
header code,.line span:last-child{margin-left:0}.controls{display:grid;grid-template-columns:1fr 1fr}label:first-child{grid-column:1/-1}
label{min-width:0}main{padding:20px 15px}}@media print{body{background:white;color:black;color-scheme:light}
*{color:#111!important}main{max-width:none;padding:0}.controls{display:none}.scroll{overflow:visible}tr{break-inside:avoid}}
"""
SCRIPT = r"""
const get=id=>document.getElementById(id);
const fields=['search','boss','filter'].map(get);
const rows=[...get('rows').rows];
const norm=s=>s.toLowerCase().replace(/['’]/g,'');
function filter(){
 const [text,boss,state]=fields.map(f=>f.value);
 const terms=norm(text.trim()).split(/\s+/);
 let count=0;
 for(const row of rows){
  const match=!state||row.dataset.status===state||
      (state==='changes'&&!['Same','Quest'].includes(row.dataset.status));
  row.hidden=!(match&&(!boss||boss===row.dataset.boss)&&terms.every(t=>norm(row.textContent).includes(t)));
  if(!row.hidden)count++;
 }
 get('count').textContent=count+' of '+rows.length+' rows';
 get('empty').hidden=!!count;
}
fields.forEach(f=>f.addEventListener('input',filter));
get('reset').onclick=()=>{fields.forEach(f=>f.value='');filter();fields[0].focus()};
filter();
"""
