#!/usr/bin/env python3
"""Write an animated contact sheet of every doge.

Usage: make-gallery.py <output folder>   (writes index.html and copies the sheets beside it)
"""
import html
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GROUPS = [
    ("First reminder", "happy"),
    ("After one or two snoozes", "nudge"),
    ("After three or more", "sassy"),
    ("Wrapping up", "stretch"),
    ("Focus timer", "focused"),
    ("After 10pm, and in December", "night|festive"),
]


def main(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    source = (ROOT / "Sources/Doge.swift").read_text()
    cases = re.findall(r'case (\w+) = "(doge-[\w-]+)"', source)
    timing = source.split("var frameDurations")[1].split("var posterFrame")[0]
    captions = source.split("var captions")[1].split("var mutterings")[0]
    css, body = [], []
    for title, prefix in GROUPS:
        body.append(f"<h2>{title}</h2>\n<div class=grid>")
        for case, name in cases:
            if not re.match(prefix, case):
                continue
            shutil.copy(ROOT / f"Resources/images/{name}-sheet.webp", out)
            value = re.search(rf"case \.{case}: return (.+)", timing)[1]
            repeat = re.match(r"Array\(repeating: ([\d.]+), count: 8\)", value)
            durations = [float(repeat[1])] * 8 if repeat else [float(d) for d in value.strip("[]").split(",")]
            total, elapsed, frames = sum(durations), 0.0, ""
            for i, duration in enumerate(durations):
                frames += f"{elapsed / total * 100:.2f}%{{background-position:{i % 4 * 100 / 3:.3f}% {i // 4 * 100}%}}"
                elapsed += duration
            css.append(f"@keyframes {case}{{{frames}}}#{case}{{background-image:url({name}-sheet.webp);animation:{case} {total:.2f}s step-end infinite}}")
            caption = re.search(rf'case \.{case}: return \["((?:[^"\\]|\\.)*)"', captions)
            text = html.escape(caption[1].replace('\\"', '"')) if caption else ""
            label = " ".join(name.split("-")[3:])
            body.append(f'<figure><div class=doge id={case} role=img aria-label="Doge: {label}"></div><figcaption>{text}</figcaption></figure>')
        body.append("</div>")
    (out / "index.html").write_text(f"""<!doctype html>
<html lang=en>
<meta charset=utf-8>
<meta name=viewport content="width=device-width,initial-scale=1">
<title>So Break doges</title>
<style>
body{{background:#FFF9E3;color:#100F0F;font:16px/1.4 ui-rounded,system-ui,sans-serif;margin:32px auto;max-width:980px;padding:0 20px}}
h1{{font-size:28px;margin:0}}h2{{font-size:19px;margin:40px 0 8px}}a{{color:inherit}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,210px),1fr));gap:20px}}
figure{{margin:0;text-align:center}}figcaption{{font-weight:600;text-wrap:balance}}
.doge{{width:180px;height:180px;margin:auto;background-size:400% 200%}}
@media (prefers-reduced-motion:reduce){{.doge{{animation:none!important}}}}
{chr(10).join(css)}
</style>
<h1>So Break doges</h1>
<p>From <a href="https://github.com/peterhartree/sobreak">So Break</a>, a menu bar break reminder for macOS.</p>
{chr(10).join(body)}
</html>
""")


main(Path(sys.argv[1]))
