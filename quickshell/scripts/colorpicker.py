#!/usr/bin/env python3
import os
import re
import shutil
import subprocess
import sys


def _pick_gnome_color() -> str:
    res = subprocess.run(
        [
            "gdbus", "call", "--session",
            "--dest", "org.gnome.Shell.Screenshot",
            "--object-path", "/org/gnome/Shell/Screenshot",
            "--method", "org.gnome.Shell.Screenshot.PickColor",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        return ""
    m = re.search(r"\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)", res.stdout)
    if not m:
        return ""
    r, g, b = (max(0, min(255, round(float(x) * 255))) for x in m.groups())
    return f"#{r:02x}{g:02x}{b:02x}"


def _copy_clipboard(txt: str) -> None:
    if shutil.which("wl-copy"):
        subprocess.run(["wl-copy"], input=txt, text=True, check=False)


def pick_color():
    if any(a in ("-h", "--help", "help") for a in sys.argv[1:]):
        from _cli_ui import get_style, render_help_box
        st = get_style()
        sections = [
            ("usage", [
                ("pick [--copy|-c]", "sample any pixel on screen (copies hex to clipboard)"),
            ]),
        ]
        print("\n".join(render_help_box("pick", "cross-desktop color eyedropper (hyprland + gnome)", sections, icon="󰈊", max_width=76, border_color=st.cyan, style=st)))
        return

    from _cli_ui import flatpak_block_message, get_style, in_flatpak
    if in_flatpak():
        st = get_style()
        print(f"{st.red}󰅚 {flatpak_block_message('pick')}{st.reset}", file=sys.stderr)
        sys.exit(1)

    do_copy = ("--copy" in sys.argv or "-c" in sys.argv or os.path.basename(sys.argv[0]) == "pick")
    hx = ""
    try:
        if "gnome" in os.environ.get("XDG_CURRENT_DESKTOP", "").lower():
            hx = _pick_gnome_color()
        elif os.path.basename(sys.argv[0]) == "pick" and shutil.which("hyprpicker"):
            res = subprocess.run(["hyprpicker", "-n"], capture_output=True, text=True, check=False)
            hx = res.stdout.strip()
        else:
            slurp = subprocess.run(
                ["slurp", "-p", "-b", "00000000", "-c", "00000000"],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            geom = slurp.stdout.strip()
            if slurp.returncode != 0 or not geom:
                sys.exit(0)
            grim = subprocess.run(
                ["grim", "-g", geom, "-t", "ppm", "-"],
                capture_output=True,
                timeout=5,
                check=False,
            )
            raw = grim.stdout
            if grim.returncode == 0 and raw.startswith(b"P6") and len(raw) >= 3:
                r, g, b = raw[-3], raw[-2], raw[-1]
                hx = f"#{r:02x}{g:02x}{b:02x}"
    except Exception:
        sys.exit(1)

    if not hx:
        sys.exit(1)
    if do_copy:
        _copy_clipboard(hx)
    if sys.stdout.isatty() and os.path.basename(sys.argv[0]) == "pick":
        st = get_style()
        swatch = f"{st.bg_hex(hx)}    {st.reset} " if st.enabled else ""
        h = hx.lstrip("#")
        rgb_str = f" {st.dim}rgb({int(h[0:2], 16)}, {int(h[2:4], 16)}, {int(h[4:6], 16)}){st.reset}" if len(h) == 6 else ""
        copied = f" {st.green}copied{st.reset}" if do_copy else ""
        print(f"{swatch}{st.bold}{hx}{st.reset}{rgb_str}{copied}")
    else:
        print(hx)


if __name__ == "__main__":
    pick_color()
