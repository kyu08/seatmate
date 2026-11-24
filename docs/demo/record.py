#!/usr/bin/env python3
"""Records the README demo: a real seatmate tour of docs/demo/app, rendered to a GIF and a still image.

It starts a private tmux server with a narrow "agent" pane and an nvim pane, drives nvim with seatmate-nv exactly
as the skill does, captures the nvim pane with `tmux capture-pane -e` while it runs, and renders the captured
frames (text + colours) to SVG, then PNG (rsvg-convert) and GIF (ffmpeg).

This is a placeholder for the README until a recording of a real agent session replaces docs/images/demo.gif
(see docs/demo/stage.sh). It shows nvim only.

usage: docs/demo/record.py            # writes docs/images/demo.gif and docs/images/tour.png
requires: tmux, nvim >= 0.10, gopls, rsvg-convert, ffmpeg, and docs/demo/setup.sh run once (clones telescope,
kanagawa, noice and nui into .test-plugins/)
"""

import html
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "docs/demo/app"
OUT = ROOT / "docs/images"
NV = str(ROOT / "bin/seatmate-nv")
SERVER = "seatmate-demo"
COLS, ROWS = 120, 32  # size of the nvim pane
AGENT_COLS = 20

CELL_W, CELL_H, FONT_SIZE = 8.4, 17.0, 14
DEFAULT_FG, DEFAULT_BG = "#dcd7ba", "#1f1f28"  # kanagawa, the colorscheme in docs/demo/init.lua


def tm(*args):
    return subprocess.run(
        ["tmux", "-L", SERVER, "-f", "/dev/null", *args], capture_output=True, text=True
    ).stdout.strip()


# ---------------------------------------------------------------- recording


class Recorder:
    def __init__(self, pane):
        self.pane = pane
        self.frames = []  # (time, ansi text)
        self.running = False

    def capture(self):
        return tm("capture-pane", "-e", "-p", "-t", self.pane)

    def loop(self):
        while self.running:
            text = self.capture()
            if not self.frames or self.frames[-1][1] != text:
                self.frames.append((time.time(), text))
            time.sleep(0.07)

    def start(self):
        self.running = True
        self.thread = threading.Thread(target=self.loop, daemon=True)
        self.thread.start()

    def stop(self):
        self.running = False
        self.thread.join()


def tour(env, rec):
    def nv(*args):
        r = subprocess.run([NV, *args], env=env, capture_output=True, text=True)
        if r.returncode != 0:
            print(f"seatmate-nv {' '.join(args)}: {r.stderr.strip()}")
        return r.stdout

    route = ["handler.go  ServeHTTP", "usecase.go  Signup", "repository.go  Save"]
    still = {}

    nv("wait", "lsp", "20")
    time.sleep(1.0)

    # 1. handler: where the request enters
    nv("map", "Signup flow", "1", *route, "--", "SignupUsecase.Signup")
    nv("jump", r"h\.usecase\.\zsSignup", "Signup")
    nv("annotate", "13-29", "23:hands off to the usecase")
    time.sleep(2.5)

    # 2. usecase: follow the call with gd. gopls answers only after it has loaded the module, so retry
    for _ in range(3):
        if "usecase.go" in nv("go", "gd"):
            break
        nv("reset")
    nv("map", "Signup flow", "2", *route, "--", "UserRepository.FindByEmail", "UserRepository.Save")
    nv("annotate", "16-30", "17:looks up the email first", "26:then saves the user")
    time.sleep(2.0)
    still["tour"] = rec.capture()
    time.sleep(1.0)

    # hover over Save to show it is an interface method
    nv("jump", r"u\.users\.\zsSave", "Save")
    nv("keys", "K")
    time.sleep(2.5)
    nv("reset")

    # 3. repository: open it with the picker, the way the user would
    nv("clear")
    nv("open", "repo", "repository.go", "--key", "<leader>ff")
    nv("wait", "lsp", "20")
    nv("jump", r"func (r \*sqlUserRepository) \zsSave", "Save")
    nv("map", "Signup flow", "3", *route, "--", "db.ExecContext")
    nv("annotate", "35-42", "36:INSERT INTO users")
    time.sleep(3.0)

    nv("clear")
    nv("map", "clear")
    return still


def record():
    tm("kill-server")
    tm("new-session", "-d", "-s", "demo", "-x", str(COLS + AGENT_COLS + 1), "-y", str(ROWS + 1), "sh")
    agent = tm("display-message", "-p", "-t", "demo", "#{pane_id}")
    nvim_cmd = f"nvim -u '{ROOT}/docs/demo/init.lua' handler.go"
    pane = tm("split-window", "-h", "-l", str(COLS), "-P", "-F", "#{pane_id}", "-t", "demo", "-c", str(APP), nvim_cmd)
    tmp = tempfile.mkdtemp()
    env = dict(
        os.environ,
        TMUX=f"{tm('display-message', '-p', '#{socket_path}')},{tm('display-message', '-p', '#{pid}')},0",
        TMUX_PANE=agent,
        NV_KEY_DELAY="0.12",
        NV_TYPE_DELAY="0.12",
        XDG_CACHE_HOME=tmp,
        SEATMATE_CONFIG_DIR=f"{tmp}/config",
    )
    for _ in range(50):
        if subprocess.run([NV, "connect"], env=env, capture_output=True).returncode == 0:
            break
        time.sleep(0.2)

    rec = Recorder(pane)
    rec.start()
    try:
        still = tour(env, rec)
    finally:
        rec.stop()
        tm("kill-server")
        shutil.rmtree(tmp, ignore_errors=True)
    return rec.frames, still


# ---------------------------------------------------------------- rendering

ANSI = re.compile(r"\x1b\[([0-9;:]*)m")
# Other escape sequences tmux can pass through (OSC hyperlinks, cursor/erase CSI) carry no colour; drop them
OTHER_ESCAPES = re.compile(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b\[[0-9;:?]*[A-Za-ln-z]|\x1b[^\[\]]")
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1a\x1c-\x1f\x7f]")
BASE16 = [
    "#000000", "#cd3131", "#0dbc79", "#e5e510", "#2472c8", "#bc3fbc", "#11a8cd", "#e5e5e5",
    "#666666", "#f14c4c", "#23d18b", "#f5f543", "#3b8eea", "#d670d6", "#29b8db", "#ffffff",
]


def xterm256(n):
    if n < 16:
        return BASE16[n]
    if n < 232:
        n -= 16
        steps = [0, 95, 135, 175, 215, 255]
        return "#%02x%02x%02x" % (steps[n // 36], steps[n // 6 % 6], steps[n % 6])
    v = 8 + (n - 232) * 10
    return "#%02x%02x%02x" % (v, v, v)


def parse(text):
    """Turns `capture-pane -e` output into rows of (char, width, fg, bg, bold, italic, underline)."""
    text = CONTROL.sub("", OTHER_ESCAPES.sub("", text))
    rows = []
    st = {"fg": None, "bg": None, "bold": False, "italic": False, "underline": False, "reverse": False}
    for line in text.split("\n")[:ROWS]:
        cells = []
        pos = 0
        for m in list(ANSI.finditer(line)) + [None]:
            chunk = line[pos : m.start() if m else len(line)]
            for ch in chunk:
                w = 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1
                fg, bg = st["fg"] or DEFAULT_FG, st["bg"] or DEFAULT_BG
                if st["reverse"]:
                    fg, bg = bg, fg
                cells.append((ch, w, fg, bg, st["bold"], st["italic"], st["underline"]))
            if not m:
                break
            pos = m.end()
            codes = [int(c) if c else 0 for c in re.split("[;:]", m.group(1) or "0")]
            i = 0
            while i < len(codes):
                c = codes[i]
                if c == 0:
                    st.update(fg=None, bg=None, bold=False, italic=False, underline=False, reverse=False)
                elif c == 1:
                    st["bold"] = True
                elif c == 3:
                    st["italic"] = True
                elif c == 4:
                    st["underline"] = True
                elif c == 7:
                    st["reverse"] = True
                elif c == 22:
                    st["bold"] = False
                elif c == 23:
                    st["italic"] = False
                elif c == 24:
                    st["underline"] = False
                elif c == 27:
                    st["reverse"] = False
                elif 30 <= c <= 37 or 90 <= c <= 97:
                    st["fg"] = BASE16[c - 30 if c < 90 else c - 82]
                elif 40 <= c <= 47 or 100 <= c <= 107:
                    st["bg"] = BASE16[c - 40 if c < 100 else c - 92]
                elif c == 39:
                    st["fg"] = None
                elif c == 49:
                    st["bg"] = None
                elif c in (38, 48) and i + 1 < len(codes):
                    key = "fg" if c == 38 else "bg"
                    if codes[i + 1] == 5 and i + 2 < len(codes):
                        st[key] = xterm256(codes[i + 2])
                        i += 2
                    elif codes[i + 1] == 2 and i + 4 < len(codes):
                        st[key] = "#%02x%02x%02x" % tuple(codes[i + 2 : i + 5])
                        i += 4
                i += 1
        rows.append(cells)
    return rows


def to_svg(text):
    width, height = COLS * CELL_W, ROWS * CELL_H
    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}">',
        f'<rect width="100%" height="100%" fill="{DEFAULT_BG}"/>',
        f'<g font-family="Menlo, DejaVu Sans Mono, monospace" font-size="{FONT_SIZE}">',
    ]
    for r, cells in enumerate(parse(text)):
        y = r * CELL_H
        col = 0
        for ch, w, fg, bg, bold, italic, underline in cells:
            x = col * CELL_W
            if bg != DEFAULT_BG:
                out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{CELL_W * w + 0.6:.1f}" height="{CELL_H + 0.6:.1f}" fill="{bg}"/>')
            if ch != " ":
                attrs = f'x="{x:.1f}" y="{y + CELL_H * 0.78:.1f}" fill="{fg}"'
                if bold:
                    attrs += ' font-weight="bold"'
                if italic:
                    attrs += ' font-style="italic"'
                if underline:
                    attrs += ' text-decoration="underline"'
                out.append(f"<text {attrs}>{html.escape(ch)}</text>")
            col += w
    out.append("</g></svg>")
    return "\n".join(out)


def render_png(text, path, zoom=1):
    svg = Path(path).with_suffix(".svg")
    svg.write_text(to_svg(text))
    subprocess.run(["rsvg-convert", "-z", str(zoom), "-o", str(path), str(svg)], check=True)
    svg.unlink()


def main():
    frames, still = record()
    print(f"captured {len(frames)} frames")
    OUT.mkdir(parents=True, exist_ok=True)
    render_png(still["tour"], OUT / "tour.png", zoom=2)

    work = Path(tempfile.mkdtemp())
    listing = []
    for i, (t, text) in enumerate(frames):
        png = work / f"{i:04d}.png"
        render_png(text, png)
        duration = (frames[i + 1][0] - t) if i + 1 < len(frames) else 2.0
        listing.append(f"file '{png}'\nduration {max(duration, 0.05):.3f}")
    listing.append(f"file '{work / f'{len(frames) - 1:04d}.png'}'")  # the concat demuxer ignores the last duration otherwise
    (work / "list.txt").write_text("\n".join(listing) + "\n")
    subprocess.run(
        [
            "ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", str(work / "list.txt"),
            "-vf", "fps=12,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4",
            "-loop", "0", str(OUT / "demo.gif"),
        ],
        check=True,
    )
    shutil.rmtree(work)
    for f in ("demo.gif", "tour.png"):
        print(f"{OUT / f}: {(OUT / f).stat().st_size // 1024} KiB")


if __name__ == "__main__":
    main()
