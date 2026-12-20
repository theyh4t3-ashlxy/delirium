from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from typing import List, Optional, Tuple

from _cli_ui import (
    render_kv_tree as _ui_render_kv_tree,
    render_meter as _ui_render_meter,
    term_size,
)

from .core import CONFIG_DIR, S, STATE_DIR, render_box


def _read_max_volume_ratio() -> float:
    for cfg in (STATE_DIR / "quickshell" / "settings.conf", CONFIG_DIR / "quickshell" / "settings.conf"):
        if cfg.is_file():
            try:
                m = re.search(r"^\s*volumeMax\s*=\s*(\d+)", cfg.read_text(encoding="utf-8", errors="ignore"), re.MULTILINE)
                if m:
                    return max(1.0, min(2.0, int(m.group(1)) / 100.0))
            except Exception:
                pass
    return 1.5


def _wpctl_volume_info(target: str) -> Tuple[Optional[int], bool]:
    if not shutil.which("wpctl"):
        return None, False
    try:
        out = subprocess.check_output(["wpctl", "get-volume", str(target)], text=True, timeout=2).strip()
        m = re.search(r"Volume:\s*([0-9]+(?:\.[0-9]+)?)", out)
        pct = int(round(float(m.group(1)) * 100)) if m else None
        muted = "[MUTED]" in out
        return pct, muted
    except Exception:
        return None, False


def _pw_audio_snapshot(include_volumes: bool = True) -> Optional[dict]:
    if not shutil.which("pw-dump"):
        return None
    try:
        objs = json.loads(subprocess.check_output(["pw-dump"], text=True, timeout=3))
    except Exception:
        return None

    default_sink_name = ""
    default_source_name = ""
    sinks: List[dict] = []
    sources: List[dict] = []
    streams: List[dict] = []
    links: List[Tuple[int, int]] = []

    for o in objs:
        otype = o.get("type", "")
        if otype == "PipeWire:Interface:Metadata":
            props = o.get("props", {}) or {}
            if props.get("metadata.name") == "default":
                for ent in (o.get("metadata") or []):
                    val = ent.get("value")
                    if isinstance(val, dict):
                        if ent.get("key") == "default.audio.sink":
                            default_sink_name = str(val.get("name", ""))
                        elif ent.get("key") == "default.audio.source":
                            default_source_name = str(val.get("name", ""))
        elif otype == "PipeWire:Interface:Link":
            info = o.get("info", {}) or {}
            if info.get("state") in ("active", "paused", "allocating", "negotiating", "init", None):
                on = info.get("output-node-id")
                inn = info.get("input-node-id")
                if isinstance(on, int) and isinstance(inn, int):
                    links.append((on, inn))

    for o in objs:
        if o.get("type") != "PipeWire:Interface:Node":
            continue
        info = o.get("info", {}) or {}
        props = info.get("props", {}) or {}
        mc = props.get("media.class", "")
        nid = o.get("id")
        if not isinstance(nid, int):
            continue
        serial = props.get("object.serial", nid)
        name = str(props.get("node.name", ""))
        desc = str(props.get("node.description") or props.get("node.nick") or name)
        if mc == "Audio/Sink":
            sinks.append({
                "id": nid,
                "serial": serial,
                "name": name,
                "description": desc,
                "volume": None,
                "muted": False,
                "default": name == default_sink_name,
            })
        elif mc == "Audio/Source":
            sources.append({
                "id": nid,
                "serial": serial,
                "name": name,
                "description": desc,
                "volume": None,
                "muted": False,
                "default": name == default_source_name,
            })
        elif mc in ("Stream/Output/Audio", "Stream/Input/Audio"):
            app_name = str(props.get("application.name") or props.get("media.name") or desc)
            routed_id = None
            if mc == "Stream/Output/Audio":
                for out_n, in_n in links:
                    if out_n == nid:
                        routed_id = in_n
                        break
            else:
                for out_n, in_n in links:
                    if in_n == nid:
                        routed_id = out_n
                        break
            streams.append({
                "id": nid,
                "serial": serial,
                "direction": "playback" if mc == "Stream/Output/Audio" else "capture",
                "app": app_name,
                "media": str(props.get("media.name", "")),
                "volume": None,
                "muted": False,
                "routed_node_id": routed_id,
            })

    if include_volumes and shutil.which("wpctl"):
        vol_targets = sinks + sources + streams
        procs: List[Tuple[dict, subprocess.Popen]] = []
        for item in vol_targets:
            try:
                p = subprocess.Popen(
                    ["wpctl", "get-volume", str(item["id"])],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                )
                procs.append((item, p))
            except Exception:
                pass
        for item, p in procs:
            try:
                out, _ = p.communicate(timeout=1.5)
                if p.returncode == 0 and out:
                    m = re.search(r"Volume:\s*([0-9]+(?:\.[0-9]+)?)", out)
                    if m:
                        item["volume"] = int(round(float(m.group(1)) * 100))
                    item["muted"] = "[MUTED]" in out
            except Exception:
                try:
                    p.kill()
                    p.communicate()
                except Exception:
                    pass

    node_by_id = {d["id"]: d for d in sinks + sources}
    for st in streams:
        tgt = node_by_id.get(st["routed_node_id"]) if st["routed_node_id"] else None
        st["routed_to"] = tgt["description"] if tgt else None

    def_sink = next((s for s in sinks if s["default"]), sinks[0] if sinks else None)
    def_src = next((s for s in sources if s["default"]), sources[0] if sources else None)
    return {
        "default_sink": def_sink,
        "default_source": def_src,
        "sinks": sinks,
        "sources": sources,
        "streams": streams,
    }


def _resolve_pw_node(nodes: List[dict], query: str, key: str = "description") -> Optional[dict]:
    q = query.strip().lower()
    if q.isdigit():
        num = int(q)
        for n in nodes:
            if n.get("id") == num:
                return n
    for n in nodes:
        if str(n.get(key, "")).lower() == q or str(n.get("name", "")).lower() == q:
            return n
    for n in nodes:
        hay = " ".join(str(n.get(k, "") or "") for k in (key, "name", "description", "media")).lower()
        if q in hay:
            return n
    return None


def _run_wpctl(cmd_args: List[str], timeout: float = 4.0) -> Tuple[bool, str]:
    if not shutil.which("wpctl"):
        return False, "wpctl binary not found on path"
    try:
        r = subprocess.run(["wpctl", *cmd_args], capture_output=True, text=True, timeout=timeout)
        return r.returncode == 0, (r.stderr.strip() or r.stdout.strip())
    except subprocess.TimeoutExpired:
        return False, f"wpctl timed out ({' '.join(cmd_args[:2])})"


def _parse_vol_step(tok: Optional[str], default: str = "5") -> Optional[str]:
    if tok is None or not tok.strip():
        return default
    raw = tok.strip()
    if not re.fullmatch(r"\d+(?:\.\d+)?%?", raw):
        return None
    val_str = raw.rstrip("%")
    val = float(val_str)
    if val <= 0 or val > 150:
        return None
    if "." in val_str:
        normalized = f"{val:g}"
    else:
        normalized = str(int(val))
    return normalized


def _print_audio_status(snap: dict, as_json: bool = False) -> None:
    if as_json:
        print(json.dumps(snap, indent=2))
        return
    ds = snap.get("default_sink")
    dm = snap.get("default_source")
    w = min(max(44, term_size()[0] - 4), 104)
    summary_rows: List[Tuple[str, str]] = []
    if ds:
        m = f" {S.red}[muted]{S.reset}" if ds.get("muted") else ""
        bar = _ui_render_meter(ds.get("volume"), width=10, style=S)
        summary_rows.append(("output", f"{bar}{m} · {ds['description']} {S.dim}(id={ds['id']}){S.reset}"))
    if dm:
        m = f" {S.red}[muted]{S.reset}" if dm.get("muted") else ""
        bar = _ui_render_meter(dm.get("volume"), width=10, style=S)
        summary_rows.append(("input", f"{bar}{m} · {dm['description']} {S.dim}(id={dm['id']}){S.reset}"))

    lines: List[str] = _ui_render_kv_tree(summary_rows, key_width=8, style=S)
    if lines:
        lines.append("")

    lines.append(f" {S.bold}{S.magenta}outputs{S.reset}")
    for s in snap.get("sinks", []):
        mark = f"{S.green}●{S.reset}" if s["default"] else f"{S.dim}○{S.reset}"
        vol = f"{s['volume']}%" if s["volume"] is not None else "--"
        mut = f" {S.red}[muted]{S.reset}" if s["muted"] else ""
        lines.append(f"   {mark} [{s['id']:>3}] {S.cyan}{vol:>4}{S.reset}{mut} · {s['description']}")

    lines.append("")
    lines.append(f" {S.bold}{S.magenta}inputs{S.reset}")
    for s in snap.get("sources", []):
        mark = f"{S.green}●{S.reset}" if s["default"] else f"{S.dim}○{S.reset}"
        vol = f"{s['volume']}%" if s["volume"] is not None else "--"
        mut = f" {S.red}[muted]{S.reset}" if s["muted"] else ""
        lines.append(f"   {mark} [{s['id']:>3}] {S.magenta}{vol:>4}{S.reset}{mut} · {s['description']}")

    streams = snap.get("streams", [])
    lines.append("")
    lines.append(f" {S.bold}{S.magenta}app streams ({len(streams)}){S.reset}")
    if not streams:
        lines.append(f"   {S.dim}(no active audio streams){S.reset}")
    else:
        for st in streams:
            vol = f"{st['volume']}%" if st["volume"] is not None else "--"
            mut = f" {S.red}[muted]{S.reset}" if st["muted"] else ""
            route = st.get("routed_to") or "default"
            tag = "in " if st["direction"] == "capture" else "out"
            lines.append(f"   • [{st['id']:>3}] {tag} {st['app']} {S.cyan}{vol}{S.reset}{mut} -> {S.dim}{route}{S.reset}")

    print("\n".join(render_box(lines, width=w, title=f"{S.cyan}{S.bold}󰕾 pipewire audio router{S.reset}", border_color=S.cyan)))


def _handle_audio_cli(args: List[str], as_json: bool = False) -> bool:
    sub = args[0].lower() if args else "status"
    rest = args[1:] if len(args) > 1 else []
    _max_ratio_cache: Optional[float] = None

    def _get_max_ratio() -> float:
        nonlocal _max_ratio_cache
        if _max_ratio_cache is None:
            _max_ratio_cache = _read_max_volume_ratio()
        return _max_ratio_cache

    def _require_snap(include_volumes: bool = True) -> Optional[dict]:
        s = _pw_audio_snapshot(include_volumes=include_volumes)
        if s is None:
            print(f"{S.red}󰅚 pw-dump failed or pipewire unavailable.{S.reset}", file=sys.stderr)
        return s

    if sub in ("up", "+"):
        step = _parse_vol_step(rest[0] if rest else None)
        if step is None:
            print(f"{S.red}error:{S.reset} expected numeric step like 5 or 2.5, got '{rest[0]}'", file=sys.stderr)
            return False
        max_ratio = _get_max_ratio()
        ok, err = _run_wpctl(["set-volume", "-l", f"{max_ratio:.2f}", "@DEFAULT_AUDIO_SINK@", f"{step}%+"])
        if ok:
            _run_wpctl(["set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
            pct, mut = _wpctl_volume_info("@DEFAULT_AUDIO_SINK@")
            if as_json:
                print(json.dumps({"ok": True, "volume": pct, "muted": mut}))
            else:
                print(f"{S.green}󰕾 output volume -> {pct}%{S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub in ("down", "-"):
        step = _parse_vol_step(rest[0] if rest else None)
        if step is None:
            print(f"{S.red}error:{S.reset} expected numeric step like 5 or 2.5, got '{rest[0]}'", file=sys.stderr)
            return False
        ok, err = _run_wpctl(["set-volume", "@DEFAULT_AUDIO_SINK@", f"{step}%-"])
        if ok:
            pct, mut = _wpctl_volume_info("@DEFAULT_AUDIO_SINK@")
            if as_json:
                print(json.dumps({"ok": True, "volume": pct, "muted": mut}))
            else:
                print(f"{S.green}󰕾 output volume -> {pct}%{S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub in ("mute", "unmute"):
        mode_arg = "toggle" if sub == "mute" and not rest else ("0" if sub == "unmute" else rest[0].lower())
        wp_arg = {"on": "1", "1": "1", "true": "1", "off": "0", "0": "0", "false": "0"}.get(mode_arg, "toggle")
        ok, err = _run_wpctl(["set-mute", "@DEFAULT_AUDIO_SINK@", wp_arg])
        if ok:
            pct, mut = _wpctl_volume_info("@DEFAULT_AUDIO_SINK@")
            if as_json:
                print(json.dumps({"ok": True, "volume": pct, "muted": mut}))
            else:
                print(f"{S.green}󰕾 output {'muted' if mut else f'unmuted ({pct}%)'}{S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub == "set" and rest:
        val_tok = rest[0]
    elif re.fullmatch(r"\d+%?", sub):
        val_tok = sub
    else:
        val_tok = ""

    if val_tok:
        if not re.fullmatch(r"\d+%?", val_tok):
            print(f"{S.red}error:{S.reset} expected percentage like 50 or 50%, got '{val_tok}'", file=sys.stderr)
            return False
        max_ratio = _get_max_ratio()
        pct_num = max(0, min(int(round(max_ratio * 100)), int(val_tok.rstrip("%"))))
        ok, err = _run_wpctl(["set-volume", "-l", f"{max_ratio:.2f}", "@DEFAULT_AUDIO_SINK@", f"{pct_num}%"])
        if ok:
            if pct_num > 0:
                _run_wpctl(["set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
            if as_json:
                print(json.dumps({"ok": True, "volume": pct_num}))
            else:
                print(f"{S.green}󰕾 output volume -> {pct_num}%{S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub in ("mic", "input"):
        m_sub = rest[0].lower() if rest else "status"
        if m_sub in ("mute", "unmute", "toggle"):
            wp_arg = "0" if m_sub == "unmute" else ("toggle" if m_sub == "toggle" or len(rest) < 2 else ({"on": "1", "off": "0"}.get(rest[1].lower(), "toggle")))
            if m_sub == "mute" and len(rest) >= 2 and rest[1].lower() in ("off", "0", "false"):
                wp_arg = "0"
            elif m_sub == "mute" and len(rest) >= 2 and rest[1].lower() in ("on", "1", "true"):
                wp_arg = "1"
            ok, err = _run_wpctl(["set-mute", "@DEFAULT_AUDIO_SOURCE@", wp_arg])
            if ok:
                pct, mut = _wpctl_volume_info("@DEFAULT_AUDIO_SOURCE@")
                if as_json:
                    print(json.dumps({"ok": True, "volume": pct, "muted": mut}))
                else:
                    print(f"{S.green}󰍬 mic {'muted' if mut else f'active ({pct}%)'}{S.reset}")
                return True
            print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
            return False
        if m_sub in ("up", "down") or re.fullmatch(r"\d+%?", m_sub):
            if m_sub in ("up", "down"):
                step = _parse_vol_step(rest[1] if len(rest) > 1 else None)
                if step is None:
                    print(f"{S.red}error:{S.reset} expected numeric step like 5 or 2.5, got '{rest[1]}'", file=sys.stderr)
                    return False
                arg = f"{step}%{'+' if m_sub == 'up' else '-'}"
            else:
                arg = f"{max(0, min(150, int(m_sub.rstrip('%'))))}%"
            ok, err = _run_wpctl(["set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SOURCE@", arg])
            if ok:
                pct, mut = _wpctl_volume_info("@DEFAULT_AUDIO_SOURCE@")
                if as_json:
                    print(json.dumps({"ok": True, "volume": pct, "muted": mut}))
                else:
                    print(f"{S.green}󰍬 mic volume -> {pct}%{S.reset}")
                return True
            print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
            return False
        snap = _require_snap(include_volumes=(m_sub == "status"))
        if snap is None:
            return False
        if m_sub == "status":
            dm = snap.get("default_source")
            if as_json:
                print(json.dumps(dm, indent=2))
            elif dm:
                print(f"{S.magenta}󰍬 mic {dm['volume']}%{' [muted]' if dm['muted'] else ''}{S.reset} · {dm['description']} (id={dm['id']})")
            return bool(dm)
        src = _resolve_pw_node(snap["sources"], " ".join(rest))
        if not src:
            print(f"{S.red}󰅚 no input matching '{' '.join(rest)}'{S.reset}", file=sys.stderr)
            return False
        ok, err = _run_wpctl(["set-default", str(src["id"])])
        if ok:
            if as_json:
                print(json.dumps({"ok": True, "default_source": src}))
            else:
                print(f"{S.green}󰍬 default mic -> {src['description']} (id={src['id']}){S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    need_volumes = (
        sub in ("status", "get", "list")
        or (sub in ("sink", "sinks", "out", "output", "outputs", "source", "sources", "inputs") and not rest)
        or (sub in ("app", "apps", "stream", "streams") and (not rest or len(rest) == 1))
    )
    snap = _require_snap(include_volumes=need_volumes)
    if snap is None:
        return False

    if sub in ("status", "get", "list"):
        _print_audio_status(snap, as_json=as_json)
        return True

    if sub in ("sink", "sinks", "out", "output", "outputs"):
        if not rest:
            if as_json:
                print(json.dumps(snap["sinks"], indent=2))
            else:
                for s in snap["sinks"]:
                    mark = "*" if s["default"] else " "
                    print(f" {mark} [{s['id']:>3}] {s['volume']}% · {s['description']}")
            return True
        sink = _resolve_pw_node(snap["sinks"], " ".join(rest))
        if not sink:
            print(f"{S.red}󰅚 no output sink matching '{' '.join(rest)}'{S.reset}", file=sys.stderr)
            return False
        ok, err = _run_wpctl(["set-default", str(sink["id"])])
        if ok:
            if as_json:
                print(json.dumps({"ok": True, "default_sink": sink}))
            else:
                print(f"{S.green}󰕾 default output -> {sink['description']} (id={sink['id']}){S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub in ("source", "sources", "inputs"):
        if not rest:
            if as_json:
                print(json.dumps(snap["sources"], indent=2))
            else:
                for s in snap["sources"]:
                    mark = "*" if s["default"] else " "
                    print(f" {mark} [{s['id']:>3}] {s['volume']}% · {s['description']}")
            return True
        src = _resolve_pw_node(snap["sources"], " ".join(rest))
        if not src:
            print(f"{S.red}󰅚 no input source matching '{' '.join(rest)}'{S.reset}", file=sys.stderr)
            return False
        ok, err = _run_wpctl(["set-default", str(src["id"])])
        if ok:
            if as_json:
                print(json.dumps({"ok": True, "default_source": src}))
            else:
                print(f"{S.green}󰍬 default input -> {src['description']} (id={src['id']}){S.reset}")
            return True
        print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
        return False

    if sub in ("app", "apps", "stream", "streams"):
        if not rest:
            if as_json:
                print(json.dumps(snap["streams"], indent=2))
            elif not snap["streams"]:
                print(f"{S.dim}no active audio streams.{S.reset}")
            else:
                for st in snap["streams"]:
                    mut = " [muted]" if st["muted"] else ""
                    print(f" [{st['id']:>3}] {st['direction']:<8} {st['app']} {st['volume']}%{mut} -> {st.get('routed_to') or 'default'}")
            return True
        st = _resolve_pw_node(snap["streams"], rest[0], key="app")
        if not st:
            print(f"{S.red}󰅚 no stream matching '{rest[0]}'{S.reset}", file=sys.stderr)
            return False
        if len(rest) == 1:
            if as_json:
                print(json.dumps(st, indent=2))
            else:
                print(f"[{st['id']}] {st['app']}: {st['volume']}%{' [muted]' if st['muted'] else ''} -> {st.get('routed_to') or 'default'}")
            return True
        action = rest[1].lower()
        if action in ("mute", "unmute", "toggle"):
            wp_arg = "1" if action == "mute" else ("0" if action == "unmute" else "toggle")
            ok, err = _run_wpctl(["set-mute", str(st["id"]), wp_arg])
            if ok:
                pct, mut = _wpctl_volume_info(str(st["id"]))
                if as_json:
                    print(json.dumps({"ok": True, "id": st["id"], "muted": mut, "volume": pct}))
                else:
                    print(f"{S.green}󰕾 {st['app']} -> {'muted' if mut else f'{pct}%'}{S.reset}")
                return True
            print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
            return False
        if action == "move":
            if len(rest) < 3:
                print(f"{S.red}error:{S.reset} usage: cli vol app <id|name> move <sink_or_source>", file=sys.stderr)
                return False
            pool = snap["sources"] if st["direction"] == "capture" else snap["sinks"]
            target = _resolve_pw_node(pool, " ".join(rest[2:]))
            if not target:
                print(f"{S.red}󰅚 no device matching '{' '.join(rest[2:])}'{S.reset}", file=sys.stderr)
                return False
            if not shutil.which("pw-metadata"):
                print(f"{S.red}󰅚 pw-metadata binary not found on path{S.reset}", file=sys.stderr)
                return False
            r = subprocess.run(
                ["pw-metadata", "-n", "default", str(st["id"]), "target.object", str(target["serial"])],
                capture_output=True, text=True,
            )
            if r.returncode == 0:
                if as_json:
                    print(json.dumps({"ok": True, "stream": st["id"], "target": target}))
                else:
                    print(f"{S.green}󰕾 routed {st['app']} -> {target['description']}{S.reset}")
                return True
            print(f"{S.red}󰅚 {r.stderr.strip() or 'pw-metadata failed'}{S.reset}", file=sys.stderr)
            return False
        if re.fullmatch(r"\d+%?", action):
            max_ratio = _get_max_ratio()
            pct_num = max(0, min(int(round(max_ratio * 100)), int(action.rstrip("%"))))
            ok, err = _run_wpctl(["set-volume", "-l", f"{max_ratio:.2f}", str(st["id"]), f"{pct_num}%"])
            if ok:
                if pct_num > 0:
                    _run_wpctl(["set-mute", str(st["id"]), "0"])
                if as_json:
                    print(json.dumps({"ok": True, "id": st["id"], "volume": pct_num}))
                else:
                    print(f"{S.green}󰕾 {st['app']} volume -> {pct_num}%{S.reset}")
                return True
            print(f"{S.red}󰅚 {err}{S.reset}", file=sys.stderr)
            return False
        print(f"{S.red}error:{S.reset} unknown app action '{action}'. expected <vol%>|mute|unmute|toggle|move <sink>", file=sys.stderr)
        return False

    print(f"{S.red}error:{S.reset} unknown vol subcommand '{sub}'. expected status|up|down|mute|mic|sink|source|app", file=sys.stderr)
    return False
