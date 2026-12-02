#!/usr/bin/env python3
"""Generate studio PNGs, animated GIFs, and machined SVG assets for Watusi 3 macOS."""

from __future__ import annotations

import base64
import math
import os
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import Callable

from PIL import Image
from playwright.sync_api import Page, sync_playwright

ROOT_DIR = Path(__file__).resolve().parent.parent
ASSETS_DIR = ROOT_DIR / "docs" / "assets"
QA_DIR = Path("/tmp/watusi-gif-qa")
CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
FFMPEG_BIN = shutil.which("ffmpeg") or "/opt/homebrew/bin/ffmpeg"

FONT_SANS = '-apple-system, BlinkMacSystemFont, "SF Pro Display", "Avenir Next", sans-serif'
FONT_MONO = '"SF Mono", ui-monospace, Menlo, monospace'

THEMES = [
    {
        "id": "stock",
        "name": "WhatsApp Stock",
        "subtitle": "Default light & dark appearance",
        "tint": "#00A884",
        "accent": "#00A884",
        "bg": "#0B141A",
        "sidebar": "#111B21",
        "input": "#202C33",
        "in_bubble": "#202C33",
        "out_bubble": "#005C4B",
    },
    {
        "id": "pure_black",
        "name": "Pure Black OLED",
        "subtitle": "True black backgrounds with emerald bubbles",
        "tint": "#10B981",
        "accent": "#10B981",
        "bg": "#000000",
        "sidebar": "#060608",
        "input": "#0E0E10",
        "in_bubble": "#18181C",
        "out_bubble": "#043A2B",
    },
    {
        "id": "synthwave",
        "name": "Synthwave Neon",
        "subtitle": "Hot pink to violet dark palette",
        "tint": "#F43F5E",
        "accent": "#EC4899",
        "bg": "#120B1F",
        "sidebar": "#0D0818",
        "input": "#1D1231",
        "in_bubble": "#2A1844",
        "out_bubble": "#701A4E",
    },
    {
        "id": "aurora",
        "name": "Aurora",
        "subtitle": "Northern teal & midnight slate",
        "tint": "#2DD4BF",
        "accent": "#38BDF8",
        "bg": "#0A141C",
        "sidebar": "#081016",
        "input": "#101E29",
        "in_bubble": "#132938",
        "out_bubble": "#0F4C48",
    },
    {
        "id": "sakura",
        "name": "Sakura",
        "subtitle": "Soft cherry blossom pink",
        "tint": "#DB2777",
        "accent": "#F472B6",
        "bg": "#1C0E17",
        "sidebar": "#160B12",
        "input": "#2A1422",
        "in_bubble": "#36192A",
        "out_bubble": "#761E4C",
    },
    {
        "id": "noir_gold",
        "name": "Noir & Gold",
        "subtitle": "Obsidian dark with warm gold accents",
        "tint": "#EAB308",
        "accent": "#F59E0B",
        "bg": "#0F0E0C",
        "sidebar": "#0A0A09",
        "input": "#1A1814",
        "in_bubble": "#22201C",
        "out_bubble": "#4E380E",
    },
    {
        "id": "matcha",
        "name": "Matcha",
        "subtitle": "Calm botanical sage green",
        "tint": "#65A30D",
        "accent": "#84CC16",
        "bg": "#10160D",
        "sidebar": "#0C110A",
        "input": "#192214",
        "in_bubble": "#202A18",
        "out_bubble": "#364F16",
    },
    {
        "id": "glacier",
        "name": "Glacier",
        "subtitle": "Crisp Arctic ice blue",
        "tint": "#0284C7",
        "accent": "#38BDF8",
        "bg": "#0C131D",
        "sidebar": "#090F18",
        "input": "#131E2E",
        "in_bubble": "#182638",
        "out_bubble": "#0E416A",
    },
]


def icon_data_uri() -> str:
    icon_path = ASSETS_DIR / "app-icon.png"
    raw = icon_path.read_bytes()
    b64 = base64.b64encode(raw).decode("ascii")
    return f"data:image/png;base64,{b64}"


def shared_css() -> str:
    return f"""
    * {{ box-sizing: border-box; margin: 0; padding: 0; }}
    html, body {{
      width: 100%; height: 100%; overflow: hidden;
      background: #070A0C;
      color: #F2F6F8;
      font-family: {FONT_SANS};
      -webkit-font-smoothing: antialiased;
    }}
    .stage {{
      position: relative;
      width: 100%; height: 100%;
      background:
        radial-gradient(60% 55% at 18% 12%, rgba(16, 185, 129, 0.14), transparent 70%),
        radial-gradient(50% 50% at 86% 24%, rgba(13, 148, 136, 0.11), transparent 70%),
        radial-gradient(65% 55% at 50% 98%, rgba(16, 185, 129, 0.08), transparent 70%),
        #070A0C;
      overflow: hidden;
    }}
    .grain {{
      position: absolute; inset: 0; pointer-events: none; opacity: 0.025;
      background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='180' height='180'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='3' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)'/%3E%3C/svg%3E");
    }}
    .double-bezel {{
      background: rgba(17, 24, 28, 0.90);
      border: 1px solid rgba(255, 255, 255, 0.09);
      border-radius: 26px;
      padding: 8px;
      box-shadow: 0 32px 90px rgba(0, 0, 0, 0.65), 0 0 0 1px rgba(16, 185, 129, 0.05);
    }}
    .bezel-core {{
      background: #161E24;
      border-radius: 18px;
      border: 1px solid rgba(255, 255, 255, 0.06);
      box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.12);
      overflow: hidden;
    }}
    .traffic-lights {{
      display: flex; align-items: center; gap: 7px;
    }}
    .tl {{ width: 11px; height: 11px; border-radius: 50%; display: inline-block; }}
    .tl-r {{ background: #FF5F57; box-shadow: inset 0 0 0 0.5px rgba(0,0,0,0.3); }}
    .tl-y {{ background: #FEBC2E; box-shadow: inset 0 0 0 0.5px rgba(0,0,0,0.3); }}
    .tl-g {{ background: #28C840; box-shadow: inset 0 0 0 0.5px rgba(0,0,0,0.3); }}
    .mono {{ font-family: {FONT_MONO}; }}
    .switch {{
      width: 34px; height: 20px; border-radius: 999px; position: relative;
      background: rgba(255,255,255,0.14); flex-shrink: 0;
    }}
    .switch.on {{
      background: #10B981;
      box-shadow: 0 0 14px rgba(16, 185, 129, 0.45);
    }}
    .switch-knob {{
      width: 16px; height: 16px; border-radius: 50%; background: #FFFFFF;
      position: absolute; top: 2px; left: 2px;
      box-shadow: 0 2px 4px rgba(0,0,0,0.35);
    }}
    .switch.on .switch-knob {{ left: 16px; }}
    """


def html_shell(body: str, extra_css: str = "", script: str = "") -> str:
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<style>
{shared_css()}
{extra_css}
</style>
</head>
<body>
<div class="stage">
  <div class="grain"></div>
  {body}
</div>
<script>
function cubicBezier(t, p1x, p1y, p2x, p2y) {{
  t = Math.max(0, Math.min(1, t));
  function sampleX(u) {{
    return ((1 - 3 * p2x + 3 * p1x) * u * u * u) + ((3 * p2x - 6 * p1x) * u * u) + (3 * p1x * u);
  }}
  function sampleY(u) {{
    return ((1 - 3 * p2y + 3 * p1y) * u * u * u) + ((3 * p2y - 6 * p1y) * u * u) + (3 * p1y * u);
  }}
  function sampleDX(u) {{
    return 3 * (1 - 3 * p2x + 3 * p1x) * u * u + 2 * (3 * p2x - 6 * p1x) * u + 3 * p1x;
  }}
  let u = t;
  for (let i = 0; i < 8; i++) {{
    const x = sampleX(u) - t;
    const dx = sampleDX(u);
    if (Math.abs(x) < 1e-5 || Math.abs(dx) < 1e-6) break;
    u -= x / dx;
  }}
  return sampleY(Math.max(0, Math.min(1, u)));
}}
function easeSpring(t) {{
  return cubicBezier(t, 0.32, 0.72, 0, 1);
}}
function seg(t, t0, t1) {{
  if (t <= t0) return 0;
  if (t >= t1) return 1;
  return easeSpring((t - t0) / (t1 - t0));
}}
{script}
</script>
</body>
</html>"""


def write_svgs() -> None:
    """Write the 3 machined vector SVG CTA buttons."""
    # 1. Primary Download CTA (380x68)
    download_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="380" height="68" viewBox="0 0 380 68" fill="none">
  <defs>
    <linearGradient id="dlBg" x1="0" y1="0" x2="380" y2="68" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#111C19"/>
      <stop offset="55%" stop-color="#0E1715"/>
      <stop offset="100%" stop-color="#09110F"/>
    </linearGradient>
    <linearGradient id="dlBorder" x1="0" y1="0" x2="380" y2="68" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#34D399" stop-opacity="0.72"/>
      <stop offset="50%" stop-color="#10B981" stop-opacity="0.35"/>
      <stop offset="100%" stop-color="#34D399" stop-opacity="0.55"/>
    </linearGradient>
    <linearGradient id="dlOrb" x1="0" y1="0" x2="44" y2="44" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#34D399"/>
      <stop offset="100%" stop-color="#059669"/>
    </linearGradient>
  </defs>
  <rect x="1" y="1" width="378" height="66" rx="33" fill="url(#dlBg)" stroke="url(#dlBorder)" stroke-width="1.5"/>
  <rect x="4" y="4" width="372" height="60" rx="30" fill="#0B1311" stroke="rgba(255,255,255,0.08)" stroke-width="1"/>
  <line x1="46" y1="4.5" x2="334" y2="4.5" stroke="rgba(255,255,255,0.22)" stroke-width="1" stroke-linecap="round"/>

  <!-- Apple Icon -->
  <g transform="translate(26, 20)" fill="#F2F6F8">
    <path d="M16.6 13.7c0-2.8 2.3-4.2 2.4-4.3-1.3-1.9-3.4-2.2-4.1-2.2-1.7-.2-3.4 1-4.3 1-.9 0-2.3-1-3.7-1-1.9 0-3.7 1.1-4.7 2.8-2 3.5-.5 8.7 1.4 11.5 1 1.4 2.1 2.9 3.6 2.9 1.4-.1 2-.9 3.7-.9 1.7 0 2.2.9 3.7.9 1.6 0 2.5-1.4 3.5-2.8 1.1-1.6 1.5-3.2 1.6-3.3-.1-.1-3.1-1.2-3.1-4.6zM13.8 5.4c.8-1 1.3-2.3 1.2-3.6-1.2.1-2.6.8-3.4 1.7-.7.8-1.4 2.2-1.2 3.5 1.3.1 2.6-.6 3.4-1.6z"/>
  </g>

  <text x="64" y="31" fill="#F2F6F8" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="16" font-weight="650" letter-spacing="-0.25">Download Watusi 3 for macOS</text>
  <text x="64" y="49" fill="#8FA3AE" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="11.5" font-weight="500">Apple Silicon · .dmg (WhatsApp 26.46.74)</text>

  <!-- Button-in-Button Trailing Emerald Orb -->
  <g transform="translate(324, 12)">
    <circle cx="22" cy="22" r="22" fill="url(#dlOrb)"/>
    <circle cx="22" cy="22" r="21.25" stroke="rgba(255,255,255,0.28)" stroke-width="1"/>
    <path d="M22 14.5v12.5m0 0l-4.5-4.5m4.5 4.5l4.5-4.5M16 29.5h12" stroke="#06281E" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</svg>
"""

    # 2. Secondary Release Notes CTA (230x68)
    release_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="230" height="68" viewBox="0 0 230 68" fill="none">
  <defs>
    <linearGradient id="relBg" x1="0" y1="0" x2="230" y2="68" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#171E24"/>
      <stop offset="100%" stop-color="#0E1317"/>
    </linearGradient>
  </defs>
  <rect x="1" y="1" width="228" height="66" rx="33" fill="url(#relBg)" stroke="rgba(255,255,255,0.14)" stroke-width="1.2"/>
  <rect x="4" y="4" width="222" height="60" rx="30" fill="#12181D" stroke="rgba(255,255,255,0.06)" stroke-width="1"/>
  <line x1="42" y1="4.5" x2="188" y2="4.5" stroke="rgba(255,255,255,0.16)" stroke-width="1" stroke-linecap="round"/>

  <text x="26" y="31" fill="#F2F6F8" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="15" font-weight="600" letter-spacing="-0.2">Release v1.0.0</text>
  <text x="26" y="49" fill="#8FA3AE" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="11.5" font-weight="500">Notes &amp; SHA-256</text>

  <g transform="translate(174, 12)">
    <circle cx="22" cy="22" r="22" fill="rgba(255,255,255,0.08)" stroke="rgba(255,255,255,0.12)" stroke-width="1"/>
    <path d="M17.5 26.5l9-9m0 0h-6.5m6.5 0v6.5" stroke="#F2F6F8" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</svg>
"""

    # 3. Buy Me a Coffee CTA (260x54)
    coffee_svg = """<svg xmlns="http://www.w3.org/2000/svg" width="260" height="54" viewBox="0 0 260 54" fill="none">
  <defs>
    <linearGradient id="cofBg" x1="0" y1="0" x2="260" y2="54" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#1E1710"/>
      <stop offset="100%" stop-color="#120E0A"/>
    </linearGradient>
    <linearGradient id="cofStroke" x1="0" y1="0" x2="260" y2="54" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#F59E0B" stop-opacity="0.65"/>
      <stop offset="100%" stop-color="#D97706" stop-opacity="0.35"/>
    </linearGradient>
  </defs>
  <rect x="1" y="1" width="258" height="52" rx="26" fill="url(#cofBg)" stroke="url(#cofStroke)" stroke-width="1.3"/>
  <rect x="3.5" y="3.5" width="253" height="47" rx="23.5" fill="#16110C" stroke="rgba(255,255,255,0.06)" stroke-width="1"/>
  <line x1="36" y1="4" x2="224" y2="4" stroke="rgba(253,230,138,0.20)" stroke-width="1" stroke-linecap="round"/>

  <!-- Coffee Cup Vector -->
  <g transform="translate(20, 16)" stroke="#FBBF24" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
    <path d="M4 9h11v6.5a4.5 4.5 0 0 1-4.5 4.5h-2A4.5 4.5 0 0 1 4 15.5V9z" fill="rgba(245,158,11,0.16)"/>
    <path d="M15 10.5h2a2.5 2.5 0 0 1 0 5h-2"/>
    <path d="M7.5 3.5c0 1.4 1.4 1.8 1.4 3.2M11.5 3.5c0 1.4 1.4 1.8 1.4 3.2"/>
  </g>

  <text x="52" y="25" fill="#FEF3C7" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="14" font-weight="650" letter-spacing="-0.15">Buy Me a Coffee</text>
  <text x="52" y="40" fill="#D6B484" font-family="-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Avenir Next', sans-serif" font-size="10.5" font-weight="500">Support via Stripe Checkout</text>

  <g transform="translate(216, 9)">
    <circle cx="18" cy="18" r="18" fill="rgba(245,158,11,0.18)" stroke="rgba(251,191,36,0.35)" stroke-width="1"/>
    <path d="M14.5 21.5l7-7m0 0H16m5.5 0V20" stroke="#FCD34D" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</svg>
"""

    (ASSETS_DIR / "download-cta.svg").write_text(download_svg, encoding="utf-8")
    (ASSETS_DIR / "release-cta.svg").write_text(release_svg, encoding="utf-8")
    (ASSETS_DIR / "coffee-cta.svg").write_text(coffee_svg, encoding="utf-8")


def save_resized_png(src_png: Path, dst_png: Path, target_size: tuple[int, int], dpi: int = 72) -> None:
    with Image.open(src_png) as im:
        resized = im.resize(target_size, Image.Resampling.LANCZOS)
        resized.save(dst_png, format="PNG", optimize=True, dpi=(dpi, dpi))


def render_hero_png(page: Page, icon_uri: str, tmp_dir: Path) -> None:
    css = """
    .hero-wrap {
      padding: 28px 36px 24px;
      display: flex; flex-direction: column; gap: 20px; height: 100%;
    }
    .header-lockup {
      display: flex; align-items: center; justify-content: space-between; gap: 24px;
    }
    .brand-left { display: flex; align-items: center; gap: 18px; }
    .icon-bezel {
      width: 68px; height: 68px; border-radius: 18px; padding: 4px;
      background: rgba(255,255,255,0.06);
      border: 1px solid rgba(255,255,255,0.12);
      box-shadow: 0 12px 32px rgba(16,185,129,0.22);
      flex-shrink: 0;
    }
    .icon-bezel img { width: 100%; height: 100%; border-radius: 14px; display: block; }
    .title-block h1 {
      font-size: 34px; font-weight: 750; letter-spacing: -0.035em; line-height: 1.08;
      color: #F2F6F8;
    }
    .title-block p {
      margin-top: 6px; font-size: 13.5px; color: #9CB0BC; max-width: 690px; line-height: 1.4;
    }
    .spec-pills {
      display: flex; align-items: center; gap: 8px; flex-shrink: 0;
    }
    .pill {
      padding: 6px 12px; border-radius: 999px; font-size: 11px; font-weight: 600;
      background: rgba(255,255,255,0.05); border: 1px solid rgba(255,255,255,0.10);
      color: #C7D4DC; letter-spacing: 0.01em;
    }
    .pill.emerald {
      background: rgba(16,185,129,0.12); border-color: rgba(16,185,129,0.34); color: #6EE7B7;
    }
    .window-stage {
      position: relative; flex: 1; min-height: 0;
    }
    .wa-bezel {
      width: 100%; height: 100%;
    }
    .wa-core {
      width: 100%; height: 100%; display: flex; flex-direction: column;
      background: #000000;
    }
    .wa-titlebar {
      height: 36px; padding: 0 14px; display: flex; align-items: center; justify-content: space-between;
      background: #0A0D10; border-bottom: 1px solid rgba(255,255,255,0.07);
    }
    .wa-title-mid {
      font-size: 12px; font-weight: 600; color: #9AAAB4; display: flex; align-items: center; gap: 8px;
    }
    .wa-tag {
      font-size: 10px; font-weight: 650; padding: 2px 7px; border-radius: 999px;
      background: rgba(16,185,129,0.16); color: #34D399; border: 1px solid rgba(16,185,129,0.28);
    }
    .wa-body {
      flex: 1; min-height: 0; display: grid; grid-template-columns: 185px 255px 1fr;
    }
    .nav-rail {
      background: #06080A; border-right: 1px solid rgba(255,255,255,0.06);
      padding: 14px 10px; display: flex; flex-direction: column; justify-content: space-between;
    }
    .rail-group { display: flex; flex-direction: column; gap: 4px; }
    .rail-item {
      display: flex; align-items: center; gap: 10px; padding: 8px 10px; border-radius: 10px;
      font-size: 12.5px; color: #8FA3AE; font-weight: 500;
    }
    .rail-item.active { background: rgba(255,255,255,0.07); color: #F2F6F8; }
    .rail-item.watusi {
      background: rgba(16,185,129,0.14);
      border: 1px solid rgba(16,185,129,0.34);
      color: #6EE7B7; font-weight: 600;
      box-shadow: 0 4px 18px rgba(16,185,129,0.18);
    }
    .rail-section {
      font-size: 10px; color: #566873; font-weight: 650; padding: 8px 10px 4px; letter-spacing: 0.04em;
    }
    .chat-list {
      background: #050608; border-right: 1px solid rgba(255,255,255,0.06);
      padding: 12px 10px; display: flex; flex-direction: column; gap: 6px;
    }
    .search-bar {
      background: #121519; border: 1px solid rgba(255,255,255,0.06); border-radius: 10px;
      padding: 7px 10px; font-size: 11.5px; color: #6B7C87; margin-bottom: 4px;
    }
    .chat-row {
      display: flex; align-items: center; gap: 10px; padding: 9px 10px; border-radius: 12px;
    }
    .chat-row.selected { background: rgba(16, 185, 129, 0.11); border: 1px solid rgba(16, 185, 129, 0.22); }
    .avatar-wrap { position: relative; width: 36px; height: 36px; flex-shrink: 0; }
    .avatar {
      width: 36px; height: 36px; border-radius: 50%; display: flex; align-items: center; justify-content: center;
      font-size: 13px; font-weight: 700; color: #FFFFFF;
    }
    .online-dot {
      width: 10px; height: 10px; border-radius: 50%; background: #10B981;
      border: 2px solid #050608; position: absolute; right: -1px; bottom: -1px;
      box-shadow: 0 0 8px rgba(16,185,129,0.8);
    }
    .chat-meta { flex: 1; min-width: 0; }
    .chat-top { display: flex; justify-content: space-between; font-size: 12.5px; font-weight: 600; color: #F2F6F8; }
    .chat-time { font-size: 10.5px; color: #6E808C; font-weight: 500; }
    .chat-prev { font-size: 11px; color: #8496A1; margin-top: 2px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
    .chat-pane {
      background: radial-gradient(circle at 30% 20%, rgba(16,185,129,0.04), transparent 55%), #000000;
      display: flex; flex-direction: column; position: relative;
    }
    .chat-header {
      height: 50px; padding: 0 18px; display: flex; align-items: center; justify-content: space-between;
      border-bottom: 1px solid rgba(255,255,255,0.06); background: rgba(10, 12, 15, 0.85);
    }
    .chat-title { font-size: 13.5px; font-weight: 650; }
    .chat-sub { font-size: 11px; color: #34D399; }
    .stealth-chip {
      font-size: 10.5px; padding: 4px 10px; border-radius: 999px;
      background: rgba(16,185,129,0.12); border: 1px solid rgba(16,185,129,0.28); color: #6EE7B7;
    }
    .msgs {
      flex: 1; padding: 18px 20px; display: flex; flex-direction: column; gap: 14px;
      padding-right: 300px;
    }
    .msg-row { display: flex; align-items: flex-end; gap: 8px; }
    .msg-row.out { justify-content: flex-end; }
    .bubble {
      max-width: 340px; padding: 10px 13px; border-radius: 16px; font-size: 12.5px; line-height: 1.42;
      position: relative;
    }
    .bubble.in { background: #18181C; border: 1px solid rgba(255,255,255,0.07); color: #EEF2F6; border-bottom-left-radius: 6px; }
    .bubble.out { background: #043A2B; border: 1px solid rgba(16,185,129,0.25); color: #E9FFF7; border-bottom-right-radius: 6px; }
    .bubble-foot {
      display: flex; align-items: center; justify-content: flex-end; gap: 6px; margin-top: 5px;
      font-size: 10px; color: rgba(255,255,255,0.52);
    }
    .badge-revoked {
      width: 28px; height: 28px; border-radius: 50%; flex-shrink: 0;
      background: rgba(110, 118, 129, 0.88);
      border: 1px solid rgba(255,255,255,0.22);
      display: flex; align-items: center; justify-content: center;
      color: #FFFFFF; font-size: 14px; font-weight: 700;
      box-shadow: 0 4px 12px rgba(0,0,0,0.45);
    }
    .revoked-popover {
      display: inline-flex; align-items: center; gap: 6px;
      padding: 4px 10px; border-radius: 999px; font-size: 10.5px; font-weight: 600;
      background: rgba(255, 77, 94, 0.14); border: 1px solid rgba(255, 77, 94, 0.35);
      color: #FDA4AF; margin-top: 6px;
    }
    .badge-edit {
      display: inline-flex; align-items: center; gap: 5px;
      padding: 2px 8px; border-radius: 999px; font-size: 10px; font-weight: 600;
      background: rgba(56, 189, 248, 0.15); border: 1px solid rgba(56, 189, 248, 0.35); color: #7DD3FC;
    }
    .badge-eph {
      display: inline-flex; align-items: center; gap: 5px;
      padding: 2px 8px; border-radius: 999px; font-size: 10px; font-weight: 600;
      background: rgba(168, 85, 247, 0.16); border: 1px solid rgba(168, 85, 247, 0.36); color: #D8B4FE;
    }
    .composer {
      margin: 0 18px 14px; padding: 9px 14px; border-radius: 14px;
      background: #0E0E10; border: 1px solid rgba(255,255,255,0.08);
      font-size: 12px; color: #738490; display: flex; justify-content: space-between;
      margin-right: 300px;
    }
    .settings-overlay {
      position: absolute; top: 58px; right: 16px; width: 274px;
      background: rgba(15, 21, 26, 0.94);
      border: 1px solid rgba(255,255,255,0.12);
      border-radius: 20px; padding: 12px;
      box-shadow: 0 24px 60px rgba(0,0,0,0.75), inset 0 1px 0 rgba(255,255,255,0.14);
    }
    .ov-head {
      display: flex; align-items: center; justify-content: space-between;
      padding-bottom: 10px; border-bottom: 1px solid rgba(255,255,255,0.08); margin-bottom: 8px;
    }
    .ov-title { font-size: 13px; font-weight: 700; }
    .ov-kbd {
      font-size: 10px; padding: 2px 7px; border-radius: 6px;
      background: rgba(255,255,255,0.08); color: #B8C7D0;
    }
    .ov-row {
      display: flex; align-items: center; justify-content: space-between; gap: 10px;
      padding: 8px 6px; border-bottom: 1px solid rgba(255,255,255,0.05);
    }
    .ov-row:last-child { border-bottom: none; }
    .ov-name { font-size: 11.5px; font-weight: 600; color: #EAF0F4; }
    .ov-sub { font-size: 10px; color: #7C909C; margin-top: 1px; }
    """

    body = f"""
    <div class="hero-wrap">
      <div class="header-lockup">
        <div class="brand-left">
          <div class="icon-bezel"><img src="{icon_uri}" alt="Watusi 3 Icon"/></div>
          <div class="title-block">
            <h1>Watusi 3 for macOS</h1>
            <p>Native Mac Catalyst tweak delivering full privacy, anti-revoke history, unlimited View Once vault, live themes &amp; 10 desktop power tools — isolated from stock WhatsApp.</p>
          </div>
        </div>
        <div class="spec-pills">
          <span class="pill emerald">Apple Silicon arm64</span>
          <span class="pill">WhatsApp 26.46.74</span>
          <span class="pill">Isolated Bundle</span>
        </div>
      </div>

      <div class="window-stage">
        <div class="double-bezel wa-bezel">
          <div class="bezel-core wa-core">
            <div class="wa-titlebar">
              <div class="traffic-lights"><span class="tl tl-r"></span><span class="tl tl-y"></span><span class="tl tl-g"></span></div>
              <div class="wa-title-mid">WhatsApp Watusi <span class="wa-tag">Pure Black OLED · ⌥⌘,</span></div>
              <div class="mono" style="font-size:10.5px; color:#6D808C;">60+ Native Hooks Active</div>
            </div>
            <div class="wa-body">
              <div class="nav-rail">
                <div class="rail-group">
                  <div class="rail-item active">● Chats <span style="margin-left:auto; font-size:10px; color:#34D399;">12</span></div>
                  <div class="rail-item">◎ Updates <span style="margin-left:auto; font-size:10px; color:#6E808C;">Anon</span></div>
                  <div class="rail-item">✆ Calls</div>
                  <div class="rail-item">★ Starred</div>
                  <div class="rail-section">MORE</div>
                  <div class="rail-item watusi">⚡ Watusi 3 Settings</div>
                </div>
                <div class="rail-group">
                  <div class="rail-item" style="font-size:11px; color:#6E808C;">🔒 Vault · 14 items</div>
                  <div class="rail-item" style="font-size:11px; color:#6E808C;">⚙ Settings</div>
                </div>
              </div>

              <div class="chat-list">
                <div class="search-bar">Search or start new chat</div>
                <div class="chat-row selected">
                  <div class="avatar-wrap">
                    <div class="avatar" style="background:linear-gradient(135deg,#059669,#0D9488);">EV</div>
                    <span class="online-dot"></span>
                  </div>
                  <div class="chat-meta">
                    <div class="chat-top"><span>Elena Vance</span><span class="chat-time">14:22</span></div>
                    <div class="chat-prev">Preserved 1 deleted message</div>
                  </div>
                </div>
                <div class="chat-row">
                  <div class="avatar-wrap">
                    <div class="avatar" style="background:linear-gradient(135deg,#2563EB,#38BDF8);">LC</div>
                    <span class="online-dot"></span>
                  </div>
                  <div class="chat-meta">
                    <div class="chat-top"><span>Liam Chen</span><span class="chat-time">13:48</span></div>
                    <div class="chat-prev">View Once saved to Vault</div>
                  </div>
                </div>
                <div class="chat-row">
                  <div class="avatar-wrap">
                    <div class="avatar" style="background:linear-gradient(135deg,#7C3AED,#EC4899);">DS</div>
                  </div>
                  <div class="chat-meta">
                    <div class="chat-top"><span>Design Studio</span><span class="chat-time">11:15</span></div>
                    <div class="chat-prev">🔒 Message preview hidden</div>
                  </div>
                </div>
                <div class="chat-row">
                  <div class="avatar-wrap">
                    <div class="avatar" style="background:linear-gradient(135deg,#D97706,#F59E0B);">MW</div>
                  </div>
                  <div class="chat-meta">
                    <div class="chat-top"><span>Marcus Weber</span><span class="chat-time">Yesterday</span></div>
                    <div class="chat-prev">Auto-reply sent (12m ago)</div>
                  </div>
                </div>
                <div class="chat-row">
                  <div class="avatar-wrap">
                    <div class="avatar" style="background:linear-gradient(135deg,#DB2777,#F472B6);">SP</div>
                    <span class="online-dot"></span>
                  </div>
                  <div class="chat-meta">
                    <div class="chat-top"><span>Sofia Patel</span><span class="chat-time">Yesterday</span></div>
                    <div class="chat-prev">Voice note · 1.5x ready</div>
                  </div>
                </div>
              </div>

              <div class="chat-pane">
                <div class="chat-header">
                  <div>
                    <div class="chat-title">Elena Vance</div>
                    <div class="chat-sub">Online · Receipts Hidden</div>
                  </div>
                  <div class="stealth-chip">Ghost Mode Active</div>
                </div>

                <div class="msgs">
                  <div class="msg-row">
                    <div class="bubble in">
                      <div>Wait, ignore what I just sent — deleting it now!</div>
                      <div class="revoked-popover">✕ Deleted 14:22:09 · Preserved</div>
                      <div class="bubble-foot"><span>14:21:54</span></div>
                    </div>
                    <div class="badge-revoked">×</div>
                  </div>

                  <div class="msg-row">
                    <div class="bubble in">
                      <div>Let’s ship the final Mac build tonight at 20:00.</div>
                      <div class="bubble-foot" style="justify-content:space-between; margin-top:7px;">
                        <span class="badge-edit">✎ 1 edit saved</span>
                        <span>14:23:12</span>
                      </div>
                    </div>
                  </div>

                  <div class="msg-row out">
                    <div class="bubble out">
                      <div>Looks crisp. Keeping disappearing notes archived locally too.</div>
                      <div class="bubble-foot" style="justify-content:space-between; margin-top:7px;">
                        <span class="badge-eph">◷ Kept · Ephemeral</span>
                        <span>14:24:05 ✓✓</span>
                      </div>
                    </div>
                  </div>
                </div>

                <div class="composer">
                  <span>Write a message… (Typing hidden)</span>
                  <span class="mono" style="color:#34D399;">Full-Res HD</span>
                </div>

                <div class="settings-overlay">
                  <div class="ov-head">
                    <div class="ov-title">⚡ Watusi 3 Settings</div>
                    <div class="ov-kbd mono">⌥⌘,</div>
                  </div>
                  <div class="ov-row">
                    <div><div class="ov-name">Freeze Last Seen</div><div class="ov-sub">Suppress online presence</div></div>
                    <div class="switch on"><div class="switch-knob"></div></div>
                  </div>
                  <div class="ov-row">
                    <div><div class="ov-name">Hide Blue Ticks</div><div class="ov-sub">Send on Reply / Manual</div></div>
                    <div class="switch on"><div class="switch-knob"></div></div>
                  </div>
                  <div class="ov-row">
                    <div><div class="ov-name">Keep Deleted Messages</div><div class="ov-sub">[×] badge &amp; history</div></div>
                    <div class="switch on"><div class="switch-knob"></div></div>
                  </div>
                  <div class="ov-row">
                    <div><div class="ov-name">Unlimited View Once</div><div class="ov-sub">Auto-save to Media Vault</div></div>
                    <div class="switch on"><div class="switch-knob"></div></div>
                  </div>
                  <div class="ov-row">
                    <div><div class="ov-name">Touch ID App Lock</div><div class="ov-sub">Privacy blur on switch</div></div>
                    <div class="switch on"><div class="switch-knob"></div></div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
    page.set_viewport_size({"width": 1280, "height": 740})
    page.set_content(html_shell(body, css))
    raw = tmp_dir / "hero_raw.png"
    page.screenshot(path=str(raw), type="png")
    save_resized_png(raw, ASSETS_DIR / "hero-showcase.png", (1600, 925))


def render_bento_png(page: Page, tmp_dir: Path) -> None:
    css = """
    .wrap { padding: 26px 32px; display: flex; flex-direction: column; gap: 18px; height: 100%; }
    .head { display: flex; justify-content: space-between; align-items: flex-end; }
    .head h2 { font-size: 28px; font-weight: 750; letter-spacing: -0.03em; }
    .head p { font-size: 13px; color: #8FA3AE; margin-top: 4px; }
    .badge {
      padding: 6px 12px; border-radius: 999px; font-size: 11px; font-weight: 600;
      background: rgba(16,185,129,0.12); border: 1px solid rgba(16,185,129,0.3); color: #6EE7B7;
    }
    .bento {
      flex: 1; display: grid; grid-template-columns: repeat(12, 1fr);
      grid-template-rows: repeat(6, 1fr); gap: 11px;
    }
    .card {
      background: rgba(17, 24, 28, 0.88);
      border: 1px solid rgba(255,255,255,0.08);
      border-radius: 18px; padding: 5px;
    }
    .core {
      width: 100%; height: 100%; background: #141B20; border-radius: 13px;
      border: 1px solid rgba(255,255,255,0.06);
      box-shadow: inset 0 1px 0 rgba(255,255,255,0.10);
      padding: 12px 14px; display: flex; flex-direction: column; justify-content: space-between;
    }
    .ctitle { font-size: 13px; font-weight: 700; color: #F2F6F8; display: flex; align-items: center; justify-content: space-between; gap: 8px; }
    .csub { font-size: 10.5px; color: #8496A1; margin-top: 3px; line-height: 1.35; }
    .tag {
      font-size: 9.5px; padding: 2px 7px; border-radius: 999px; font-weight: 650;
      background: rgba(255,255,255,0.07); color: #C5D2DA; flex-shrink: 0;
    }
    .tag.em { background: rgba(16,185,129,0.15); color: #6EE7B7; }
    .tag.red { background: rgba(255,77,94,0.16); color: #FDA4AF; }
    .tag.sky { background: rgba(56,189,248,0.15); color: #7DD3FC; }
    .mini-list { display: flex; flex-direction: column; gap: 7px; margin-top: 10px; }
    .mini-row {
      background: rgba(0,0,0,0.32); border: 1px solid rgba(255,255,255,0.05);
      border-radius: 9px; padding: 7px 10px; font-size: 10px;
      display: flex; justify-content: space-between; align-items: center; gap: 6px;
      white-space: nowrap;
    }
    .vault-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 7px; margin-top: 10px; }
    .vtile {
      height: 76px; border-radius: 10px; display: flex; flex-direction: column; justify-content: space-between; padding: 7px 8px;
      font-size: 9.5px; font-weight: 650; color: #FFFFFF;
      border: 1px solid rgba(255,255,255,0.12);
    }
    .vsub { font-size: 8.5px; font-weight: 500; color: rgba(255,255,255,0.72); }
    .bars { display: flex; align-items: flex-end; gap: 6px; height: 42px; margin-top: 6px; }
    .bar { flex: 1; border-radius: 4px 4px 2px 2px; background: linear-gradient(180deg,#34D399,#059669); opacity: 0.85; }
    .tracks { display: flex; gap: 5px; margin-top: 6px; }
    .trk {
      flex: 1; padding: 5px 6px; border-radius: 7px; font-size: 9.5px; text-align: center;
      background: rgba(16,185,129,0.13); border: 1px solid rgba(16,185,129,0.28); color: #A7F3D0;
    }
    /* Asymmetric layout spans */
    .c1 { grid-column: 1 / 6; grid-row: 1 / 4; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 6 / 9; grid-row: 3 / 5; }
    .c5 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c6 { grid-column: 1 / 4; grid-row: 4 / 7; }
    .c7 { grid-column: 4 / 7; grid-row: 4 / 7; }
    .c8 { grid-column: 7 / 10; grid-row: 5 / 7; }
    .c9 { grid-column: 10 / 13; grid-row: 5 / 7; }
    """
    #Wait: there are 10 controllers! Let's ensure all 10 cards fit asymmetrically cleanly!
    css = css.replace(
        ".c6 { grid-column: 1 / 4; grid-row: 4 / 7; }\n    .c7 { grid-column: 4 / 7; grid-row: 4 / 7; }\n    .c8 { grid-column: 7 / 10; grid-row: 5 / 7; }\n    .c9 { grid-column: 10 / 13; grid-row: 5 / 7; }",
        """
    .c1 { grid-column: 1 / 6; grid-row: 1 / 3; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 1 / 5; grid-row: 3 / 5; }
    .c5 { grid-column: 5 / 9; grid-row: 3 / 5; }
    .c6 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c7 { grid-column: 1 / 4; grid-row: 5 / 7; }
    .c8 { grid-column: 4 / 7; grid-row: 5 / 7; }
    .c9 { grid-column: 7 / 10; grid-row: 5 / 7; }
    .c10 { grid-column: 10 / 13; grid-row: 5 / 7; }
        """,
    )
    # Better yet: make row spans genuinely asymmetric (5 cols + 4 + 3 top, 3 + 5 + 4 middle, 3+3+3+3 or 4+3+5 bottom)
    css = css.replace(
        """    .c1 { grid-column: 1 / 6; grid-row: 1 / 3; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 1 / 5; grid-row: 3 / 5; }
    .c5 { grid-column: 5 / 9; grid-row: 3 / 5; }
    .c6 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c7 { grid-column: 1 / 4; grid-row: 5 / 7; }
    .c8 { grid-column: 4 / 7; grid-row: 5 / 7; }
    .c9 { grid-column: 7 / 10; grid-row: 5 / 7; }
    .c10 { grid-column: 10 / 13; grid-row: 5 / 7; }""",
        """    .c1 { grid-column: 1 / 6; grid-row: 1 / 4; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 6 / 9; grid-row: 3 / 5; }
    .c5 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c6 { grid-column: 1 / 4; grid-row: 4 / 7; }
    .c7 { grid-column: 4 / 6; grid-row: 4 / 7; }
    .c8 { grid-column: 6 / 9; grid-row: 5 / 7; }
    .c9 { grid-column: 9 / 11; grid-row: 5 / 7; }
    .c10 { grid-column: 11 / 13; grid-row: 5 / 7; }""",
    )
    # Wait: make sure columns 7, 8, 9, 10 have enough horizontal room for crisp text!
    # 1200px width -> 2 cols = ~185px, 3 cols = ~285px, 5 cols = ~475px. Let's inspect carefully!
    css = css.replace(
        """    .c1 { grid-column: 1 / 6; grid-row: 1 / 4; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 6 / 9; grid-row: 3 / 5; }
    .c5 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c6 { grid-column: 1 / 4; grid-row: 4 / 7; }
    .c7 { grid-column: 4 / 6; grid-row: 4 / 7; }
    .c8 { grid-column: 6 / 9; grid-row: 5 / 7; }
    .c9 { grid-column: 9 / 11; grid-row: 5 / 7; }
    .c10 { grid-column: 11 / 13; grid-row: 5 / 7; }""",
        """    .c1 { grid-column: 1 / 6; grid-row: 1 / 4; }
    .c2 { grid-column: 6 / 10; grid-row: 1 / 3; }
    .c3 { grid-column: 10 / 13; grid-row: 1 / 3; }
    .c4 { grid-column: 6 / 9; grid-row: 3 / 5; }
    .c5 { grid-column: 9 / 13; grid-row: 3 / 5; }
    .c6 { grid-column: 1 / 4; grid-row: 4 / 7; }
    .c7 { grid-column: 4 / 6; grid-row: 4 / 7; }
    .c8 { grid-column: 6 / 9; grid-row: 5 / 7; }
    .c9 { grid-column: 9 / 11; grid-row: 5 / 7; }
    .c10 { grid-column: 11 / 13; grid-row: 5 / 7; }""",
    )
    body = """
    <div class="wrap">
      <div class="head">
        <div>
          <h2>10 Native Desktop Power Tools</h2>
          <p>Built into Watusi 3 Settings with search, JSON/CSV exports, local vault storage &amp; Finder reveal.</p>
        </div>
        <div class="badge">WTFeatureViewControllers</div>
      </div>

      <div class="bento">
        <div class="card c1"><div class="core">
          <div>
            <div class="ctitle">1. Message History Archive <span class="tag red">Deleted &amp; Edited</span></div>
            <div class="csub">Browse preserved revoked messages and full edit revision timelines with JSON export.</div>
          </div>
          <div class="mini-list">
            <div class="mini-row"><span><strong style="color:#FDA4AF;">[Deleted]</strong> Elena Vance · 14:22</span><span class="mono" style="color:#7D909C;">Preserved</span></div>
            <div class="mini-row"><span><strong style="color:#7DD3FC;">[Edited]</strong> Liam Chen · v1 → v2</span><span class="mono" style="color:#7D909C;">13:45</span></div>
            <div class="mini-row"><span><strong style="color:#D8B4FE;">[Ephemeral]</strong> Design Studio · Kept</span><span class="mono" style="color:#7D909C;">11:10</span></div>
            <div class="mini-row"><span><strong style="color:#FDA4AF;">[Deleted]</strong> Marcus Weber · 09:38</span><span class="mono" style="color:#7D909C;">Exported</span></div>
          </div>
        </div></div>

        <div class="card c2"><div class="core">
          <div>
            <div class="ctitle">2. Media Vault <span class="tag em">Auto-Save</span></div>
            <div class="csub">Saved View Once, Status &amp; Profile Photos organized locally.</div>
          </div>
          <div class="vault-grid">
            <div class="vtile" style="background:linear-gradient(135deg,#065F46,#0F766E);"><span class="vsub">6 items</span><span>ViewOnce</span></div>
            <div class="vtile" style="background:linear-gradient(135deg,#1E3A8A,#0284C7);"><span class="vsub">5 items</span><span>Status</span></div>
            <div class="vtile" style="background:linear-gradient(135deg,#701A75,#DB2777);"><span class="vsub">3 items</span><span>Profile</span></div>
          </div>
        </div></div>

        <div class="card c3"><div class="core">
          <div>
            <div class="ctitle">3. Online Activity <span class="tag sky">CSV / JSON</span></div>
            <div class="csub">Live presence &amp; typing timeline.</div>
          </div>
          <div class="bars">
            <div class="bar" style="height:40%"></div><div class="bar" style="height:75%"></div>
            <div class="bar" style="height:55%"></div><div class="bar" style="height:95%"></div>
            <div class="bar" style="height:65%"></div><div class="bar" style="height:45%"></div>
          </div>
        </div></div>

        <div class="card c4"><div class="core">
          <div>
            <div class="ctitle">4. Auto Reply <span class="tag em">Bot</span></div>
            <div class="csub">Template <span class="mono">{name} {time}</span> + cooldown &amp; keyword rules.</div>
          </div>
          <div class="mini-row"><span>Status: Active · 30/hr cap</span><span class="tag em">ON</span></div>
        </div></div>

        <div class="card c5"><div class="core">
          <div>
            <div class="ctitle">5. Scheduled Messages <span class="tag">5s Dispatcher</span></div>
            <div class="csub">Queue one-time, daily, or weekly WhatsApp dispatches cleanly.</div>
          </div>
          <div class="mini-row"><span>[Pending] Daily Standup · 09:00</span><span class="tag sky">Daily</span></div>
        </div></div>

        <div class="card c6"><div class="core">
          <div>
            <div class="ctitle">6. Notification History <span class="tag">Local Archive</span></div>
            <div class="csub">Capture incoming notification sender &amp; preview text locally even when redacted in macOS banners.</div>
          </div>
          <div class="mini-list">
            <div class="mini-row"><span>Sofia Patel — Voice Note (0:42)</span><span style="color:#6E808C;">14:18</span></div>
            <div class="mini-row"><span>Marcus Weber — Files ready</span><span style="color:#6E808C;">12:04</span></div>
          </div>
        </div></div>

        <div class="card c7"><div class="core">
          <div>
            <div class="ctitle">7. Hidden &amp; Spoof <span class="tag">CoreData</span></div>
            <div class="csub">Hide chats, lock via Touch ID, block calls &amp; spoof names.</div>
          </div>
          <div class="mini-row"><span>Hidden Chats</span><span class="tag em">Safe</span></div>
        </div></div>

        <div class="card c8"><div class="core">
          <div>
            <div class="ctitle">8. Quick Controls <span class="tag em">Per-JID</span></div>
            <div class="csub">Per-chat read receipts, status seen, lock, hide &amp; call rules.</div>
          </div>
          <div class="mini-row"><span>Receipts: Never Send</span><span class="tag">Custom</span></div>
        </div></div>

        <div class="card c9"><div class="core">
          <div>
            <div class="ctitle">9. Storage Manager</div>
            <div class="csub">Vault disk size, JSON backup &amp; cache cleanup.</div>
          </div>
          <div class="mini-row"><span>42.8 MB</span><span class="tag em">Export</span></div>
        </div></div>

        <div class="card c10"><div class="core">
          <div>
            <div class="ctitle">10. Video Splitter</div>
            <div class="csub">H.264/AAC status cuts.</div>
          </div>
          <div class="tracks"><div class="trk">30s</div><div class="trk">60s</div><div class="trk">90s</div></div>
        </div></div>
      </div>
    </div>
    """
    page.set_viewport_size({"width": 1200, "height": 760})
    page.set_content(html_shell(body, css))
    raw = tmp_dir / "bento_raw.png"
    page.screenshot(path=str(raw), type="png")
    save_resized_png(raw, ASSETS_DIR / "bento-power-tools.png", (1500, 950))


def render_architecture_png(page: Page, icon_uri: str, tmp_dir: Path) -> None:
    css = """
    .wrap { padding: 28px 34px; display: flex; flex-direction: column; gap: 22px; height: 100%; }
    .head { display: flex; justify-content: space-between; align-items: flex-end; }
    .head h2 { font-size: 26px; font-weight: 750; letter-spacing: -0.03em; }
    .head p { font-size: 13px; color: #8FA3AE; margin-top: 4px; }
    .cols { flex: 1; display: grid; grid-template-columns: 1fr 72px 1.25fr; align-items: stretch; gap: 8px; }
    .col-card { border-radius: 22px; padding: 7px; background: rgba(17,24,28,0.88); border: 1px solid rgba(255,255,255,0.08); }
    .col-card.highlight { border-color: rgba(16,185,129,0.34); box-shadow: 0 24px 70px rgba(16,185,129,0.12); }
    .col-core {
      height: 100%; background: #141B20; border-radius: 15px; padding: 20px;
      border: 1px solid rgba(255,255,255,0.06); box-shadow: inset 0 1px 0 rgba(255,255,255,0.10);
      display: flex; flex-direction: column; justify-content: space-between;
    }
    .col-top { display: flex; align-items: center; gap: 14px; }
    .app-sm { width: 46px; height: 46px; border-radius: 12px; }
    .muted-icon { filter: saturate(0.25) opacity(0.65); }
    .ctitle { font-size: 16px; font-weight: 700; }
    .cpath { font-size: 11px; color: #8FA3AE; margin-top: 3px; }
    .status-pill {
      display: inline-block; padding: 3px 9px; border-radius: 999px; font-size: 10.5px; font-weight: 650;
      margin-top: 8px;
    }
    .pill-muted { background: rgba(255,255,255,0.07); color: #B4C2CA; }
    .pill-em { background: rgba(16,185,129,0.15); border: 1px solid rgba(16,185,129,0.32); color: #6EE7B7; }
    .box-stack { display: flex; flex-direction: column; gap: 9px; margin-top: 14px; }
    .layer {
      background: rgba(0,0,0,0.35); border: 1px solid rgba(255,255,255,0.07);
      border-radius: 11px; padding: 10px 12px;
    }
    .layer.em { border-color: rgba(16,185,129,0.28); background: rgba(16,185,129,0.06); }
    .lt { font-size: 12px; font-weight: 650; color: #F2F6F8; }
    .ls { font-size: 10.5px; color: #879AA5; margin-top: 3px; }
    .bridge {
      display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px;
    }
    .arrow-badge {
      width: 44px; height: 44px; border-radius: 50%;
      background: rgba(16,185,129,0.14); border: 1px solid rgba(16,185,129,0.35);
      display: flex; align-items: center; justify-content: center; color: #34D399; font-size: 18px; font-weight: 700;
    }
    .bridge-lbl { font-size: 10px; color: #7C909C; text-align: center; line-height: 1.3; }
    """
    body = f"""
    <div class="wrap">
      <div class="head">
        <div>
          <h2>Zero-Touch Isolation Architecture</h2>
          <p>Runs cleanly alongside stock Mac App Store WhatsApp with separate bundle ID, Keychain store &amp; container.</p>
        </div>
        <div class="status-pill pill-em">SharedModules LC_LOAD_DYLIB</div>
      </div>

      <div class="cols">
        <div class="col-card"><div class="col-core">
          <div>
            <div class="col-top">
              <img class="app-sm muted-icon" src="{icon_uri}" alt="Stock WhatsApp"/>
              <div>
                <div class="ctitle">Stock WhatsApp.app</div>
                <div class="cpath mono">/Applications/WhatsApp.app</div>
                <span class="status-pill pill-muted">Completely Untouched</span>
              </div>
            </div>
            <div class="box-stack">
              <div class="layer"><div class="lt">Mac App Store Signature</div><div class="ls">_MASReceipt &amp; net.whatsapp.WhatsApp intact</div></div>
              <div class="layer"><div class="lt">Apple Sandboxed Keychain</div><div class="ls">System keychain access group preserved</div></div>
              <div class="layer"><div class="lt">Stock Container Storage</div><div class="ls">Group containers remain isolated</div></div>
            </div>
          </div>
        </div></div>

        <div class="bridge">
          <div class="arrow-badge">⇄</div>
          <div class="bridge-lbl">Clone &amp;<br/>Isolate</div>
        </div>

        <div class="col-card highlight"><div class="col-core">
          <div>
            <div class="col-top">
              <img class="app-sm" src="{icon_uri}" alt="WhatsApp Watusi"/>
              <div>
                <div class="ctitle">WhatsApp Watusi.app</div>
                <div class="cpath mono">~/Applications/WhatsApp Watusi.app</div>
                <span class="status-pill pill-em">com.watusi.WhatsAppMac · arm64</span>
              </div>
            </div>
            <div class="box-stack">
              <div class="layer em"><div class="lt">SharedModules.framework Injection</div><div class="ls">LC_LOAD_DYLIB → @executable_path/../Frameworks/libwatusimac.dylib</div></div>
              <div class="layer em"><div class="lt">DYLD_INTERPOSE Keychain &amp; Container Isolation</div><div class="ls">SecItem* fallback (0600 plist on -34018) + NSDocumentDirectory redirect</div></div>
              <div class="layer em"><div class="lt">Isolated Watusi Data Root</div><div class="ls mono">~/Library/Application Support/WhatsAppWatusi/</div></div>
            </div>
          </div>
        </div></div>
      </div>
    </div>
    """
    page.set_viewport_size({"width": 1200, "height": 560})
    page.set_content(html_shell(body, css))
    raw = tmp_dir / "arch_raw.png"
    page.screenshot(path=str(raw), type="png")
    save_resized_png(raw, ASSETS_DIR / "architecture-isolation.png", (1500, 700))


def render_dmg_assets(page: Page, icon_uri: str, tmp_dir: Path) -> None:
    """Render both dmg-background.png (1320x840 @144dpi) and install-dmg.png (1440x880)."""
    bg_css = """
    .dmg-canvas {
      width: 660px; height: 420px; position: relative;
      display: flex; flex-direction: column; align-items: center;
      padding: 28px 36px 24px;
    }
    .dmg-head { text-align: center; }
    .dmg-head h1 { font-size: 22px; font-weight: 750; letter-spacing: -0.025em; color: #F2F6F8; }
    .dmg-head p { font-size: 11.5px; color: #8FA3AE; margin-top: 5px; }
    .drop-ring {
      position: absolute; top: 148px; width: 124px; height: 124px; border-radius: 30px;
      border: 1.5px dashed rgba(52, 211, 153, 0.34);
      background: radial-gradient(circle, rgba(16,185,129,0.08), transparent 72%);
      box-shadow: inset 0 1px 0 rgba(255,255,255,0.08);
    }
    .ring-left { left: 113px; }
    .ring-right { left: 423px; border-color: rgba(56, 189, 248, 0.34); background: radial-gradient(circle, rgba(56,189,248,0.07), transparent 72%); }
    .arrow-wrap {
      position: absolute; left: 266px; top: 190px; width: 128px; height: 40px;
      display: flex; align-items: center; justify-content: center;
    }
    .dmg-foot {
      position: absolute; bottom: 18px; font-size: 10.5px; color: #6E828E;
      padding: 4px 12px; border-radius: 999px;
      background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.07);
    }
    """
    bg_body = """
    <div class="dmg-canvas">
      <div class="dmg-head">
        <h1>WhatsApp Watusi 3</h1>
        <p>Drag to Applications to install · Stock WhatsApp stays untouched</p>
      </div>
      <div class="drop-ring ring-left"></div>
      <div class="arrow-wrap">
        <svg width="116" height="32" viewBox="0 0 116 32" fill="none">
          <defs>
            <linearGradient id="arrG" x1="0" y1="16" x2="112" y2="16" gradientUnits="userSpaceOnUse">
              <stop offset="0%" stop-color="#10B981" stop-opacity="0.25"/>
              <stop offset="65%" stop-color="#34D399" stop-opacity="0.9"/>
              <stop offset="100%" stop-color="#38BDF8" stop-opacity="0.95"/>
            </linearGradient>
          </defs>
          <path d="M8 16h94m0 0l-9-9m9 9l-9 9" stroke="url(#arrG)" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>
        </svg>
      </div>
      <div class="drop-ring ring-right"></div>
      <div class="dmg-foot">Apple Silicon (arm64) · WhatsApp 26.46.74</div>
    </div>
    """
    page.set_viewport_size({"width": 660, "height": 420})
    page.set_content(html_shell(bg_body, bg_css))
    bg_raw = tmp_dir / "dmg_bg_raw.png"
    page.screenshot(path=str(bg_raw), type="png")
    save_resized_png(bg_raw, ASSETS_DIR / "dmg-background.png", (1320, 840), dpi=144)

    # Now render install-dmg.png (macOS Finder window showcasing the mounted DMG!)
    inst_css = """
    .inst-stage {
      width: 100%; height: 100%; display: flex; align-items: center; justify-content: center;
      padding: 34px;
    }
    .finder-bezel { width: 740px; }
    .finder-core { background: #0A0E12; }
    .finder-bar {
      height: 40px; padding: 0 16px; display: flex; align-items: center; justify-content: space-between;
      background: #13191F; border-bottom: 1px solid rgba(255,255,255,0.08);
    }
    .finder-title { font-size: 13px; font-weight: 650; color: #E2E9EE; }
    .finder-body {
      position: relative; width: 100%; height: 432px;
      background:
        radial-gradient(50% 60% at 24% 55%, rgba(16,185,129,0.12), transparent 70%),
        radial-gradient(50% 60% at 76% 55%, rgba(56,189,248,0.10), transparent 70%),
        #070A0C;
      display: flex; flex-direction: column; align-items: center;
      padding-top: 34px;
    }
    .f-head { text-align: center; }
    .f-head h2 { font-size: 24px; font-weight: 750; letter-spacing: -0.03em; }
    .f-head p { font-size: 12px; color: #8FA3AE; margin-top: 5px; }
    .drag-row {
      margin-top: 42px; display: flex; align-items: center; gap: 46px;
    }
    .drop-item {
      width: 150px; display: flex; flex-direction: column; align-items: center; gap: 12px;
    }
    .icon-slot {
      width: 128px; height: 128px; border-radius: 30px; display: flex; align-items: center; justify-content: center;
      border: 1.5px dashed rgba(52,211,153,0.35);
      background: radial-gradient(circle, rgba(16,185,129,0.09), transparent 72%);
    }
    .icon-slot.blue {
      border-color: rgba(56,189,248,0.35);
      background: radial-gradient(circle, rgba(56,189,248,0.09), transparent 72%);
    }
    .icon-slot img { width: 92px; height: 92px; border-radius: 20px; filter: drop-shadow(0 12px 24px rgba(0,0,0,0.6)); }
    .slot-lbl { font-size: 12.5px; font-weight: 600; color: #EEF4F7; }
    .f-foot {
      margin-top: 36px; font-size: 11px; color: #7C909C;
      padding: 5px 14px; border-radius: 999px;
      background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.08);
    }
    """
    inst_body = f"""
    <div class="inst-stage">
      <div class="double-bezel finder-bezel">
        <div class="bezel-core finder-core">
          <div class="finder-bar">
            <div class="traffic-lights"><span class="tl tl-r"></span><span class="tl tl-y"></span><span class="tl tl-g"></span></div>
            <div class="finder-title">WhatsApp Watusi 3</div>
            <div class="mono" style="font-size:10.5px; color:#6E828E;">arm64 .dmg</div>
          </div>
          <div class="finder-body">
            <div class="f-head">
              <h2>WhatsApp Watusi 3</h2>
              <p>Drag to Applications to install · Stock WhatsApp stays untouched</p>
            </div>
            <div class="drag-row">
              <div class="drop-item">
                <div class="icon-slot"><img src="{icon_uri}" alt="WhatsApp Watusi.app"/></div>
                <div class="slot-lbl">WhatsApp Watusi.app</div>
              </div>
              <svg width="106" height="32" viewBox="0 0 106 32" fill="none">
                <defs>
                  <linearGradient id="arr2" x1="0" y1="16" x2="100" y2="16" gradientUnits="userSpaceOnUse">
                    <stop offset="0%" stop-color="#10B981" stop-opacity="0.3"/>
                    <stop offset="65%" stop-color="#34D399"/>
                    <stop offset="100%" stop-color="#38BDF8"/>
                  </linearGradient>
                </defs>
                <path d="M6 16h86m0 0l-9-9m9 9l-9 9" stroke="url(#arr2)" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/>
              </svg>
              <div class="drop-item">
                <div class="icon-slot blue">
                  <svg width="92" height="92" viewBox="0 0 92 92" fill="none">
                    <defs>
                      <linearGradient id="fldTop" x1="10" y1="18" x2="82" y2="74" gradientUnits="userSpaceOnUse">
                        <stop offset="0%" stop-color="#60C5FF"/>
                        <stop offset="100%" stop-color="#1E88E5"/>
                      </linearGradient>
                      <linearGradient id="fldBack" x1="10" y1="16" x2="50" y2="38" gradientUnits="userSpaceOnUse">
                        <stop offset="0%" stop-color="#3BA6EE"/>
                        <stop offset="100%" stop-color="#1976D2"/>
                      </linearGradient>
                    </defs>
                    <path d="M10 24c0-4.4 3.6-8 8-8h18c2.4 0 4.6 1.1 6 3l3.2 4.2c1.1 1.4 2.8 2.3 4.6 2.3H74c4.4 0 8 3.6 8 8v38c0 4.4-3.6 8-8 8H18c-4.4 0-8-3.6-8-8V24z" fill="url(#fldBack)"/>
                    <rect x="10" y="29" width="72" height="47" rx="8" fill="url(#fldTop)"/>
                    <rect x="10" y="29" width="72" height="2" rx="1" fill="rgba(255,255,255,0.35)"/>
                    <path d="M46 41L36 63M46 41l10 22M39 56h14" stroke="rgba(12, 54, 98, 0.42)" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>
                  </svg>
                </div>
                <div class="slot-lbl">Applications</div>
              </div>
            </div>
            <div class="f-foot">Ad-hoc signed · First open: Control-Click → Open (or xattr -cr)</div>
          </div>
        </div>
      </div>
    </div>
    """
    page.set_viewport_size({"width": 960, "height": 586})
    page.set_content(html_shell(inst_body, inst_css))
    inst_raw = tmp_dir / "install_raw.png"
    page.screenshot(path=str(inst_raw), type="png")
    save_resized_png(inst_raw, ASSETS_DIR / "install-dmg.png", (1440, 880))


def encode_gif(frames_dir: Path, out_gif: Path, fps: int, max_bytes: int = 3_950_000) -> None:
    palette = frames_dir / "palette.png"
    for colors in (192, 144, 112):
        subprocess.run(
            [
                FFMPEG_BIN, "-y", "-framerate", str(fps),
                "-i", str(frames_dir / "frame_%04d.png"),
                "-vf", f"palettegen=max_colors={colors}:stats_mode=diff",
                str(palette),
            ],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        subprocess.run(
            [
                FFMPEG_BIN, "-y", "-framerate", str(fps),
                "-i", str(frames_dir / "frame_%04d.png"),
                "-i", str(palette),
                "-lavfi", "paletteuse=dither=sierra2_4a:diff_mode=rectangle",
                "-loop", "0",
                str(out_gif),
            ],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        if out_gif.stat().st_size <= max_bytes:
            break


def render_gif(
    page: Page,
    html: str,
    out_gif: Path,
    duration_sec: float,
    fps: int,
    tmp_dir: Path,
    qa_prefix: str,
) -> None:
    frames_dir = tmp_dir / f"frames_{qa_prefix}"
    frames_dir.mkdir(parents=True, exist_ok=True)
    page.set_viewport_size({"width": 960, "height": 560})
    page.set_content(html)

    total_frames = int(round(duration_sec * fps))
    for i in range(total_frames):
        t = (i / max(1, total_frames - 1)) * duration_sec
        page.evaluate(f"window.renderFrame({t:.4f})")
        page.screenshot(path=str(frames_dir / f"frame_{i:04d}.png"), type="png")

    # Save 3 keyframes for Visual QA Gate #1
    QA_DIR.mkdir(parents=True, exist_ok=True)
    for label, idx in [("start", 0), ("mid", total_frames // 2), ("end", max(0, total_frames - 1))]:
        shutil.copyfile(frames_dir / f"frame_{idx:04d}.png", QA_DIR / f"{qa_prefix}_{label}.png")

    encode_gif(frames_dir, out_gif, fps=fps)


def gif_antirevoke_privacy_html() -> str:
    css = """
    .wrap { padding: 20px 26px; height: 100%; display: flex; flex-direction: column; gap: 14px; }
    .win { flex: 1; display: flex; flex-direction: column; }
    .core { flex: 1; display: flex; flex-direction: column; background: #06090C; }
    .bar {
      height: 38px; padding: 0 14px; display: flex; align-items: center; justify-content: space-between;
      background: #0D1318; border-bottom: 1px solid rgba(255,255,255,0.07);
    }
    .bar-title { font-size: 12.5px; font-weight: 650; }
    .stealth-pill {
      font-size: 10.5px; padding: 3px 10px; border-radius: 999px;
      background: rgba(16,185,129,0.14); border: 1px solid rgba(16,185,129,0.34); color: #6EE7B7;
    }
    .body {
      flex: 1; padding: 20px 26px; display: flex; flex-direction: column; justify-content: space-between;
      background: radial-gradient(circle at 20% 20%, rgba(16,185,129,0.05), transparent 60%), #05080B;
    }
    .chat-col { display: flex; flex-direction: column; gap: 15px; }
    .msg-line { display: flex; align-items: flex-end; gap: 10px; }
    .msg-line.out { justify-content: flex-end; }
    .bbl {
      max-width: 540px; padding: 11px 15px; border-radius: 16px; font-size: 13px; line-height: 1.45;
      background: #171D23; border: 1px solid rgba(255,255,255,0.08); color: #F2F6F8;
      border-bottom-left-radius: 6px;
    }
    .bbl.out { background: #043A2B; border-color: rgba(16,185,129,0.28); border-bottom-left-radius: 16px; border-bottom-right-radius: 6px; }
    .x-badge {
      width: 28px; height: 28px; border-radius: 50%; flex-shrink: 0;
      background: rgba(110, 118, 129, 0.90); border: 1px solid rgba(255,255,255,0.25);
      display: flex; align-items: center; justify-content: center; font-weight: 700; font-size: 14px; color: #FFF;
      box-shadow: 0 4px 12px rgba(0,0,0,0.4);
    }
    .pop {
      margin-top: 7px; display: inline-flex; align-items: center; gap: 6px;
      padding: 4px 10px; border-radius: 999px; font-size: 11px; font-weight: 600;
      background: rgba(255,77,94,0.14); border: 1px solid rgba(255,77,94,0.38); color: #FDA4AF;
    }
    .edit-pop {
      margin-top: 7px; display: inline-flex; align-items: center; gap: 6px;
      padding: 4px 10px; border-radius: 999px; font-size: 11px; font-weight: 600;
      background: rgba(56,189,248,0.14); border: 1px solid rgba(56,189,248,0.38); color: #7DD3FC;
    }
    .old-txt { font-size: 11.5px; color: #94A8B4; margin-top: 5px; padding-top: 5px; border-top: 1px dashed rgba(255,255,255,0.12); }
    .stealth-dock {
      display: flex; align-items: center; justify-content: space-between; gap: 10px;
      padding: 10px 14px; border-radius: 14px;
      background: rgba(16, 22, 27, 0.92); border: 1px solid rgba(255,255,255,0.08);
    }
    .dock-chip {
      display: flex; align-items: center; gap: 7px; font-size: 11.5px; font-weight: 600; color: #C2D0D8;
      padding: 5px 10px; border-radius: 999px; background: rgba(255,255,255,0.04); border: 1px solid rgba(255,255,255,0.06);
    }
    .dock-chip.active {
      background: rgba(16,185,129,0.15); border-color: rgba(16,185,129,0.35); color: #6EE7B7;
    }
    """
    body = """
    <div class="wrap">
      <div class="double-bezel win">
        <div class="bezel-core core">
          <div class="bar">
            <div class="traffic-lights"><span class="tl tl-r"></span><span class="tl tl-y"></span><span class="tl tl-g"></span></div>
            <div class="bar-title">Elena Vance · Anti-Revoke &amp; Edit History</div>
            <div class="stealth-pill" id="topStatus">Preserving Incoming Stream</div>
          </div>
          <div class="body">
            <div class="chat-col">
              <div class="msg-line" id="msg1">
                <div class="bbl">
                  <div>Here is the private door code for tonight: 4928#</div>
                  <div class="pop" id="revPop" style="opacity:0; transform:translateY(6px);">✕ Deleted at 14:22:09 · Preserved by Watusi</div>
                </div>
                <div class="x-badge" id="xBadge" style="opacity:0; transform:scale(0.4);">×</div>
              </div>

              <div class="msg-line" id="msg2" style="opacity:0; transform:translateY(14px);">
                <div class="bbl">
                  <div id="m2Text">Meeting moved to 19:00 at Studio North</div>
                  <div class="old-txt" id="m2Diff" style="opacity:0;">Previous edit: “Meeting moved to 18:30 at Café Central”</div>
                  <div class="edit-pop" id="editPop" style="opacity:0;">✎ 1 edit saved · Tap for revision timeline</div>
                </div>
              </div>

              <div class="msg-line out" id="msg3" style="opacity:0; transform:translateY(14px);">
                <div class="bbl out">
                  <div>Got both — thanks!</div>
                  <div class="mono" style="font-size:10px; color:#6EE7B7; margin-top:4px;">Blue Ticks Held · Typing Hidden</div>
                </div>
              </div>
            </div>

            <div class="stealth-dock">
              <div class="dock-chip" id="cFreeze">● Freeze Last Seen</div>
              <div class="dock-chip" id="cTicks">✓✓ Hide Blue Ticks</div>
              <div class="dock-chip" id="cType">✎ Hide Typing</div>
              <div class="dock-chip" id="cAnti">✕ Anti-Revoke Active</div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
    script = """
    window.renderFrame = function(t) {
      const m1 = document.getElementById('msg1');
      m1.style.opacity = 1;
      m1.style.transform = 'translateY(0px)';

      // Revoke happens at t=0.6 -> 1.25
      const prev = seg(t, 0.6, 1.25);
      document.getElementById('xBadge').style.opacity = prev;
      document.getElementById('xBadge').style.transform = `scale(${0.4 + 0.6 * prev})`;
      document.getElementById('revPop').style.opacity = prev;
      document.getElementById('revPop').style.transform = `translateY(${(1 - prev) * 6}px)`;

      // Second message appears at t=1.8
      const p2 = seg(t, 1.8, 2.35);
      const m2 = document.getElementById('msg2');
      m2.style.opacity = p2;
      m2.style.transform = `translateY(${(1 - p2) * 14}px)`;

      // Sender edits at t=3.0
      const ped = seg(t, 3.0, 3.6);
      document.getElementById('m2Text').textContent = t >= 3.0
        ? 'Meeting moved to 19:00 at Studio North'
        : 'Meeting moved to 18:30 at Café Central';
      document.getElementById('m2Diff').style.opacity = ped;
      document.getElementById('editPop').style.opacity = ped;

      // Reply + stealth chips
      const p3 = seg(t, 4.3, 4.9);
      const m3 = document.getElementById('msg3');
      m3.style.opacity = p3;
      m3.style.transform = `translateY(${(1 - p3) * 14}px)`;

      document.getElementById('cAnti').className = 'dock-chip' + (t >= 0.8 ? ' active' : '');
      document.getElementById('cFreeze').className = 'dock-chip' + (t >= 1.8 ? ' active' : '');
      document.getElementById('cTicks').className = 'dock-chip' + (t >= 3.0 ? ' active' : '');
      document.getElementById('cType').className = 'dock-chip' + (t >= 4.2 ? ' active' : '');

      const top = document.getElementById('topStatus');
      top.textContent = t < 0.7 ? 'Incoming Message' : (t < 3.0 ? 'Revoke Intercepted · [×]' : 'Edit Saved · Stealth Active');
    };
    """
    return html_shell(body, css, script)


def gif_themes_live_html() -> str:
    import json
    themes_js = json.dumps(THEMES)
    css = """
    .wrap { padding: 20px 26px; height: 100%; display: flex; flex-direction: column; }
    .win { flex: 1; display: flex; flex-direction: column; }
    .core { flex: 1; display: grid; grid-template-columns: 270px 1fr; }
    .picker {
      background: #0B1014; border-right: 1px solid rgba(255,255,255,0.08);
      padding: 14px; display: flex; flex-direction: column; justify-content: space-between;
    }
    .p-head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 10px; }
    .p-title { font-size: 13px; font-weight: 700; }
    .t-list { display: flex; flex-direction: column; gap: 5px; }
    .t-item {
      display: flex; align-items: center; gap: 9px; padding: 7px 10px; border-radius: 10px;
      font-size: 11.5px; color: #9DB0BC; border: 1px solid transparent;
    }
    .t-item.active {
      background: rgba(255,255,255,0.08); border-color: rgba(255,255,255,0.16); color: #FFFFFF; font-weight: 650;
    }
    .swatch { width: 14px; height: 14px; border-radius: 50%; flex-shrink: 0; border: 1px solid rgba(255,255,255,0.28); }
    .rad-box {
      padding: 9px 11px; border-radius: 12px; background: rgba(255,255,255,0.04);
      border: 1px solid rgba(255,255,255,0.07);
    }
    .rad-lbl { font-size: 10.5px; color: #8FA3AE; display: flex; justify-content: space-between; }
    .rad-pills { display: flex; gap: 5px; margin-top: 7px; }
    .rpill {
      flex: 1; text-align: center; padding: 4px 0; border-radius: 7px; font-size: 10px; font-weight: 650;
      background: rgba(255,255,255,0.06); color: #8FA3AE;
    }
    .rpill.active { background: #10B981; color: #042118; }
    .preview {
      display: flex; flex-direction: column; transition: background-color 0.25s;
    }
    .pv-top {
      height: 52px; padding: 0 18px; display: flex; align-items: center; justify-content: space-between;
      border-bottom: 1px solid rgba(255,255,255,0.08);
    }
    .pv-name { font-size: 14px; font-weight: 700; }
    .pv-sub { font-size: 11px; margin-top: 2px; }
    .pv-badge { font-size: 10.5px; font-weight: 650; padding: 4px 10px; border-radius: 999px; }
    .pv-msgs { flex: 1; padding: 22px 24px; display: flex; flex-direction: column; gap: 14px; justify-content: center; }
    .pb {
      max-width: 390px; padding: 11px 15px; font-size: 13px; line-height: 1.45;
      border: 1px solid rgba(255,255,255,0.08);
    }
    .pb.out { align-self: flex-end; }
    .pv-input {
      margin: 0 18px 16px; padding: 10px 14px; border-radius: 14px;
      border: 1px solid rgba(255,255,255,0.08); font-size: 12px; color: rgba(255,255,255,0.55);
      display: flex; justify-content: space-between; align-items: center;
    }
    .send-btn { width: 26px; height: 26px; border-radius: 50%; display: flex; align-items: center; justify-content: center; font-size: 12px; font-weight: 700; color: #051310; }
    """
    body = """
    <div class="wrap">
      <div class="double-bezel win">
        <div class="bezel-core core">
          <div class="picker">
            <div>
              <div class="p-head">
                <div class="traffic-lights"><span class="tl tl-r"></span><span class="tl tl-y"></span><span class="tl tl-g"></span></div>
                <div class="p-title">Live Themes (8)</div>
              </div>
              <div class="t-list" id="tList"></div>
            </div>
            <div class="rad-box">
              <div class="rad-lbl"><span>Bubble Radius</span><span class="mono" id="radVal">14 pt</span></div>
              <div class="rad-pills">
                <div class="rpill" id="r4">4pt</div>
                <div class="rpill active" id="r14">14pt</div>
                <div class="rpill" id="r22">22pt</div>
              </div>
            </div>
          </div>
          <div class="preview" id="pv">
            <div class="pv-top" id="pvTop">
              <div>
                <div class="pv-name">Design Studio</div>
                <div class="pv-sub" id="pvSub">Live WAColor Palette</div>
              </div>
              <div class="pv-badge" id="pvBadge">WhatsApp Stock</div>
            </div>
            <div class="pv-msgs">
              <div class="pb" id="bIn1">Switching themes updates every chat bubble, tint, and composer bar live without restarting WhatsApp.</div>
              <div class="pb out" id="bOut1">Even custom corner radii (4 pt sharp to 22 pt pill) apply immediately.</div>
              <div class="pb" id="bIn2">Zero flicker across all 8 palettes.</div>
            </div>
            <div class="pv-input" id="pvInput">
              <span>Message Design Studio…</span>
              <div class="send-btn" id="sendBtn">↑</div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
    script = f"""
    const THEMES = {themes_js};
    const tList = document.getElementById('tList');
    THEMES.forEach((th, i) => {{
      const el = document.createElement('div');
      el.className = 't-item';
      el.id = 'ti_' + i;
      el.innerHTML = `<span class="swatch" style="background:${{th.tint}};"></span><span>${{th.name}}</span>`;
      tList.appendChild(el);
    }});

    window.renderFrame = function(t) {{
      // 9.6s total -> 1.2s per theme across all 8 themes!
      const idx = Math.min(7, Math.floor(t / 1.2));
      const th = THEMES[idx];
      THEMES.forEach((_, i) => {{
        document.getElementById('ti_' + i).className = 't-item' + (i === idx ? ' active' : '');
      }});

      const rad = idx < 2 ? 4 : (idx < 5 ? 14 : 22);
      document.getElementById('radVal').textContent = rad + ' pt';
      ['4', '14', '22'].forEach(r => {{
        const pill = document.getElementById('r' + r);
        pill.className = 'rpill' + (Number(r) === rad ? ' active' : '');
        if (Number(r) === rad) {{
          pill.style.background = th.tint;
        }} else {{
          pill.style.background = 'rgba(255,255,255,0.06)';
        }}
      }});

      document.getElementById('pv').style.background = th.bg;
      document.getElementById('pvTop').style.background = th.sidebar;
      document.getElementById('pvSub').style.color = th.accent;
      const badge = document.getElementById('pvBadge');
      badge.textContent = th.name;
      badge.style.background = th.out_bubble;
      badge.style.color = '#FFFFFF';
      badge.style.border = `1px solid ${{th.tint}}66`;

      ['bIn1', 'bIn2'].forEach(id => {{
        const b = document.getElementById(id);
        b.style.background = th.in_bubble;
        b.style.borderRadius = rad + 'px';
      }});
      const bo = document.getElementById('bOut1');
      bo.style.background = th.out_bubble;
      bo.style.borderColor = th.tint + '55';
      bo.style.borderRadius = rad + 'px';

      document.getElementById('pvInput').style.background = th.input;
      document.getElementById('sendBtn').style.background = th.tint;
    }};
    """
    return html_shell(body, css, script)


def gif_settings_search_html() -> str:
    css = """
    .wrap { padding: 20px 26px; height: 100%; display: flex; flex-direction: column; position: relative; }
    .win { flex: 1; display: flex; flex-direction: column; }
    .core { flex: 1; display: flex; flex-direction: column; background: #0C1116; position: relative; overflow: hidden; }
    .menubar {
      height: 30px; padding: 0 14px; background: #141B22; border-bottom: 1px solid rgba(255,255,255,0.08);
      display: flex; align-items: center; gap: 18px; font-size: 11.5px; color: #C7D4DC;
    }
    .menu-active { font-weight: 700; color: #FFFFFF; padding: 2px 8px; border-radius: 5px; background: rgba(16,185,129,0.22); }
    .kbd-hud {
      position: absolute; top: 50%; left: 50%; transform: translate(-50%, -50%);
      padding: 16px 26px; border-radius: 20px; background: rgba(14, 20, 26, 0.96);
      border: 1px solid rgba(16,185,129,0.4); box-shadow: 0 24px 60px rgba(0,0,0,0.8);
      display: flex; align-items: center; gap: 10px; z-index: 10;
    }
    .keycap {
      padding: 8px 13px; border-radius: 10px; font-size: 18px; font-weight: 700;
      background: #1B242C; border: 1px solid rgba(255,255,255,0.16); color: #F2F6F8;
      box-shadow: 0 3px 0 rgba(0,0,0,0.6);
    }
    .sheet {
      position: absolute; inset: 46px 68px 20px;
      background: #131A20; border: 1px solid rgba(255,255,255,0.12);
      border-radius: 20px; padding: 16px 20px;
      box-shadow: 0 30px 80px rgba(0,0,0,0.8), inset 0 1px 0 rgba(255,255,255,0.12);
      display: flex; flex-direction: column; gap: 12px;
    }
    .s-top { display: flex; align-items: center; justify-content: space-between; }
    .s-title { font-size: 17px; font-weight: 750; letter-spacing: -0.02em; }
    .done-btn {
      font-size: 12px; font-weight: 650; padding: 5px 12px; border-radius: 999px;
      background: rgba(16,185,129,0.16); color: #34D399;
    }
    .search-box {
      padding: 9px 14px; border-radius: 12px; background: #0B1014;
      border: 1px solid rgba(255,255,255,0.10); font-size: 13px; color: #F2F6F8;
      display: flex; align-items: center; justify-content: space-between;
    }
    .cursor { display: inline-block; width: 2px; height: 15px; background: #34D399; vertical-align: middle; margin-left: 2px; }
    .rows { display: flex; flex-direction: column; gap: 8px; }
    .s-row {
      padding: 11px 14px; border-radius: 13px; background: #1A232B;
      border: 1px solid rgba(255,255,255,0.06);
      display: flex; align-items: center; justify-content: space-between;
    }
    .sr-t { font-size: 13px; font-weight: 650; color: #F2F6F8; }
    .sr-s { font-size: 11px; color: #8496A1; margin-top: 2px; }
    .sec-lbl { font-size: 11px; font-weight: 700; color: #34D399; letter-spacing: 0.04em; text-transform: uppercase; }
    """
    body = """
    <div class="wrap">
      <div class="double-bezel win">
        <div class="bezel-core core">
          <div class="menubar">
            <span style="font-weight:700;"></span>
            <span class="menu-active" id="waMenu">WhatsApp → Watusi Settings… (⌥⌘,)</span>
            <span>File</span><span>Edit</span><span>View</span>
          </div>

          <div class="kbd-hud" id="kbdHud">
            <span class="keycap mono">⌥</span>
            <span class="keycap mono">⌘</span>
            <span class="keycap mono">,</span>
            <span style="font-size:13px; font-weight:600; color:#6EE7B7; margin-left:6px;">Open Watusi 3</span>
          </div>

          <div class="sheet" id="sheet" style="opacity:0; transform:translateY(36px);">
            <div class="s-top">
              <div class="s-title">⚡ Watusi 3 Settings (Searchable)</div>
              <div class="done-btn">Done</div>
            </div>
            <div class="search-box">
              <div><span style="color:#6E828E;">⌕ </span><span id="qText"></span><span class="cursor"></span></div>
              <span class="mono" style="font-size:10.5px; color:#6E828E;" id="matchCount">11 sections</span>
            </div>
            <div class="sec-lbl" id="secLbl">Master Control &amp; Privacy</div>
            <div class="rows" id="rows"></div>
          </div>
        </div>
      </div>
    </div>
    """
    script = """
    const ALL_ROWS = [
      { sec: 'Privacy & Stealth', q: 'ghost', title: 'Freeze Last Seen', sub: 'Suppress online presence broadcasts', onAt: 2.8 },
      { sec: 'Privacy & Stealth', q: 'ghost', title: 'Read Receipts Policy', sub: 'Hide Blue Ticks · Send on Reply', onAt: 3.3 },
      { sec: 'Privacy & Stealth', q: 'ghost', title: 'Anonymous Status Viewing', sub: 'View stories silently with manual Seen button', onAt: 3.8 },
      { sec: 'View Once & Status', q: 'view once', title: 'Unlimited View Once Viewing', sub: 'Re-open photos & videos repeatedly without expiry', onAt: 5.6 },
      { sec: 'View Once & Status', q: 'view once', title: 'Allow View Once Screenshots', sub: 'Bypass screenshot capture alert warnings', onAt: 6.1 },
      { sec: 'View Once & Status', q: 'view once', title: 'Auto-Save View Once to Vault', sub: 'Copy opened View Once media into Media Vault', onAt: 6.6 },
    ];

    window.renderFrame = function(t) {
      const kbd = document.getElementById('kbdHud');
      const sheet = document.getElementById('sheet');

      const kbdVis = t < 1.15 ? 1 : Math.max(0, 1 - seg(t, 1.15, 1.55));
      kbd.style.opacity = kbdVis;
      kbd.style.transform = `translate(-50%, -50%) scale(${0.94 + 0.06 * seg(t, 0, 0.35)})`;

      const sOpen = seg(t, 0.9, 1.65);
      sheet.style.opacity = sOpen;
      sheet.style.transform = `translateY(${(1 - sOpen) * 40}px)`;

      let query = '';
      if (t >= 1.7 && t < 4.5) {
        const chars = Math.min(5, Math.floor((t - 1.7) / 0.16) + 1);
        query = 'ghost'.slice(0, chars);
      } else if (t >= 4.5) {
        const chars = Math.min(9, Math.floor((t - 4.5) / 0.11) + 1);
        query = 'view once'.slice(0, chars);
      }
      document.getElementById('qText').textContent = query || 'Search Watusi settings (e.g. ghost, view once, theme)…';
      document.getElementById('qText').style.color = query ? '#F2F6F8' : '#637682';

      const activeGroup = t < 4.5 ? 'ghost' : 'view once';
      const filtered = ALL_ROWS.filter(r => r.q === activeGroup);
      document.getElementById('secLbl').textContent = filtered[0].sec;
      document.getElementById('matchCount').textContent = `${filtered.length} matched`;

      const container = document.getElementById('rows');
      container.innerHTML = '';
      filtered.forEach(r => {
        const isOn = t >= r.onAt;
        const row = document.createElement('div');
        row.className = 's-row';
        row.innerHTML = `
          <div><div class="sr-t">${r.title}</div><div class="sr-s">${r.sub}</div></div>
          <div class="switch ${isOn ? 'on' : ''}"><div class="switch-knob"></div></div>
        `;
        container.appendChild(row);
      });
    };
    """
    return html_shell(body, css, script)


def gif_viewonce_security_html() -> str:
    css = """
    .wrap { padding: 20px 26px; height: 100%; display: flex; flex-direction: column; }
    .win { flex: 1; display: flex; flex-direction: column; }
    .core { flex: 1; position: relative; background: #070B0F; display: flex; flex-direction: column; }
    .bar {
      height: 38px; padding: 0 14px; display: flex; align-items: center; justify-content: space-between;
      background: #0F151B; border-bottom: 1px solid rgba(255,255,255,0.07);
    }
    .stage-body { flex: 1; position: relative; padding: 20px 26px; display: grid; grid-template-columns: 1.1fr 0.9fr; gap: 18px; }
    .vo-card {
      border-radius: 18px; padding: 16px;
      background: linear-gradient(145deg, #0D231C, #0A151B);
      border: 1px solid rgba(16,185,129,0.28);
      display: flex; flex-direction: column; gap: 12px;
      position: relative; overflow: hidden;
    }
    .vo-art {
      flex: 1; min-height: 0; border-radius: 14px;
      background:
        radial-gradient(circle at 30% 30%, rgba(52,211,153,0.45), transparent 55%),
        radial-gradient(circle at 75% 70%, rgba(56,189,248,0.35), transparent 55%),
        #081016;
      border: 1px solid rgba(255,255,255,0.12);
      display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px;
    }
    .vo-badge {
      padding: 6px 14px; border-radius: 999px; font-size: 12px; font-weight: 700;
      background: rgba(16,185,129,0.20); border: 1px solid rgba(16,185,129,0.42); color: #A7F3D0;
    }
    .vo-toast {
      padding: 10px 14px; border-radius: 12px; font-size: 12px; font-weight: 600;
      background: rgba(16,185,129,0.14); border: 1px solid rgba(16,185,129,0.34); color: #6EE7B7;
      display: flex; justify-content: space-between; align-items: center;
    }
    .sec-panel {
      display: flex; flex-direction: column; gap: 10px; justify-content: center;
    }
    .sec-item {
      padding: 13px 15px; border-radius: 14px; background: #141C22;
      border: 1px solid rgba(255,255,255,0.08);
      display: flex; justify-content: space-between; align-items: center;
    }
    .blur-overlay {
      position: absolute; inset: 0;
      background: rgba(8, 12, 16, 0.72);
      backdrop-filter: blur(22px);
      display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 14px;
      z-index: 20;
    }
    .touch-ring {
      width: 82px; height: 82px; border-radius: 50%;
      border: 2px solid #10B981;
      background: rgba(16,185,129,0.14);
      display: flex; align-items: center; justify-content: center;
      box-shadow: 0 0 36px rgba(16,185,129,0.35);
    }
    .unlock-btn {
      padding: 8px 18px; border-radius: 999px; font-size: 12.5px; font-weight: 700;
      background: #10B981; color: #042218;
    }
    """
    body = """
    <div class="wrap">
      <div class="double-bezel win">
        <div class="bezel-core core">
          <div class="bar">
            <div class="traffic-lights"><span class="tl tl-r"></span><span class="tl tl-y"></span><span class="tl tl-g"></span></div>
            <div style="font-size:12.5px; font-weight:650;">View Once Vault &amp; Touch ID Security</div>
            <div class="mono" style="font-size:10.5px; color:#6EE7B7;" id="stateLabel">View Once · Unlimited</div>
          </div>

          <div class="stage-body">
            <div class="vo-card">
              <div class="vo-art">
                <div class="vo-badge">① View Once · Re-open #4</div>
                <div style="font-size:12px; color:#B7CBD4;">Screenshot Alert Bypassed · Full Quality</div>
              </div>
              <div class="vo-toast" id="vaultToast" style="opacity:0; transform:translateY(8px);">
                <span>✓ Auto-Saved to Media Vault</span>
                <span class="mono" style="font-size:10.5px;">IMG_0492.JPG</span>
              </div>
            </div>

            <div class="sec-panel">
              <div class="sec-item">
                <div><div style="font-size:13px; font-weight:650;">Unlimited View Once</div><div style="font-size:11px; color:#8496A1;">Open photos &amp; videos anytime</div></div>
                <div class="switch on"><div class="switch-knob"></div></div>
              </div>
              <div class="sec-item">
                <div><div style="font-size:13px; font-weight:650;">Allow Screenshots</div><div style="font-size:11px; color:#8496A1;">Zero capture notification</div></div>
                <div class="switch on"><div class="switch-knob"></div></div>
              </div>
              <div class="sec-item">
                <div><div style="font-size:13px; font-weight:650;">App-Switcher Privacy Blur</div><div style="font-size:11px; color:#8496A1;">Blurs window on ⌘Tab / resign focus</div></div>
                <div class="switch on"><div class="switch-knob"></div></div>
              </div>
              <div class="sec-item">
                <div><div style="font-size:13px; font-weight:650;">Touch ID App &amp; Chat Lock</div><div style="font-size:11px; color:#8496A1;">Biometric &amp; Mac password unlock</div></div>
                <div class="switch on"><div class="switch-knob"></div></div>
              </div>
            </div>

            <div class="blur-overlay" id="blurOverlay" style="opacity:0;">
              <div class="touch-ring" id="touchRing">
                <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#34D399" stroke-width="1.8" stroke-linecap="round">
                  <path d="M12 11v4m-4-3a4 4 0 0 1 8 0v2m-11-1a7 7 0 0 1 14 0v1m-10 4a3 3 0 0 0 6 0"/>
                  <path d="M5 9a9 9 0 0 1 14 0"/>
                </svg>
              </div>
              <div style="font-size:15px; font-weight:700;" id="blurTitle">Privacy Blur Active (⌘Tab)</div>
              <div class="unlock-btn" id="unlockBtn">Unlock with Touch ID</div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
    script = """
    window.renderFrame = function(t) {
      const pToast = seg(t, 0.7, 1.3);
      const toast = document.getElementById('vaultToast');
      toast.style.opacity = pToast;
      toast.style.transform = `translateY(${(1 - pToast) * 8}px)`;

      // t=3.0..3.6 -> App switcher blur drops down; t=5.8..6.4 -> Touch ID unlocks
      const blurIn = seg(t, 3.0, 3.6);
      const blurOut = seg(t, 5.8, 6.4);
      const blurOpacity = Math.max(0, blurIn - blurOut);
      const ov = document.getElementById('blurOverlay');
      ov.style.opacity = blurOpacity;

      const lbl = document.getElementById('stateLabel');
      const bTitle = document.getElementById('blurTitle');
      const uBtn = document.getElementById('unlockBtn');
      const ring = document.getElementById('touchRing');

      if (t < 3.0) {
        lbl.textContent = 'View Once · Saved to Vault';
      } else if (t < 4.7) {
        lbl.textContent = 'Window Inactive · Privacy Blur';
        bTitle.textContent = 'Privacy Blur Active (⌘Tab)';
        uBtn.textContent = 'Unlock with Touch ID';
        ring.style.transform = 'scale(1)';
      } else if (t < 5.9) {
        lbl.textContent = 'Touch ID Authenticating…';
        bTitle.textContent = 'Touch ID Verified ✓';
        uBtn.textContent = 'Unlocked';
        const pulse = 1 + 0.08 * Math.sin((t - 4.7) * 8);
        ring.style.transform = `scale(${pulse})`;
      } else {
        lbl.textContent = 'Unlocked · Vault & Chats Ready';
      }
    };
    """
    return html_shell(body, css, script)


def main() -> None:
    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    write_svgs()
    icon_uri = icon_data_uri()

    with tempfile.TemporaryDirectory(prefix="watusi-showcase-") as tmp_str:
        tmp_dir = Path(tmp_str)
        with sync_playwright() as p:
            browser = p.chromium.launch(executable_path=CHROME_BIN, headless=True)
            page = browser.new_page(viewport={"width": 1280, "height": 740}, device_scale_factor=2)

            print("[*] Rendering studio PNGs...")
            render_hero_png(page, icon_uri, tmp_dir)
            render_bento_png(page, tmp_dir)
            render_architecture_png(page, icon_uri, tmp_dir)
            render_dmg_assets(page, icon_uri, tmp_dir)

            # Render GIFs at crisp 1x 960x560 for compact fast-loading GitHub Camo GIFs
            gif_page = browser.new_page(viewport={"width": 960, "height": 560}, device_scale_factor=1)
            print("[*] Rendering animated GIFs...")
            render_gif(gif_page, gif_antirevoke_privacy_html(), ASSETS_DIR / "demo-antirevoke-privacy.gif", 7.2, 15, tmp_dir, "antirevoke")
            render_gif(gif_page, gif_themes_live_html(), ASSETS_DIR / "demo-themes-live.gif", 9.6, 15, tmp_dir, "themes")
            render_gif(gif_page, gif_settings_search_html(), ASSETS_DIR / "demo-settings-search.gif", 8.0, 15, tmp_dir, "settings")
            render_gif(gif_page, gif_viewonce_security_html(), ASSETS_DIR / "demo-viewonce-security.gif", 7.4, 15, tmp_dir, "viewonce")

            # Also render PNG previews of our 3 SVG buttons for visual QA inspection
            svg_page = browser.new_page(viewport={"width": 440, "height": 120}, device_scale_factor=2)
            for name in ("download-cta", "release-cta", "coffee-cta"):
                svg_content = (ASSETS_DIR / f"{name}.svg").read_text(encoding="utf-8")
                svg_page.set_content(f"<body style='margin:0;background:#0d1117;display:flex;align-items:center;justify-content:center;height:100vh'>{svg_content}</body>")
                svg_page.screenshot(path=str(QA_DIR / f"svg_{name}.png"))

            browser.close()

    print("\n[+] Generated assets:")
    for f in sorted(ASSETS_DIR.iterdir()):
        mb = f.stat().st_size / (1024 * 1024)
        print(f"  - {f.name}: {mb:.2f} MB ({f.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
