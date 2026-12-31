#!/usr/bin/env python3
"""Generate clean relative HTML composition templates and render @2x PNGs via headless Chrome."""

from __future__ import annotations
import subprocess
from pathlib import Path

CHROME = "google-chrome"
STAGE = Path("./.stage")
REPO_README_ASSETS = Path(__file__).resolve().parent.parent


HERO_CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 1200px;
  height: 420px;
  overflow: hidden;
  background: transparent;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "PingFang SC", "Hiragino Sans GB", sans-serif;
  -webkit-font-smoothing: antialiased;
}
.canvas {
  position: relative;
  width: 1200px;
  height: 420px;
  border-radius: 28px;
  overflow: hidden;
  background:
    radial-gradient(460px 300px at 73% 38%, rgba(117, 240, 255, 0.20), rgba(201, 151, 255, 0.12) 48%, rgba(11, 14, 23, 0) 100%),
    radial-gradient(380px 260px at 88% 76%, rgba(255, 168, 138, 0.13), rgba(11, 14, 23, 0) 100%),
    linear-gradient(135deg, #0B0E17 0%, #111625 56%, #141C30 100%);
  border: 1.5px solid rgba(130, 158, 214, 0.24);
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 44px 48px 44px 54px;
}
.left {
  width: 650px;
  z-index: 3;
  display: flex;
  flex-direction: column;
}
.eyebrow-row {
  display: inline-flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 14px;
}
.eyebrow-badge {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 5px 12px;
  border-radius: 999px;
  background: rgba(117, 240, 255, 0.10);
  border: 1px solid rgba(117, 240, 255, 0.28);
  color: #75F0FF;
  font-size: 13px;
  font-weight: 700;
  letter-spacing: 0.09em;
  text-transform: uppercase;
}
.title-row {
  display: flex;
  align-items: center;
  gap: 18px;
  margin-bottom: 12px;
}
.app-icon {
  width: 68px;
  height: 68px;
  border-radius: 16px;
  filter: drop-shadow(0 10px 22px rgba(0, 0, 0, 0.45));
}
h1 {
  font-size: 62px;
  line-height: 1.02;
  font-weight: 800;
  letter-spacing: -0.03em;
  color: #F4F6FA;
}
.tagline {
  font-size: 24px;
  line-height: 1.3;
  font-weight: 650;
  background: linear-gradient(90deg, #F4F6FA 0%, #9BEFFF 48%, #DAB6FF 78%, #FFB79E 100%);
  -webkit-background-clip: text;
  -webkit-text-fill-color: transparent;
  margin-bottom: 12px;
}
.desc {
  font-size: 17.5px;
  line-height: 1.52;
  color: #A6B6D4;
  max-width: 615px;
  margin-bottom: 24px;
}
.pills {
  display: flex;
  flex-wrap: nowrap;
  gap: 8px;
}
.pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 12px;
  border-radius: 999px;
  background: rgba(23, 33, 54, 0.88);
  border: 1px solid rgba(92, 126, 188, 0.34);
  font-size: 13px;
  font-weight: 650;
  color: #E7EEFC;
  white-space: nowrap;
}
.dot-cyan { width: 7px; height: 7px; border-radius: 50%; background: #75F0FF; box-shadow: 0 0 8px #75F0FF; }
.dot-lilac { width: 7px; height: 7px; border-radius: 50%; background: #C997FF; box-shadow: 0 0 8px #C997FF; }
.dot-coral { width: 7px; height: 7px; border-radius: 50%; background: #FFA88A; box-shadow: 0 0 8px #FFA88A; }
.dot-opal { width: 7px; height: 7px; border-radius: 50%; background: #F4F6FA; }

.right {
  position: relative;
  width: 452px;
  height: 356px;
  z-index: 2;
}
.menubar-strip {
  position: absolute;
  top: 4px;
  right: 6px;
  display: inline-flex;
  align-items: center;
  gap: 12px;
  padding: 6px 14px;
  border-radius: 999px;
  background: rgba(244, 246, 250, 0.93);
  border: 1px solid rgba(255, 255, 255, 0.7);
  box-shadow: 0 10px 26px rgba(0, 0, 0, 0.35);
  color: #121622;
  font-size: 13px;
  font-weight: 650;
  z-index: 5;
}
.mb-icon {
  width: 17px;
  height: 17px;
  display: block;
}
.mb-sep {
  width: 1px;
  height: 12px;
  background: rgba(18, 22, 34, 0.18);
}
.speaker-wrap {
  position: absolute;
  left: -6px;
  bottom: -6px;
  width: 242px;
  height: 324px;
  display: flex;
  align-items: flex-end;
  justify-content: center;
  z-index: 2;
}
.speaker-halo {
  position: absolute;
  top: 12px;
  left: 26px;
  width: 190px;
  height: 120px;
  border-radius: 50%;
  background: radial-gradient(circle, rgba(117,240,255,0.34) 0%, rgba(201,151,255,0.22) 50%, rgba(11,14,23,0) 76%);
  filter: blur(14px);
  z-index: 1;
}
.speaker {
  position: relative;
  width: 226px;
  height: auto;
  z-index: 2;
  filter: drop-shadow(0 20px 32px rgba(0, 0, 0, 0.62));
}
.diurnal-tag {
  position: absolute;
  left: 14px;
  bottom: 10px;
  padding: 5px 11px;
  border-radius: 999px;
  background: rgba(13, 18, 32, 0.86);
  border: 1px solid rgba(117, 240, 255, 0.30);
  color: #CFE0FF;
  font-size: 12px;
  font-weight: 600;
  z-index: 4;
  backdrop-filter: blur(8px);
}
.menu-card {
  position: absolute;
  right: -12px;
  top: 42px;
  width: 278px;
  height: auto;
  z-index: 4;
  filter: drop-shadow(0 22px 38px rgba(4, 7, 15, 0.65));
}
"""

SHOWCASE_CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 1200px;
  height: 660px;
  overflow: hidden;
  background: transparent;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "PingFang SC", "Hiragino Sans GB", sans-serif;
  -webkit-font-smoothing: antialiased;
}
.board {
  width: 1200px;
  height: 660px;
  border-radius: 28px;
  overflow: hidden;
  background:
    radial-gradient(520px 300px at 18% 15%, rgba(117, 240, 255, 0.11), rgba(11, 14, 23, 0) 100%),
    radial-gradient(520px 340px at 86% 84%, rgba(201, 151, 255, 0.11), rgba(11, 14, 23, 0) 100%),
    linear-gradient(160deg, #0B0E17 0%, #101524 55%, #0D1220 100%);
  border: 1.5px solid rgba(130, 158, 214, 0.24);
  padding: 24px 32px 24px 32px;
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.top-bar {
  display: flex;
  align-items: flex-end;
  justify-content: space-between;
}
.top-eyebrow {
  color: #75F0FF;
  font-size: 13px;
  font-weight: 700;
  letter-spacing: 0.1em;
  text-transform: uppercase;
  margin-bottom: 5px;
}
.top-title {
  color: #F4F6FA;
  font-size: 27px;
  font-weight: 750;
  letter-spacing: -0.015em;
}
.icon-pill-box {
  display: flex;
  align-items: center;
  gap: 14px;
  padding: 8px 16px;
  border-radius: 16px;
  background: rgba(23, 32, 53, 0.85);
  border: 1px solid rgba(110, 142, 204, 0.28);
}
.icon-pair {
  display: flex;
  align-items: center;
  gap: 10px;
}
.icon-chip {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 10px;
  border-radius: 999px;
  background: #F4F6FA;
  color: #111625;
  font-size: 12.5px;
  font-weight: 700;
}
.icon-chip.off {
  background: rgba(244, 246, 250, 0.15);
  color: #D8E2F5;
  border: 1px solid rgba(244, 246, 250, 0.22);
}
.icon-chip img {
  width: 16px;
  height: 16px;
}
.icon-chip.off img {
  filter: invert(1);
}
.icon-caption {
  color: #9FB0CF;
  font-size: 13px;
  font-weight: 550;
}

.grid {
  display: grid;
  grid-template-columns: 515px 605px;
  gap: 16px;
  flex: 1;
  min-height: 0;
}
.card {
  position: relative;
  border-radius: 22px;
  background: rgba(20, 27, 45, 0.82);
  border: 1px solid rgba(102, 132, 192, 0.24);
  padding: 15px 18px;
  overflow: hidden;
  display: flex;
  flex-direction: column;
}
.card-tag {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  font-size: 12.5px;
  font-weight: 700;
  letter-spacing: 0.06em;
  text-transform: uppercase;
  color: #75F0FF;
  margin-bottom: 4px;
}
.card-tag.lilac { color: #C997FF; }
.card-tag.coral { color: #FFA88A; }
.card-title {
  font-size: 18.5px;
  font-weight: 720;
  color: #F4F6FA;
  margin-bottom: 3px;
}
.card-sub {
  font-size: 13.5px;
  color: #9EB0D0;
  line-height: 1.38;
}

.left-card .img-stage {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-top: 6px;
}
.cascade-img {
  width: 472px;
  height: auto;
  max-height: 432px;
  object-fit: contain;
}

.right-col {
  display: flex;
  flex-direction: column;
  gap: 16px;
  min-height: 0;
}
.top-subgrid {
  display: grid;
  grid-template-columns: 336px 253px;
  gap: 16px;
  height: 244px;
}
.switch-stage {
  flex: 1;
  position: relative;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-top: 2px;
}
.switch-auto {
  position: absolute;
  left: -4px;
  top: 4px;
  width: 176px;
  height: auto;
  z-index: 2;
}
.switch-hold {
  position: absolute;
  right: -4px;
  bottom: -2px;
  width: 180px;
  height: auto;
  z-index: 3;
}
.sched-stage {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-top: 2px;
}
.sched-img {
  width: 214px;
  height: auto;
  max-height: 174px;
  object-fit: contain;
}
.bottom-card {
  flex: 1;
  min-height: 0;
}
.devices-stage {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-top: 2px;
  min-height: 0;
}
.devices-img {
  width: auto;
  height: 100%;
  max-width: 560px;
  max-height: 222px;
  object-fit: contain;
}
"""


def build_hero_html(lang: str, asset_prefix: str) -> str:
    if lang == "en":
        eyebrow = "macOS Native Menu Bar Utility · HomePod (2nd Gen)"
        tagline = "Aurora by day. Bedroom dark by night."
        desc = (
            "Automatic and 1-click control for HomePod’s top Sound Glow LED—"
            "synced with Dark Mode, Sleep Focus, overnight schedules, and Home Wi-Fi."
        )
        pills = [
            ("dot-cyan", "~256 KB Pure AppKit"),
            ("dot-lilac", "0 Polling Timers"),
            ("dot-coral", "5,788 Assertions"),
            ("dot-opal", "100% Offline"),
        ]
        mb_text = "Auto · Glow On"
        diurnal = "Day Glow · Night Hush"
        cutout_dir = "en"
    else:
        eyebrow = "原生 macOS 菜单栏工具 · HomePod（第二代）"
        tagline = "白昼流光溢彩，入夜静默无光。"
        desc = (
            "为 HomePod 顶部「声音光晕」补齐缺失的自动化与菜单栏一键开关——"
            "联动深色外观、睡眠专注、跨夜定时与家庭 Wi-Fi 围栏。"
        )
        pills = [
            ("dot-cyan", "~256 KB 原生体积"),
            ("dot-lilac", "0 轮询事件驱动"),
            ("dot-coral", "5,788 项离线断言"),
            ("dot-opal", "100% 纯本地运行"),
        ]
        mb_text = "自动 · 光晕已开启"
        diurnal = "白昼流光 · 入夜静默"
        cutout_dir = "zh-Hans"

    pills_html = "\n".join(
        f'<span class="pill"><span class="{cls}"></span>{txt}</span>'
        for cls, txt in pills
    )
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<style>{HERO_CSS}</style>
</head>
<body>
  <div class="canvas">
    <div class="left">
      <div class="eyebrow-row">
        <span class="eyebrow-badge">{eyebrow}</span>
      </div>
      <div class="title-row">
        <img class="app-icon" src="{asset_prefix}/HushGlow.svg" alt="HushGlow Icon">
        <h1>HushGlow</h1>
      </div>
      <div class="tagline">{tagline}</div>
      <p class="desc">{desc}</p>
      <div class="pills">
        {pills_html}
      </div>
    </div>
    <div class="right">
      <div class="menubar-strip">
        <img class="mb-icon" src="{asset_prefix}/MenuBar-On.svg" alt="Menu Bar On">
        <span class="mb-sep"></span>
        <span>{mb_text}</span>
      </div>
      <div class="speaker-wrap">
        <div class="speaker-halo"></div>
        <img class="speaker" src="{asset_prefix}/hero-speaker-cutout.png" alt="HomePod Sound Glow">
        <div class="diurnal-tag">{diurnal}</div>
      </div>
      <img class="menu-card" src="{asset_prefix}/cutouts/{cutout_dir}/01-main-auto-on.png" alt="HushGlow Menu">
    </div>
  </div>
</body>
</html>
"""


def build_showcase_html(lang: str, asset_prefix: str) -> str:
    if lang == "en":
        eyebrow = "100% Authentic AppKit Captures · Non-Activating 19pt Frosted-Glass Panels"
        title = "Native macOS Craftsmanship, Down to Every Pixel"
        chip_on = "Glow ON"
        chip_off = "Hush OFF"
        icon_cap = "Aligned vector silhouettes"
        c1_tag = "Dual-Panel Cascade"
        c1_title = "Non-Activating Floating Menus"
        c1_sub = "Inspect or configure rules over full-screen apps without ever stealing active window focus."
        c2_tag = "Smart 3-State Pill"
        c2_title = "Blue Auto vs. Green Hold"
        c2_sub = "Manual overrides hold politely until the next transition."
        c3_tag = "Time Window"
        c3_title = "Overnight Schedule"
        c3_sub = "22:00 → next day 07:00."
        c4_tag = "Multi-HomePod · Sleep Focus · Local SSID Geofence"
        c4_title = "Context-Aware Room & Privacy Submenus"
        c4_sub = "Disambiguates Bedroom vs. Studio speakers, overrides during Sleep Focus, and pauses away from home Wi-Fi."
        cutout_dir = "en"
    else:
        eyebrow = "100% 真实 AppKit 原生实拍 · 双层非激活 19pt 毛玻璃置顶面板"
        title = "像 macOS 原生系统组件一样克制、细腻、零打扰"
        chip_on = "光晕开启"
        chip_off = "静默关闭"
        icon_cap = "亮/灭同轮廓像素级对齐"
        c1_tag = "双面板级联交互"
        c1_title = "非激活式置顶毛玻璃菜单"
        c1_sub = "支持悬停展开与方向键导航，即使在全屏空间呼出也绝不抢占当前窗口焦点。"
        c2_tag = "三态智能胶囊开关"
        c2_title = "蓝色自动 vs 绿色手动保持"
        c2_sub = "手动拨动后自动保持至下次规则切换，支持一键恢复。"
        c3_tag = "跨夜时段引擎"
        c3_title = "自定义跨夜定时"
        c3_sub = "支持 22:00 → 次日 07:00。"
        c4_tag = "多房间 HomePod · 睡眠专注覆盖 · 本地家庭 Wi-Fi 围栏"
        c4_title = "场景感知子菜单与隐私边界"
        c4_sub = "自动区分「卧室 · HomePod」与「书房 · HomePod」，支持睡眠专注优先熄灯与离家暂停。"
        cutout_dir = "zh-Hans"

    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<style>{SHOWCASE_CSS}</style>
</head>
<body>
  <div class="board">
    <div class="top-bar">
      <div>
        <div class="top-eyebrow">{eyebrow}</div>
        <div class="top-title">{title}</div>
      </div>
      <div class="icon-pill-box">
        <div class="icon-pair">
          <span class="icon-chip"><img src="{asset_prefix}/MenuBar-On.svg" alt="On">{chip_on}</span>
          <span class="icon-chip off"><img src="{asset_prefix}/MenuBar-Off.svg" alt="Off">{chip_off}</span>
        </div>
        <span class="icon-caption">{icon_cap}</span>
      </div>
    </div>

    <div class="grid">
      <div class="card left-card">
        <div class="card-tag">{c1_tag}</div>
        <div class="card-title">{c1_title}</div>
        <div class="card-sub">{c1_sub}</div>
        <div class="img-stage">
          <img class="cascade-img" src="{asset_prefix}/cutouts/{cutout_dir}/02-cascading-settings.png" alt="Cascading Settings">
        </div>
      </div>

      <div class="right-col">
        <div class="top-subgrid">
          <div class="card">
            <div class="card-tag lilac">{c2_tag}</div>
            <div class="card-title">{c2_title}</div>
            <div class="card-sub">{c2_sub}</div>
            <div class="switch-stage">
              <img class="switch-auto" src="{asset_prefix}/cutouts/{cutout_dir}/01-main-auto-on.png" alt="Auto On">
              <img class="switch-hold" src="{asset_prefix}/cutouts/{cutout_dir}/04-manual-hold.png" alt="Manual Hold">
            </div>
          </div>

          <div class="card">
            <div class="card-tag coral">{c3_tag}</div>
            <div class="card-title">{c3_title}</div>
            <div class="card-sub">{c3_sub}</div>
            <div class="sched-stage">
              <img class="sched-img" src="{asset_prefix}/cutouts/{cutout_dir}/03b-schedule-overnight.png" alt="Schedule Editor">
            </div>
          </div>
        </div>

        <div class="card bottom-card">
          <div class="card-tag">{c4_tag}</div>
          <div class="card-title">{c4_title}</div>
          <div class="card-sub">{c4_sub}</div>
          <div class="devices-stage">
            <img class="devices-img" src="{asset_prefix}/cutouts/{cutout_dir}/05-devices-and-sleep.png" alt="Devices Network and Sleep Focus">
          </div>
        </div>
      </div>
    </div>
  </div>
</body>
</html>
"""


def render_html(html_path: Path, out_png: Path, width: int, height: int) -> None:
    cmd = [
        CHROME,
        "--headless=new",
        "--disable-gpu",
        "--hide-scrollbars",
        "--default-background-color=00000000",
        "--force-device-scale-factor=2",
        f"--window-size={width},{height}",
        f"--screenshot={out_png}",
        html_path.as_uri(),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    src_dir = REPO_README_ASSETS / "source"
    src_dir.mkdir(parents=True, exist_ok=True)

    for lang in ("en", "zh"):
        # Save clean relative source templates in repo (zero personal paths)
        (src_dir / f"hero-compose-{lang}.html").write_text(
            build_hero_html(lang, "."), encoding="utf-8"
        )
        (src_dir / f"showcase-compose-{lang}.html").write_text(
            build_showcase_html(lang, "."), encoding="utf-8"
        )

        # Write staged HTML in ./.stage and render @2x PNGs
        stage_hero = STAGE / f"hero-{lang}.html"
        stage_showcase = STAGE / f"showcase-{lang}.html"
        stage_hero.write_text(build_hero_html(lang, "."), encoding="utf-8")
        stage_showcase.write_text(build_showcase_html(lang, "."), encoding="utf-8")

        render_html(stage_hero, REPO_README_ASSETS / f"hero-{lang}.png", 1200, 420)
        render_html(stage_showcase, REPO_README_ASSETS / f"showcase-{lang}.png", 1200, 660)

    # Also render pure SVGs to /tmp for visual inspection
    for svg_name, (w, h) in [
        ("workflow-en.svg", (1200, 440)),
        ("workflow-zh.svg", (1200, 440)),
        ("architecture-en.svg", (1200, 640)),
        ("architecture-zh.svg", (1200, 640)),
    ]:
        svg_path = REPO_README_ASSETS / svg_name
        out_tmp = STAGE / svg_name.replace(".svg", ".png")
        render_html(svg_path, out_tmp, w, h)


if __name__ == "__main__":
    main()
