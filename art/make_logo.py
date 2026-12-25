"""Draws the logo of the mod collection: logo.svg/png (emblem, 512x512) and banner.svg/png (1280x640, also the size of
GitHub's social preview). The sun is a gear: mods. Run: python art/make_logo.py (Windows; Edge renders the PNGs)."""
import math, pathlib, subprocess, tempfile

HERE = pathlib.Path(__file__).resolve().parent
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

def pts(points): return " ".join(f"{x:.1f},{y:.1f}" for x, y in points)

def hexagon(cx, cy, r):
    return pts((cx + r * math.sin(math.radians(60 * i)), cy - r * math.cos(math.radians(60 * i))) for i in range(6))

def gear(cx, cy, r, teeth=16, depth=20):
    p, step = [], 2 * math.pi / teeth
    for i in range(teeth):
        for f, rad in ((-.30, r), (-.19, r + depth), (.19, r + depth), (.30, r)):
            a = (i + f) * step
            p.append((cx + rad * math.sin(a), cy - rad * math.cos(a)))
    return pts(p)

DEFS = """<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#070d2a"/><stop offset=".38" stop-color="#34205a"/>
<stop offset=".62" stop-color="#a5432f"/><stop offset=".78" stop-color="#ef8f45"/></linearGradient>
<linearGradient id="sun" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9a8"/><stop offset="1" stop-color="#ffb04d"/></linearGradient>
<radialGradient id="glow"><stop offset=".45" stop-color="#ffc46b" stop-opacity=".6"/><stop offset="1" stop-color="#ffc46b" stop-opacity="0"/></radialGradient>
<linearGradient id="ground" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8e3420"/><stop offset="1" stop-color="#35130f"/></linearGradient>
<linearGradient id="glass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8be9ff"/><stop offset=".55" stop-color="#2b7fb0"/><stop offset="1" stop-color="#123a63"/></linearGradient>
<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8eecff"/><stop offset="1" stop-color="#2f9fd0"/></linearGradient>
<clipPath id="hex"><polygon points="%s"/></clipPath>
<clipPath id="dome"><path d="M126 372A130 130 0 0 1 386 372Z"/></clipPath></defs>""" % hexagon(256, 256, 236)

STARS = [(150,150,2),(205,92,2.4),(262,62,1.6),(318,100,2),(352,112,2),(120,205,1.6),(425,185,1.6),(92,178,1.6)]

def dome():
    o = ['<path d="M126 372A130 130 0 0 1 386 372Z" fill="url(#glass)" fill-opacity=".9"/><g clip-path="url(#dome)">']
    # the town inside: towers with lit windows, and trees
    for x, y, w, c in ((172,322,30,"#dfe8f2"),(208,290,32,"#f4f7fb"),(246,264,36,"#ffffff"),(288,300,30,"#e8eef6"),(324,328,26,"#f5a040")):
        o.append(f'<path d="M{x} 380V{y+w/2}A{w/2} {w/2} 0 0 1 {x+w} {y+w/2}V380Z" fill="{c}"/>')
        for wy in range(int(y + w / 2 + 6), 352, 15):
            o.append(f'<rect x="{x+w*.24:.1f}" y="{wy}" width="{w*.52:.1f}" height="6" rx="1.5" fill="#1d5f8f"/>')
    for x, r in ((156,13),(200,10),(284,11),(322,10),(358,13)):
        o.append(f'<circle cx="{x}" cy="{362-r*.4:.1f}" r="{r}" fill="#4fc27a"/>')
    # the frame
    o.append('<g fill="none" stroke="#d6f7ff" stroke-width="3" stroke-opacity=".62">')
    for rx in (46, 94): o.append(f'<ellipse cx="256" cy="372" rx="{rx}" ry="130"/>')
    for y, w in ((322,122),(276,90)): o.append(f'<path d="M{256-w} {y}Q256 {y-20} {256+w} {y}"/>')
    o.append('</g><path d="M150 352A112 112 0 0 1 214 268" fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" stroke-opacity=".55"/></g>')
    o.append('<path d="M126 372A130 130 0 0 1 386 372" fill="none" stroke="#eafbff" stroke-width="6"/>')
    o.append('<rect x="112" y="366" width="288" height="20" rx="8" fill="#eef2f7"/><rect x="112" y="378" width="288" height="8" rx="4" fill="#a9b6c6"/>')
    for x in range(136, 392, 30): o.append(f'<circle cx="{x}" cy="373" r="2.6" fill="#33c3ee"/>')
    return "".join(o)

def emblem():
    o = [f'<g clip-path="url(#hex)"><rect width="512" height="512" fill="url(#sky)"/>']
    o += [f'<circle cx="{x}" cy="{y}" r="{r}" fill="#fff"/>' for x, y, r in STARS]
    o.append('<circle cx="256" cy="262" r="205" fill="url(#glow)"/>')
    o.append(f'<polygon points="{gear(256, 262, 134)}" fill="url(#sun)" stroke="url(#sun)" stroke-width="6" stroke-linejoin="round"/>')
    o.append('<path d="M0 372L70 318L112 344L150 326L200 372H320L372 322L408 346L452 306L512 350V512H0Z" fill="#6b2a2c"/>')
    o.append('<path d="M0 372Q256 352 512 372V512H0Z" fill="url(#ground)"/>')
    o.append('<g fill="#5a1f17"><ellipse cx="190" cy="424" rx="34" ry="7"/><ellipse cx="318" cy="438" rx="24" ry="5"/><ellipse cx="256" cy="462" rx="16" ry="4"/></g>')
    o.append(dome() + '</g>')
    o.append(f'<polygon points="{hexagon(256, 256, 236)}" fill="none" stroke="#0b1430" stroke-width="22" stroke-linejoin="round"/>')
    o.append(f'<polygon points="{hexagon(256, 256, 236)}" fill="none" stroke="url(#rim)" stroke-width="10" stroke-linejoin="round"/>')
    return "".join(o)

def rover(x, y, s):
    wheels = "".join(f'<circle cx="{c}" cy="66" r="13" fill="#1d1f2b"/><circle cx="{c}" cy="66" r="5" fill="#9aa5b5"/>' for c in (18, 52, 86))
    return (f'<g transform="translate({x} {y}) scale({s})"><path d="M18 4V32" stroke="#dfe6ee" stroke-width="4"/><circle cx="18" cy="2" r="6" fill="#f5a040"/>'
        f'<path d="M58 32L66 10H92L100 32Z" fill="#f5a040"/><path d="M70 16H89L93 28H66Z" fill="#8be9ff"/><rect x="2" y="30" width="102" height="28" rx="5" fill="#e9eef4"/>{wheels}'
        '<g fill="none" stroke="#5fd6fa" stroke-width="4" stroke-linecap="round"><path d="M30 -8A14 14 0 0 1 30 12"/><path d="M40 -15A24 24 0 0 1 40 19"/></g></g>')

def banner():
    font = 'font-family="Segoe UI, Arial, sans-serif"'
    o = ['<rect width="1280" height="640" fill="url(#sky)"/>']
    for i in range(70):  # fixed pseudo-random stars, none behind the text or the emblem
        x, y = (i*397+61)%1280, (i*173+29)%290
        if (560 < x < 1230 and y > 135) or (80 < x < 520 and y > 60): continue
        o.append(f'<circle cx="{x}" cy="{y}" r="{.8+(i*7%5)*.35:.2f}" fill="#fff" opacity="{.35+(i*3%6)*.1:.2f}"/>')
    o.append('<path d="M0 520L90 452L170 500L260 440L380 516L560 520L690 478L800 506L920 446L1010 492L1120 430L1210 480L1280 450V640H0Z" fill="#6b2a2c"/>')
    o.append('<path d="M0 528Q640 494 1280 528V640H0Z" fill="url(#ground)"/>')
    o.append('<g fill="#4a1913"><ellipse cx="700" cy="592" rx="60" ry="9"/><ellipse cx="930" cy="612" rx="38" ry="6"/><ellipse cx="620" cy="556" rx="26" ry="4"/></g>')
    o.append(f'<g transform="translate(44 64)">{emblem()}</g>')
    o.append(f'<g {font} font-weight="700"><text x="580" y="214" font-size="82" fill="#fff" textLength="630" lengthAdjust="spacingAndGlyphs">SURVIVING MARS</text>'
        f'<text x="582" y="284" font-size="50" fill="#7be6ff" textLength="626">RELAUNCHED</text></g>')
    o.append('<rect x="584" y="318" width="622" height="4" rx="2" fill="#ffc46b"/>')
    o.append(f'<text x="582" y="386" {font} font-size="46" font-weight="700" fill="#ffe2a0">Mods by Tntdruid</text>')
    o.append(rover(1060, 488, 1.15))
    return "".join(o)

def write(name, w, h, body):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">{DEFS}{body}</svg>\n'
    (HERE / f"{name}.svg").write_text(svg, encoding="utf-8", newline="\n")
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page = pathlib.Path(tmp) / "page.html"
        page.write_text(f'<meta charset="utf-8"><style>body{{margin:0;overflow:hidden}}svg{{display:block}}</style>{svg}', encoding="utf-8")
        subprocess.run([EDGE, "--headless=new", "--disable-gpu", f"--user-data-dir={tmp}\\edge", f"--window-size={w},{h}",
            "--default-background-color=00000000", f"--screenshot={HERE / (name + '.png')}", page.as_uri()], check=True, capture_output=True)

write("logo", 512, 512, emblem())
write("banner", 1280, 640, banner())
