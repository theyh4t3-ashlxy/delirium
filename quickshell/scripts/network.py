#!/usr/bin/env python3
import contextlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
from typing import Any, Iterator, Optional

from _cli_ui import escape_field as _esc

UUID_RE = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
VIRTUAL_IFACE_PREFIXES = ("lo", "docker", "veth", "virbr", "br-", "cni", "podman", "tailscale", "wg")


_ANSI_ESCAPE_RE = re.compile(r"\x1b(?:\][^\x07\x1b]*(?:\x07|\x1b\\)|\[[0-?]*[ -/]*[@-~]|[@-Z\\-_])")


def _sanitize_display(text: str) -> str:
    cleaned = _ANSI_ESCAPE_RE.sub("", text or "")
    out: list[str] = []
    for ch in cleaned:
        code = ord(ch)
        if ch in ("\n", "\t"):
            out.append(" ")
        elif code < 32 or code == 127 or (0x80 <= code <= 0x9F):
            continue
        else:
            out.append(ch)
    return "".join(out)


def _split_nmcli_terse(line: str) -> list[str]:
    # proper state-machine split because regex lookbehind chokes on escaped backslashes like foo\\:bar
    fields: list[str] = []
    buf: list[str] = []
    escaped = False
    for ch in line:
        if escaped:
            buf.append(ch)
            escaped = False
        elif ch == "\\":
            escaped = True
        elif ch == ":":
            fields.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    if escaped:
        buf.append("\\")
    fields.append("".join(buf))
    return fields


def _clean_nm(val: str) -> str:
    v = (val or "").strip()
    return "" if v in ("", "--") else v


def _run(cmd: list[str], timeout: int = 8) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except FileNotFoundError:
        return 127, "", f"{cmd[0]} not found in PATH"
    except subprocess.TimeoutExpired:
        return 124, "", f"{cmd[0]} timed out after {timeout}s"
    except Exception as exc:
        return 1, "", str(exc)


def _con_selector(target: str) -> list[str]:
    # always pass explicit uuid/id so profile names starting with '-' never look like flags
    return ["uuid", target] if UUID_RE.match(target) else ["id", target]


# pure-python qr encoder (byte mode, versions 1..9, ecc-l, up to 230 bytes)
_EXP: list[int] = []
_LOG: list[int] = []


def _ensure_gf_tables() -> None:
    if _EXP:
        return
    exp = [0] * 512
    log = [0] * 256
    x = 1
    for i in range(255):
        exp[i] = x
        log[x] = i
        x <<= 1
        if x & 0x100:
            x ^= 0x11D
    for i in range(255, 512):
        exp[i] = exp[i - 255]
    _EXP.extend(exp)
    _LOG.extend(log)


def _gf_mul(a: int, b: int) -> int:
    return 0 if (a == 0 or b == 0) else _EXP[_LOG[a] + _LOG[b]]


def _rs_encode(data: list[int], ec_len: int) -> list[int]:
    gen = [1]
    for i in range(ec_len):
        nxt = [0] * (len(gen) + 1)
        g = _EXP[i]
        for j, c in enumerate(gen):
            nxt[j] ^= c
            nxt[j + 1] ^= _gf_mul(c, g)
        gen = nxt
    buf = data + [0] * ec_len
    for i in range(len(data)):
        coef = buf[i]
        if coef != 0:
            for j in range(1, len(gen)):
                buf[i + j] ^= _gf_mul(gen[j], coef)
    return buf[len(data):]


# v1..v9 level-l specs: (size, total_data_codewords, ec_per_block, blocks, align_coords)
_QR_SPECS = {
    1: (21, 19, 7, 1, []),
    2: (25, 34, 10, 1, [6, 18]),
    3: (29, 55, 15, 1, [6, 22]),
    4: (33, 80, 20, 1, [6, 26]),
    5: (37, 108, 26, 1, [6, 30]),
    6: (41, 136, 18, 2, [6, 34]),
    7: (45, 156, 20, 2, [6, 22, 38]),
    8: (49, 194, 24, 2, [6, 24, 42]),
    9: (53, 232, 30, 2, [6, 26, 46]),
}


def _qr_version_bits(ver: int) -> int:
    # 18-bit bch(18,6) version info required for v7+
    rem = ver << 12
    gen = 0b1111100100101
    for b in range(17, 11, -1):
        if (rem >> b) & 1:
            rem ^= gen << (b - 12)
    return (ver << 12) | rem


def generate_qr_matrix(text: str) -> list[str]:
    _ensure_gf_tables()
    payload = text.encode("utf-8")
    ver = next((v for v, (_, cap, _, _, _) in _QR_SPECS.items() if len(payload) + 2 <= cap), None)
    if ver is None:
        # slice on a clean utf-8 boundary if someone feeds a novel into the qr generator
        max_len = _QR_SPECS[9][1] - 2
        payload = payload[:max_len].decode("utf-8", errors="ignore").encode("utf-8")
        ver = 9

    size, data_cap, ec_len, blocks, align = _QR_SPECS[ver]
    n = len(payload)

    bits: list[int] = []

    def push_bits(val: int, width: int) -> None:
        for b in range(width - 1, -1, -1):
            bits.append((val >> b) & 1)

    push_bits(0b0100, 4)
    push_bits(n, 8)
    for byte in payload:
        push_bits(byte, 8)
    push_bits(0, min(4, data_cap * 8 - len(bits)))
    while len(bits) % 8:
        bits.append(0)

    codewords = [sum(bits[i * 8 + b] << (7 - b) for b in range(8)) for i in range(len(bits) // 8)]
    pad_bytes = (0xEC, 0x11)
    pad_start = len(codewords)
    while len(codewords) < data_cap:
        codewords.append(pad_bytes[(len(codewords) - pad_start) % 2])

    blk_size = len(codewords) // blocks
    data_blocks = [codewords[i * blk_size : (i + 1) * blk_size] for i in range(blocks)]
    ec_blocks = [_rs_encode(db, ec_len) for db in data_blocks]
    stream = [db[i] for i in range(blk_size) for db in data_blocks] + [eb[i] for i in range(ec_len) for eb in ec_blocks]

    mat = [[-1] * size for _ in range(size)]
    func = [[False] * size for _ in range(size)]

    def set_fn(r: int, c: int, val: int) -> None:
        if 0 <= r < size and 0 <= c < size:
            mat[r][c] = val
            func[r][c] = True

    for r0, c0 in ((0, 0), (0, size - 7), (size - 7, 0)):
        for dr in range(-1, 8):
            for dc in range(-1, 8):
                r, c = r0 + dr, c0 + dc
                if 0 <= r < size and 0 <= c < size:
                    dark = not (dr in (-1, 7) or dc in (-1, 7)) and (
                        dr in (0, 6) or dc in (0, 6) or (2 <= dr <= 4 and 2 <= dc <= 4)
                    )
                    set_fn(r, c, 1 if dark else 0)

    for ar in align:
        for ac in align:
            if func[ar][ac]:
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    set_fn(ar + dr, ac + dc, 1 if (max(abs(dr), abs(dc)) == 2 or (dr == 0 and dc == 0)) else 0)

    for i in range(8, size - 8):
        v = 1 if i % 2 == 0 else 0
        if not func[6][i]:
            set_fn(6, i, v)
        if not func[i][6]:
            set_fn(i, 6, v)

    for i in range(9):
        if i != 6:
            set_fn(8, i, 0)
            set_fn(i, 8, 0)
    for i in range(size - 8, size):
        set_fn(8, i, 0)
        set_fn(i, 8, 0)
    set_fn(size - 8, 8, 1)

    if ver >= 7:
        vb = _qr_version_bits(ver)
        for i in range(18):
            bit = (vb >> i) & 1
            r, c = i // 3, size - 11 + (i % 3)
            set_fn(r, c, bit)
            set_fn(c, r, bit)

    bit_stream = [(cw >> b) & 1 for cw in stream for b in range(7, -1, -1)]
    idx, up, col = 0, True, size - 1
    while col > 0:
        if col == 6:
            col -= 1
        for r in (range(size - 1, -1, -1) if up else range(size)):
            for c in (col, col - 1):
                if not func[r][c]:
                    mat[r][c] = bit_stream[idx] if idx < len(bit_stream) else 0
                    idx += 1
        col -= 2
        up = not up

    masks = (
        lambda r, c: (r + c) % 2 == 0,
        lambda r, c: r % 2 == 0,
        lambda r, c: c % 3 == 0,
        lambda r, c: (r + c) % 3 == 0,
        lambda r, c: ((r // 2) + (c // 3)) % 2 == 0,
        lambda r, c: ((r * c) % 2) + ((r * c) % 3) == 0,
        lambda r, c: (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
        lambda r, c: (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    )
    coords1 = [
        (8, 0), (8, 1), (8, 2), (8, 3), (8, 4), (8, 5), (8, 7), (8, 8),
        (7, 8), (5, 8), (4, 8), (3, 8), (2, 8), (1, 8), (0, 8),
    ]

    def apply_format(grid: list[list[int]], mask: int) -> None:
        # format bits for ecc-l (01) + 3-bit mask, bch(15,5) ^ 0x5412
        fmt = (0b01 << 3) | mask
        rem = fmt << 10
        gen = 0b10100110111
        for b in range(14, 9, -1):
            if (rem >> b) & 1:
                rem ^= gen << (b - 10)
        code = ((fmt << 10) | rem) ^ 0x5412
        for i in range(15):
            bit = (code >> (14 - i)) & 1
            r1, c1 = coords1[i]
            grid[r1][c1] = bit
            if i < 7:
                grid[size - 1 - i][8] = bit
            else:
                grid[8][size - 15 + i] = bit

    _P3_A = [1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]
    _P3_B = [0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1]
    best_grid: list[list[int]] = []
    best_pen = 10**9
    for m, mfn in enumerate(masks):
        g = [[mat[r][c] ^ (1 if (not func[r][c] and mfn(r, c)) else 0) for c in range(size)] for r in range(size)]
        apply_format(g, m)

        pen = 0
        # Rule 1: runs of 5+ same-color modules
        for r in range(size):
            run = 1
            for c in range(1, size):
                if g[r][c] == g[r][c - 1]:
                    run += 1
                    pen += 3 if run == 5 else (1 if run > 5 else 0)
                else:
                    run = 1
        for c in range(size):
            run = 1
            for r in range(1, size):
                if g[r][c] == g[r - 1][c]:
                    run += 1
                    pen += 3 if run == 5 else (1 if run > 5 else 0)
                else:
                    run = 1
        # Rule 2: 2x2 same-color blocks
        for r in range(size - 1):
            for c in range(size - 1):
                if g[r][c] == g[r][c + 1] == g[r + 1][c] == g[r + 1][c + 1]:
                    pen += 3
        # Rule 3: 1:1:3:1:1 finder-like patterns with 4-module quiet border
        for r in range(size):
            row = g[r]
            for c in range(size - 10):
                seg = row[c : c + 11]
                if seg == _P3_A or seg == _P3_B:
                    pen += 40
        for c in range(size):
            for r in range(size - 10):
                seg = [g[r + k][c] for k in range(11)]
                if seg == _P3_A or seg == _P3_B:
                    pen += 40
        # Rule 4: dark/light balance deviation from 50%
        dark = sum(sum(row) for row in g)
        pen += (abs((dark * 100) // (size * size) - 50) // 5) * 10
        if pen < best_pen:
            best_pen, best_grid = pen, g

    return ["".join("1" if cell else "0" for cell in row) for row in best_grid]


def _wifi_qr_payload(ssid: str, password: str, sec: str = "WPA", hidden: bool = False) -> str:
    def qesc(s: str) -> str:
        return (
            s.replace("\\", "\\\\")
            .replace(";", "\\;")
            .replace(",", "\\,")
            .replace(":", "\\:")
            .replace('"', '\\"')
        )
    h_part = "H:true;" if hidden else ""
    if sec == "nopass" or not password:
        return f"WIFI:T:nopass;S:{qesc(ssid)};{h_part};"
    return f"WIFI:T:{sec};S:{qesc(ssid)};P:{qesc(password)};{h_part};"


def _read_net_stats(iface: str) -> tuple[int, int]:
    if not iface or "/" in iface:
        return 0, 0
    base = Path("/sys/class/net") / iface / "statistics"
    try:
        rx = int((base / "rx_bytes").read_text(encoding="utf-8").strip())
        tx = int((base / "tx_bytes").read_text(encoding="utf-8").strip())
        return rx, tx
    except Exception:
        return 0, 0


def _read_link_speed(iface: str) -> Optional[int]:
    if not iface or "/" in iface:
        return None
    try:
        speed = int((Path("/sys/class/net") / iface / "speed").read_text(encoding="utf-8").strip())
        return speed if speed > 0 else None
    except Exception:
        return None


def _parse_wifi_modes(out: str) -> dict[str, str]:
    modes: dict[str, str] = {}
    if not out:
        return modes
    cur_uuid = ""
    for line in out.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) < 2:
            continue
        key, val = cols[0], cols[1].strip()
        if key == "connection.uuid":
            cur_uuid = val
        elif key == "802-11-wireless.mode" and cur_uuid:
            modes[cur_uuid] = val
    return modes


def _parse_active_wifi_link(out: str) -> tuple[Optional[int], str]:
    for line in out.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) >= 3 and cols[0].strip() == "*":
            try:
                sig = int(cols[1].strip())
            except ValueError:
                sig = None
            freq_m = re.search(r"(\d+)", cols[2])
            band = ""
            if freq_m:
                mhz = int(freq_m.group(1))
                band = "6 GHz" if mhz >= 5900 else ("5 GHz" if mhz >= 4900 else "2.4 GHz")
            return sig, band
    return None, ""


def _collect_status_dict(include_extra: bool = True) -> dict[str, Any]:
    def _spawn(cmd: list[str]) -> Optional[subprocess.Popen]:
        try:
            return subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        except FileNotFoundError:
            return None

    def _finish(proc: Optional[subprocess.Popen], timeout: int = 8) -> tuple[int, str, str]:
        if proc is None:
            return 127, "", "nmcli not found"
        try:
            out, err = proc.communicate(timeout=timeout)
            return proc.returncode, out or "", err or ""
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.communicate()
            return 124, "", "command timed out"

    p_devs = _spawn(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev", "status"])
    p_cons = _spawn(["nmcli", "-t", "-f", "NAME,UUID,TYPE,DEVICE,ACTIVE", "con", "show"])
    rc, devs_raw, err = _finish(p_devs)
    if rc == 127:
        if p_cons is not None:
            p_cons.kill()
            p_cons.communicate()
        return {
            "error": err, "iface": "", "wifi_iface": "", "active_con": "", "active_type": "",
            "ip4": "", "ip6": "", "gateway": "", "dns": "", "rx_bytes": 0, "tx_bytes": 0,
            "hotspot_active": False, "hotspot_name": "", "vpns": [], "saved_wifi": [],
            "wifi_signal": None, "wifi_band": "", "link_speed": None, "wifi_enabled": True,
        }

    # rank uplinks cleanly: ethernet > wifi > cellular/bridge/bt, ignoring virtual container noise
    prio = {"ethernet": 3, "wifi": 2, "gsm": 1, "bt": 1, "bridge": 1, "vlan": 1, "bond": 1}
    active_iface = active_con = active_type = wifi_iface = ""
    best_prio = -1

    for line in devs_raw.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) < 4:
            continue
        dev, typ, state, con = cols[0], cols[1], cols[2], _clean_nm(cols[3])
        if typ == "wifi":
            if not wifi_iface or state not in ("unmanaged", "unavailable"):
                wifi_iface = dev
        if state.startswith("connected") and typ in prio and not dev.startswith(VIRTUAL_IFACE_PREFIXES):
            if prio[typ] > best_prio:
                best_prio = prio[typ]
                active_iface, active_type, active_con = dev, typ, con

    p_show = (
        _spawn(["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS", "dev", "show", active_iface])
        if active_iface
        else None
    )
    p_wifi_list = (
        _spawn(["nmcli", "-t", "-f", "IN-USE,SIGNAL,FREQ", "dev", "wifi", "list", "ifname", wifi_iface, "--rescan", "no"])
        if (include_extra and active_type == "wifi" and wifi_iface)
        else None
    )
    p_radio = _spawn(["nmcli", "radio", "wifi"]) if include_extra else None

    _, cons_raw, _ = _finish(p_cons)
    vpns: list[dict[str, Any]] = []
    wifi_entries: list[dict[str, Any]] = []
    for line in cons_raw.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) < 5:
            continue
        name, uuid, ctype, _, active = cols[0], cols[1], cols[2], cols[3], cols[4]
        is_act = active.lower() == "yes"
        if ctype in ("vpn", "wireguard", "tun") or "vpn" in ctype.lower():
            vpns.append({"name": name, "uuid": uuid, "type": ctype, "active": is_act})
        elif ctype == "802-11-wireless":
            wifi_entries.append({"name": name, "uuid": uuid, "active": is_act})

    wifi_uuids = [w["uuid"] for w in wifi_entries]
    p_modes = (
        _spawn(["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.mode", "con", "show", *wifi_uuids])
        if wifi_uuids
        else None
    )

    ip4 = ip6 = gw = dns = ""
    if p_show is not None:
        _, show_out, _ = _finish(p_show)
        dns_list: list[str] = []
        for line in show_out.splitlines():
            cols = _split_nmcli_terse(line)
            if len(cols) < 2:
                continue
            key, val = cols[0], _clean_nm(":".join(cols[1:]))
            if not val:
                continue
            if key.startswith("IP4.ADDRESS") and not ip4:
                ip4 = val
            elif key.startswith("IP4.GATEWAY") and not gw:
                gw = val
            elif key.startswith("IP4.DNS") and val not in dns_list:
                dns_list.append(val)
            elif key.startswith("IP6.ADDRESS") and not ip6 and not val.lower().startswith("fe80:"):
                ip6 = val
        dns = ", ".join(dns_list[:2])

    rx_b, tx_b = _read_net_stats(active_iface or wifi_iface)
    modes: dict[str, str] = {}
    if p_modes is not None:
        rc_m, modes_out, _ = _finish(p_modes, timeout=5)
        if rc_m == 0:
            modes = _parse_wifi_modes(modes_out)

    saved_wifi: list[dict[str, Any]] = []
    hotspot_active = False
    hotspot_name = ""

    for w in wifi_entries:
        mode = modes.get(w["uuid"], "")
        if not mode and w["active"]:
            _, m_out, _ = _run(["nmcli", "-g", "802-11-wireless.mode", "con", "show", "uuid", w["uuid"]], timeout=2)
            mode = m_out.strip()
        if mode == "ap":
            if w["active"]:
                hotspot_active = True
                hotspot_name = w["name"]
        else:
            saved_wifi.append(w)

    wifi_sig, wifi_band = (None, "")
    if p_wifi_list is not None:
        rc_wl, out_wl, _ = _finish(p_wifi_list, timeout=3)
        if rc_wl == 0:
            wifi_sig, wifi_band = _parse_active_wifi_link(out_wl)

    link_speed = _read_link_speed(active_iface) if (include_extra and active_type == "ethernet") else None
    wifi_enabled = True
    if p_radio is not None:
        _, radio_out, _ = _finish(p_radio, timeout=2)
        wifi_enabled = radio_out.strip().lower() != "disabled"

    return {
        "iface": active_iface or wifi_iface,
        "wifi_iface": wifi_iface,
        "active_con": active_con,
        "active_type": active_type,
        "ip4": ip4,
        "ip6": ip6,
        "gateway": gw,
        "dns": dns,
        "rx_bytes": rx_b,
        "tx_bytes": tx_b,
        "hotspot_active": hotspot_active,
        "hotspot_name": hotspot_name,
        "vpns": vpns,
        "saved_wifi": saved_wifi,
        "wifi_signal": wifi_sig,
        "wifi_band": wifi_band,
        "link_speed": link_speed,
        "wifi_enabled": wifi_enabled,
    }


def cmd_status() -> None:
    d = _collect_status_dict(include_extra=False)
    print(f"iface={_esc(d['iface'])}")
    print(f"wifi_iface={_esc(d['wifi_iface'])}")
    print(f"active_con={_esc(d['active_con'])}")
    print(f"active_type={_esc(d['active_type'])}")
    print(f"ip4={_esc(d['ip4'])}")
    print(f"gateway={_esc(d['gateway'])}")
    print(f"dns={_esc(d['dns'])}")
    print(f"rx_bytes={d['rx_bytes']}")
    print(f"tx_bytes={d['tx_bytes']}")
    print(f"hotspot_active={'true' if d['hotspot_active'] else 'false'}")
    print(f"hotspot_name={_esc(d['hotspot_name'])}")
    print(f"vpn_count={len(d['vpns'])}")
    for i, v in enumerate(d["vpns"]):
        print(f"vpn.{i}.name={_esc(v['name'])}")
        print(f"vpn.{i}.uuid={_esc(v['uuid'])}")
        print(f"vpn.{i}.type={_esc(v['type'])}")
        print(f"vpn.{i}.active={'true' if v['active'] else 'false'}")
    print(f"saved_count={len(d['saved_wifi'])}")
    for i, s in enumerate(d["saved_wifi"]):
        print(f"saved.{i}.name={_esc(s['name'])}")
        print(f"saved.{i}.uuid={_esc(s['uuid'])}")
        print(f"saved.{i}.active={'true' if s['active'] else 'false'}")


def _inspect_wifi_profile(selector: list[str]) -> dict[str, Any]:
    fields = (
        "802-11-wireless.ssid,"
        "802-11-wireless.hidden,"
        "802-11-wireless-security.key-mgmt,"
        "802-11-wireless-security.psk,"
        "802-11-wireless-security.wep-key0"
    )
    rc, out, _ = _run(["nmcli", "-s", "-t", "-f", fields, "con", "show", *selector], timeout=4)
    info: dict[str, Any] = {"ok": rc == 0, "ssid": "", "hidden": False, "key_mgmt": "", "psk": "", "wep": ""}
    if rc != 0:
        return info
    for line in out.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) < 2:
            continue
        k = cols[0]
        raw_v = ":".join(cols[1:])
        if k == "802-11-wireless.ssid":
            info["ssid"] = raw_v
        elif k == "802-11-wireless.hidden":
            info["hidden"] = _clean_nm(raw_v).lower() in ("yes", "true", "1")
        elif k == "802-11-wireless-security.key-mgmt":
            info["key_mgmt"] = _clean_nm(raw_v).lower()
        elif k == "802-11-wireless-security.psk":
            info["psk"] = raw_v
        elif k == "802-11-wireless-security.wep-key0":
            info["wep"] = raw_v
    return info


def _resolve_wifi_creds(ssid: str = "", password: str = "") -> dict[str, Any]:
    target_ssid = ssid
    target_pass = password
    sec = "WPA" if password else "nopass"
    hidden = False

    if not target_ssid:
        rc, out, err = _run(["nmcli", "-t", "-f", "NAME,UUID,TYPE,ACTIVE", "con", "show", "--active"])
        if rc == 127:
            return {"ok": False, "error": err}
        for line in out.splitlines():
            cols = _split_nmcli_terse(line)
            if len(cols) >= 4 and cols[2] == "802-11-wireless" and cols[3].lower() == "yes":
                con_name, con_uuid = cols[0], cols[1]
                info = _inspect_wifi_profile(["uuid", con_uuid])
                target_ssid = info["ssid"] or con_name
                hidden = info["hidden"]
                km = info["key_mgmt"]
                if km in ("wpa-eap", "wpa-eap-suite-b-192"):
                    return {"ok": False, "error": f"'{target_ssid}' uses 802.1x enterprise auth and can't be shared as a simple qr"}
                if km in ("wpa-psk", "sae"):
                    if not info["psk"]:
                        return {"ok": False, "error": f"couldn't read password for '{target_ssid}' (check keyring/polkit or pass it manually)"}
                    target_pass, sec = info["psk"], "WPA"
                elif info["wep"]:
                    target_pass, sec = info["wep"], "WEP"
                else:
                    target_pass, sec = "", "nopass"
                break
    elif not target_pass:
        info = _inspect_wifi_profile(_con_selector(target_ssid))
        if not info["ok"]:
            # Fall back to matching 802-11-wireless.ssid without -s; reveal secrets only for the matched UUID
            rc_c, out_c, _ = _run(["nmcli", "-t", "-f", "UUID,TYPE", "con", "show"], timeout=4)
            if rc_c == 0 and out_c:
                wifi_uuids = [
                    cols[0]
                    for line in out_c.splitlines()
                    for cols in (_split_nmcli_terse(line),)
                    if len(cols) >= 2 and cols[1] == "802-11-wireless" and UUID_RE.match(cols[0])
                ]
                if wifi_uuids:
                    rc_s, out_s, _ = _run(
                        ["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.ssid", "con", "show", *wifi_uuids],
                        timeout=4,
                    )
                    if rc_s == 0 and out_s:
                        cur_uuid = ""
                        matched_uuid = ""
                        for raw in out_s.splitlines():
                            cols = _split_nmcli_terse(raw)
                            if len(cols) < 2:
                                continue
                            k, v = cols[0], ":".join(cols[1:])
                            if k == "connection.uuid":
                                cur_uuid = v.strip()
                            elif k == "802-11-wireless.ssid" and cur_uuid and v == target_ssid:
                                matched_uuid = cur_uuid
                                break
                        if matched_uuid:
                            cand = _inspect_wifi_profile(["uuid", matched_uuid])
                            if cand["ok"]:
                                info = cand
        if info["ok"]:
            target_ssid = info["ssid"] or target_ssid
            hidden = info["hidden"]
            km = info["key_mgmt"]
            if km in ("wpa-eap", "wpa-eap-suite-b-192"):
                return {"ok": False, "error": f"'{target_ssid}' uses 802.1x enterprise auth and can't be shared as a simple qr"}
            if km in ("wpa-psk", "sae"):
                if not info["psk"]:
                    return {"ok": False, "error": f"couldn't read password for '{target_ssid}' (check keyring/polkit or pass it manually)"}
                target_pass, sec = info["psk"], "WPA"
            elif info["wep"]:
                target_pass, sec = info["wep"], "WEP"
            else:
                target_pass, sec = "", "nopass"
        else:
            return {"ok": False, "error": f"saved wi-fi profile '{target_ssid}' not found"}

    if not target_ssid:
        return {"ok": False, "error": "no active wi-fi ssid found"}

    return {"ok": True, "ssid": target_ssid, "password": target_pass, "sec": sec, "hidden": hidden}


def cmd_qr(ssid: str = "", password: str = "") -> None:
    res = _resolve_wifi_creds(ssid, password)
    if not res["ok"]:
        print("ok=false")
        print(f"error={_esc(res['error'])}")
        return
    payload = _wifi_qr_payload(res["ssid"], res["password"], sec=res["sec"], hidden=res["hidden"])
    rows = generate_qr_matrix(payload)
    print("ok=true")
    print(f"ssid={_esc(res['ssid'])}")
    print(f"password={_esc(res['password'])}")
    print(f"size={len(rows)}")
    print(f"rows={'|'.join(rows)}")


_HOTSPOT_PROFILE_NAME = "quickshell-hotspot"
_CREATED_UUID_RE = re.compile(r"\(([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\)")


@contextlib.contextmanager
def _nm_passwd_file(psk: str, prefix: str = "nm-psk-") -> Iterator[str]:
    rt_dir = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if rt_dir and os.path.isdir(rt_dir) and not os.path.islink(rt_dir) and os.access(rt_dir, os.W_OK | os.X_OK):
        tmp_dir = rt_dir
    else:
        fb_dir = Path.home() / ".local" / "state" / "quickshell" / "runtime"
        fb_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
        if fb_dir.is_symlink():
            raise OSError(f"refusing symlinked runtime directory: {fb_dir}")
        os.chmod(fb_dir, 0o700)
        tmp_dir = str(fb_dir)
    fd, path = tempfile.mkstemp(prefix=prefix, dir=tmp_dir)
    try:
        with os.fdopen(fd, "wb") as fh:
            os.fchmod(fh.fileno(), 0o600)
            fh.write(f"802-11-wireless-security.psk:{psk}\n".encode("utf-8"))
        yield path
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def _parse_created_con_uuid(out: str) -> str:
    m = _CREATED_UUID_RE.search(out or "")
    return m.group(1) if m else ""


def _find_hotspot_profile_uuid(ssid: str) -> str:
    rc, out, _ = _run(["nmcli", "-t", "-f", "NAME,UUID,TYPE", "con", "show"], timeout=4)
    if rc != 0 or not out:
        return ""
    candidates: list[tuple[str, str]] = []
    for line in out.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) >= 3 and cols[2] == "802-11-wireless" and cols[0] in (ssid, _HOTSPOT_PROFILE_NAME):
            candidates.append((cols[0], cols[1]))
    if not candidates:
        return ""
    uuids = [u for _, u in candidates]
    rc_m, modes_out, _ = _run(
        ["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.mode", "con", "show", *uuids],
        timeout=4,
    )
    if rc_m != 0 or not modes_out:
        return ""
    modes = _parse_wifi_modes(modes_out)
    # only reuse existing AP profiles so we never clobber a saved client wi-fi profile with the same name
    for preferred_name in (ssid, _HOTSPOT_PROFILE_NAME):
        for name, u in candidates:
            if name == preferred_name and modes.get(u) == "ap":
                return u
    return ""


def _find_infra_profile_uuid(ssid: str) -> str:
    rc, out, _ = _run(["nmcli", "-t", "-f", "NAME,UUID,TYPE", "con", "show"], timeout=4)
    if rc != 0 or not out:
        return ""
    candidates: list[tuple[str, str]] = []
    for line in out.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) >= 3 and cols[2] == "802-11-wireless":
            candidates.append((cols[0], cols[1]))
    if not candidates:
        return ""
    uuids = [u for _, u in candidates]
    rc_m, modes_out, _ = _run(
        ["nmcli", "-t", "-f", "connection.uuid,802-11-wireless.mode,802-11-wireless.ssid", "con", "show", *uuids],
        timeout=4,
    )
    if rc_m == 0 and modes_out:
        # parse colon-escaped terse rows directly (uuid, mode, ssid)
        by_uuid_exact = ""
        by_name = ""
        cur_uuid = ""
        cur_mode = ""
        cur_ssid = ""
        for raw in modes_out.splitlines() + [""]:
            if not raw.strip():
                if cur_uuid and cur_mode != "ap" and cur_ssid == ssid and not by_uuid_exact:
                    by_uuid_exact = cur_uuid
                cur_uuid = cur_mode = cur_ssid = ""
                continue
            cols = _split_nmcli_terse(raw)
            if len(cols) < 2:
                continue
            k, v = cols[0], ":".join(cols[1:])
            if k == "connection.uuid":
                if cur_uuid and cur_mode != "ap" and cur_ssid == ssid and not by_uuid_exact:
                    by_uuid_exact = cur_uuid
                cur_uuid = v.strip()
                cur_mode = cur_ssid = ""
            elif k == "802-11-wireless.mode":
                cur_mode = v.strip()
            elif k == "802-11-wireless.ssid":
                cur_ssid = v
        if by_uuid_exact:
            return by_uuid_exact
        modes = _parse_wifi_modes(modes_out)
        for name, u in candidates:
            if name == ssid and modes.get(u) != "ap":
                by_name = u
                break
        if by_name:
            return by_name
    return ""


def _do_connect(ssid: str, password: str = "") -> dict[str, Any]:
    if not ssid:
        return {"ok": False, "ssid": "", "error": "ssid is required"}
    if len(ssid.encode("utf-8")) > 32:
        return {"ok": False, "ssid": ssid, "error": "ssid must be 32 bytes or shorter"}
    if any(ch in ssid for ch in ("\n", "\r", "\0")):
        return {"ok": False, "ssid": ssid, "error": "ssid must not contain control characters"}
    if any(ch in password for ch in ("\n", "\r", "\0")):
        return {"ok": False, "ssid": ssid, "error": "password must not contain control characters"}

    rc, devs_raw, err = _run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "dev", "status"], timeout=4)
    if rc == 127:
        return {"ok": False, "ssid": ssid, "error": err}
    wifi_dev = ""
    for line in devs_raw.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) >= 3 and cols[1] == "wifi":
            if not wifi_dev or cols[2] not in ("unmanaged", "unavailable"):
                wifi_dev = cols[0]
    if not wifi_dev:
        return {"ok": False, "ssid": ssid, "error": "no wi-fi adapter found"}

    _, radio_out, _ = _run(["nmcli", "radio", "wifi"], timeout=2)
    if radio_out.strip().lower() == "disabled":
        return {"ok": False, "ssid": ssid, "error": "wi-fi radio is disabled (turn wi-fi on first)"}

    uuid = _find_infra_profile_uuid(ssid)
    created = False
    if not uuid:
        add_cmd = [
            "nmcli", "con", "add",
            "type", "wifi",
            "ifname", wifi_dev,
            "--",
            "connection.id", ssid,
            "802-11-wireless.ssid", ssid,
            "802-11-wireless.mode", "infrastructure",
        ]
        if password:
            add_cmd.extend([
                "802-11-wireless-security.key-mgmt", "wpa-psk",
                "802-11-wireless-security.psk-flags", "0",
            ])
        rc_add, out_add, err_add = _run(add_cmd, timeout=8)
        if rc_add != 0:
            return {"ok": False, "ssid": ssid, "error": err_add or out_add}
        uuid = _parse_created_con_uuid(out_add)
        if not uuid:
            return {"ok": False, "ssid": ssid, "error": "failed to determine created profile uuid"}
        created = True

    if password:
        with _nm_passwd_file(password) as pw_file:
            rc_up, out_up, err_up = _run(["nmcli", "con", "up", "uuid", uuid, "passwd-file", pw_file], timeout=25)
    else:
        rc_up, out_up, err_up = _run(["nmcli", "con", "up", "uuid", uuid], timeout=25)

    if rc_up != 0:
        if created:
            _run(["nmcli", "con", "delete", "uuid", uuid], timeout=6)
        return {"ok": False, "ssid": ssid, "error": err_up or out_up}
    return {"ok": True, "ssid": ssid, "error": ""}


def cmd_connect(ssid: str, password: str = "") -> int:
    res = _do_connect(ssid, password)
    print(f"ok={'true' if res['ok'] else 'false'}")
    if res.get("ssid"):
        print(f"ssid={_esc(res['ssid'])}")
    if res.get("error"):
        print(f"error={_esc(res['error'])}")
        print(res["error"], file=sys.stderr)
    return 0 if res["ok"] else 1


def _do_hotspot(action: str, ssid: str = "quickshell-ap", password: str = "") -> dict[str, Any]:
    rc, devs_raw, err = _run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "dev", "status"])
    if rc == 127:
        return {"ok": False, "active": False, "error": err}

    wifi_dev = ""
    active_ap = ""
    for line in devs_raw.splitlines():
        cols = _split_nmcli_terse(line)
        if len(cols) >= 4 and cols[1] == "wifi":
            dev, state, con = cols[0], cols[2], _clean_nm(cols[3])
            if not wifi_dev or state not in ("unmanaged", "unavailable"):
                wifi_dev = dev
            if state.startswith("connected") and con:
                _, mode_out, _ = _run(["nmcli", "-g", "802-11-wireless.mode", "con", "show", *_con_selector(con)], timeout=2)
                if mode_out.strip() == "ap":
                    active_ap = con

    if action not in ("on", "off", "toggle"):
        return {"ok": False, "active": bool(active_ap), "error": f"unknown hotspot action '{action}' (expected on|off|toggle)"}

    if action == "off" or (action == "toggle" and active_ap):
        if not active_ap:
            return {"ok": True, "active": False, "ssid": "", "password": "", "note": "hotspot was already off"}
        rc, _, err = _run(["nmcli", "con", "down", *_con_selector(active_ap)], timeout=10)
        return {"ok": rc == 0, "active": False, "ssid": active_ap, "password": "", "error": "" if rc == 0 else err}

    if action == "on" and active_ap:
        return {"ok": True, "active": True, "ssid": active_ap, "password": "", "note": "hotspot already active"}

    if not wifi_dev:
        return {"ok": False, "active": False, "error": "no wi-fi adapter found"}

    _, radio_out, _ = _run(["nmcli", "radio", "wifi"], timeout=2)
    if radio_out.strip().lower() == "disabled":
        return {"ok": False, "active": False, "error": "wi-fi radio is disabled (turn wi-fi on first)"}

    s = ssid or "quickshell-ap"
    generated = not password
    p = password or secrets.token_urlsafe(12)
    if len(s.encode("utf-8")) > 32:
        return {"ok": False, "active": False, "error": "hotspot ssid must be 32 bytes or shorter"}
    if not (8 <= len(p) <= 63):
        return {"ok": False, "active": False, "error": "hotspot password must be between 8 and 63 characters"}
    if any(ch in p for ch in ("\n", "\r", "\0")):
        return {"ok": False, "active": False, "error": "hotspot password must not contain control characters"}

    ap_props = [
        "802-11-wireless.ssid", s,
        "802-11-wireless.mode", "ap",
        "802-11-wireless.band", "bg",
        "ipv4.method", "shared",
        "ipv6.method", "ignore",
        "802-11-wireless-security.key-mgmt", "wpa-psk",
        "802-11-wireless-security.proto", "rsn",
        "802-11-wireless-security.pairwise", "ccmp",
        "802-11-wireless-security.group", "ccmp",
        "802-11-wireless-security.psk-flags", "2",
    ]
    profile_uuid = _find_hotspot_profile_uuid(s)
    created = False
    if profile_uuid:
        rc_p, out_p, err_p = _run(
            [
                "nmcli", "con", "mod", "uuid", profile_uuid,
                "connection.interface-name", wifi_dev,
                "connection.autoconnect", "no",
                *ap_props,
                "802-11-wireless-security.psk", "",
            ],
            timeout=8,
        )
        if rc_p != 0:
            return {"ok": False, "active": False, "ssid": s, "password": "", "error": err_p or out_p}
    else:
        rc_p, out_p, err_p = _run(
            [
                "nmcli", "con", "add", "type", "wifi",
                "ifname", wifi_dev,
                "con-name", _HOTSPOT_PROFILE_NAME,
                "autoconnect", "no",
                "--", *ap_props,
            ],
            timeout=8,
        )
        if rc_p != 0:
            return {"ok": False, "active": False, "ssid": s, "password": "", "error": err_p or out_p}
        profile_uuid = _parse_created_con_uuid(out_p)
        if not profile_uuid:
            return {"ok": False, "active": False, "ssid": s, "password": "", "error": f"could not parse hotspot profile uuid from nmcli output: {out_p}"}
        created = True

    with _nm_passwd_file(p) as pw_path:
        rc, out, err = _run(
            ["nmcli", "con", "up", "uuid", profile_uuid, "passwd-file", pw_path],
            timeout=15,
        )
    if rc != 0 and created:
        _run(["nmcli", "con", "delete", "uuid", profile_uuid], timeout=8)
    return {
        "ok": rc == 0, "active": rc == 0, "ssid": s, "password": p if rc == 0 else "",
        "generated_password": generated,
        "error": "" if rc == 0 else (err or out),
    }


def cmd_hotspot(action: str, ssid: str = "quickshell-ap", password: str = "") -> None:
    res = _do_hotspot(action, ssid, password)
    print(f"ok={'true' if res['ok'] else 'false'}")
    print(f"active={'true' if res.get('active') else 'false'}")
    if res.get("ssid"):
        print(f"ssid={_esc(res['ssid'])}")
    if res.get("password"):
        print(f"password={_esc(res['password'])}")
    if res.get("error"):
        print(f"error={_esc(res['error'])}")


def _do_vpn(action: str, target: str) -> dict[str, Any]:
    if action not in ("up", "down", "toggle"):
        return {"ok": False, "action": action, "target": target, "error": f"unknown vpn action '{action}' (expected up|down|toggle)"}
    if action == "toggle":
        _, act_out, _ = _run(["nmcli", "-g", "GENERAL.STATE", "con", "show", *_con_selector(target)], timeout=3)
        sub = "down" if "activated" in act_out.lower() else "up"
    else:
        sub = action
    rc, out, err = _run(["nmcli", "con", sub, *_con_selector(target)], timeout=15)
    return {"ok": rc == 0, "action": sub, "target": target, "error": "" if rc == 0 else (err or out)}


def cmd_vpn(action: str, name: str) -> None:
    res = _do_vpn(action, name)
    print(f"ok={'true' if res['ok'] else 'false'}")
    if res.get("error"):
        print(f"error={_esc(res['error'])}")


def _do_forget(target: str) -> dict[str, Any]:
    rc, out, err = _run(["nmcli", "con", "delete", *_con_selector(target)], timeout=8)
    return {"ok": rc == 0, "target": target, "error": "" if rc == 0 else (err or out)}


def cmd_forget(target: str) -> None:
    res = _do_forget(target)
    print(f"ok={'true' if res['ok'] else 'false'}")
    if res.get("error"):
        print(f"error={_esc(res['error'])}")


# ui helpers with a clean built-in fallback if _cli_ui isn't on sys.path
class _FallbackStyle:
    def __init__(self, use_color: bool):
        self.reset = "\033[0m" if use_color else ""
        self.bold = "\033[1m" if use_color else ""
        self.dim = "\033[2m" if use_color else ""
        self.cyan = "\033[38;5;81m" if use_color else ""
        self.green = "\033[38;5;120m" if use_color else ""
        self.yellow = "\033[38;5;221m" if use_color else ""
        self.red = "\033[38;5;203m" if use_color else ""
        self.magenta = "\033[38;5;141m" if use_color else ""
        self.color = use_color


def _get_ui(no_color: bool = False):
    use_color = (not no_color) and (os.environ.get("NO_COLOR") is None) and sys.stdout.isatty()
    try:
        from _cli_ui import get_style, render_box, term_size
        st = get_style()
        if not use_color:
            st = _FallbackStyle(False)
        return st, render_box, term_size
    except Exception:
        st = _FallbackStyle(use_color)

        def _term_size() -> tuple[int, int]:
            sz = shutil.get_terminal_size((80, 24))
            return sz.columns, sz.lines

        def _render_box(lines: list[str], width: int = 78, title: str = "", style: Any = st, border_color: str = "") -> list[str]:
            ansi_re = re.compile(r"\033\[[0-9;]*m")
            vis = lambda s: len(ansi_re.sub("", s))
            bc = border_color or style.cyan
            inner = max(width - 2, max((vis(l) for l in lines), default=20) + 2, vis(title) + 4)
            if title:
                pad_r = max(0, inner - vis(title) - 3)
                top = f"{bc}╭─{style.reset} {title} {bc}{'─' * pad_r}╮{style.reset}"
            else:
                top = f"{bc}╭{'─' * inner}╮{style.reset}"
            body = [f"{bc}│{style.reset}{ln}{' ' * max(0, inner - vis(ln))}{bc}│{style.reset}" for ln in lines]
            bot = f"{bc}╰{'─' * inner}╯{style.reset}"
            return [top, *body, bot]

        return st, _render_box, _term_size


def _fmt_bytes(n: int) -> str:
    val = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if val < 1024 or unit == "TB":
            return f"{val:.1f} {unit}" if unit != "B" else f"{int(val)} B"
        val /= 1024.0
    return f"{n} B"


def _signal_bars(pct: Optional[int], st: Any) -> str:
    if pct is None:
        return ""
    bars = "▂▄▆█"
    filled = 4 if pct >= 80 else (3 if pct >= 55 else (2 if pct >= 30 else 1))
    col = st.green if pct >= 60 else (st.yellow if pct >= 35 else getattr(st, "red", st.yellow))
    return f"{col}{bars[:filled]}{st.dim}{bars[filled:]}{st.reset} {pct}%"


def cmd_list() -> None:
    d = _collect_status_dict(include_extra=False)
    print(f"vpn_count={len(d['vpns'])}")
    for i, v in enumerate(d["vpns"]):
        print(f"vpn.{i}.name={_esc(v['name'])}")
        print(f"vpn.{i}.uuid={_esc(v['uuid'])}")
        print(f"vpn.{i}.type={_esc(v['type'])}")
        print(f"vpn.{i}.active={'true' if v['active'] else 'false'}")
    print(f"saved_count={len(d['saved_wifi'])}")
    for i, s in enumerate(d["saved_wifi"]):
        print(f"saved.{i}.name={_esc(s['name'])}")
        print(f"saved.{i}.uuid={_esc(s['uuid'])}")
        print(f"saved.{i}.active={'true' if s['active'] else 'false'}")


def _pretty_status(as_json: bool = False, no_color: bool = False) -> None:
    st, render_box, term_size = _get_ui(no_color=no_color)
    d = _collect_status_dict(include_extra=True)
    if as_json:
        print(json.dumps(d, indent=2))
        return
    if d.get("error"):
        print(f"{getattr(st, 'red', st.yellow)}󰀦 {_sanitize_display(str(d['error']))}{st.reset}", file=sys.stderr)
        sys.exit(1)

    if d["active_con"]:
        extra = ""
        if d["active_type"] == "wifi":
            parts = [p for p in (_signal_bars(d["wifi_signal"], st), d["wifi_band"]) if p]
            if parts:
                extra = f" · {' · '.join(parts)}"
        elif d["active_type"] == "ethernet" and d["link_speed"]:
            spd = f"{d['link_speed'] // 1000} Gbps" if d["link_speed"] >= 1000 else f"{d['link_speed']} Mbps"
            extra = f" · {spd}"
        con_name = _sanitize_display(d["active_con"])
        iface_s = _sanitize_display(d["iface"])
        con_str = f"{st.green}● {con_name}{st.reset} {st.dim}({d['active_type']} · {iface_s}){st.reset}{extra}"
    else:
        radio_note = " · wi-fi off" if not d["wifi_enabled"] else ""
        con_str = f"{st.yellow}○ disconnected{st.reset}{st.dim}{radio_note}{st.reset}"

    active_vpns = [_sanitize_display(v["name"]) for v in d["vpns"] if v["active"]]
    vpn_str = (
        f"{st.green}● {', '.join(active_vpns)}{st.reset}"
        if active_vpns
        else f"{st.dim}none active ({len(d['vpns'])} saved){st.reset}"
    )
    hs_str = f"{st.green}● on ({_sanitize_display(d['hotspot_name'])}){st.reset}" if d["hotspot_active"] else f"{st.dim}off{st.reset}"
    ip_str = f"{st.cyan}{_sanitize_display(d['ip4']) or '-'}{st.reset}" + (f" {st.dim}· gw {_sanitize_display(d['gateway'])}{st.reset}" if d["gateway"] else "")

    rows = [
        ("connection", con_str),
        ("ip / gw", ip_str),
    ]
    if d["ip6"]:
        rows.append(("ipv6", f"{st.dim}{_sanitize_display(d['ip6'])}{st.reset}"))
    rows.extend([
        ("dns", _sanitize_display(d["dns"]) or "-"),
        ("traffic", f"{st.green}↓{_fmt_bytes(d['rx_bytes'])}{st.reset} {st.dim}·{st.reset} {st.cyan}↑{_fmt_bytes(d['tx_bytes'])}{st.reset}"),
        ("hotspot", hs_str),
        ("vpn", vpn_str),
        ("saved wi-fi", f"{len(d['saved_wifi'])} profiles"),
    ])
    try:
        from _cli_ui import render_kv_tree
        lines = render_kv_tree(rows, key_width=12, style=st)
    except Exception:
        lines = [f" {st.bold}{k + ':':<12}{st.reset} {v}" for k, v in rows]

    cols, _ = term_size()
    border = st.green if d["active_con"] else st.yellow
    print("\n".join(render_box(
        lines, width=min(cols, 92),
        title=f"{st.cyan}{st.bold}󰤨 net · network status{st.reset}",
        style=st, border_color=border,
    )))


def _pretty_list(as_json: bool = False, no_color: bool = False) -> None:
    st, render_box, term_size = _get_ui(no_color=no_color)
    d = _collect_status_dict(include_extra=False)
    if as_json:
        print(json.dumps({"vpns": d["vpns"], "saved_wifi": d["saved_wifi"]}, indent=2))
        return
    lines: list[str] = []
    if d["vpns"]:
        lines.append(f" {st.bold}{st.magenta}vpns ({len(d['vpns'])}){st.reset}")
        for v in d["vpns"]:
            dot = f"{st.green}●{st.reset}" if v["active"] else f"{st.dim}○{st.reset}"
            lines.append(f"   {dot} {_sanitize_display(v['name'])} {st.dim}({_sanitize_display(v['type'])}){st.reset}")
    if d["saved_wifi"]:
        if lines:
            lines.append("")
        lines.append(f" {st.bold}{st.magenta}saved wi-fi ({len(d['saved_wifi'])}){st.reset}")
        for w in d["saved_wifi"]:
            dot = f"{st.green}●{st.reset}" if w["active"] else f"{st.dim}○{st.reset}"
            lines.append(f"   {dot} {_sanitize_display(w['name'])}")
    if not lines:
        lines.append(f" {st.dim}no saved vpn or wi-fi profiles found{st.reset}")
    cols, _ = term_size()
    footer = f"{st.dim}{len(d['vpns'])} vpn · {len(d['saved_wifi'])} wi-fi{st.reset}"
    print("\n".join(render_box(
        lines, width=min(cols, 84),
        title=f"{st.cyan}{st.bold}󰤨 net · saved profiles{st.reset}",
        footer=footer, style=st, border_color=st.cyan,
    )))


def _pretty_qr(ssid: str = "", password: str = "", show_password: bool = False, no_color: bool = False) -> None:
    st, _, _ = _get_ui(no_color=no_color)
    res = _resolve_wifi_creds(ssid, password)
    if not res["ok"]:
        print(f"{st.yellow}󰀦 {_sanitize_display(str(res['error']))}{st.reset}", file=sys.stderr)
        sys.exit(1)

    rows = generate_qr_matrix(_wifi_qr_payload(res["ssid"], res["password"], sec=res["sec"], hidden=res["hidden"]))
    pad = 2
    n = len(rows)
    padded = ["0" * (n + pad * 2)] * pad + [("0" * pad) + r + ("0" * pad) for r in rows] + ["0" * (n + pad * 2)] * pad
    if len(padded) % 2:
        padded.append("0" * (n + pad * 2))

    # lock black fg on bright-white bg so light-mode / transparent / matugen terminals never invert the qr
    use_ansi_qr = (not no_color) and (os.environ.get("NO_COLOR") is None) and sys.stdout.isatty()
    qr_on = "\033[38;2;0;0;0;48;2;255;255;255m" if use_ansi_qr else ""
    qr_off = "\033[0m" if use_ansi_qr else ""

    badges = [res["sec"].lower()]
    if res["hidden"]:
        badges.append("hidden")
    print(f"{st.cyan}{st.bold}󰤨 wi-fi qr:{st.reset} {_sanitize_display(res['ssid'])} {st.dim}({' · '.join(badges)}){st.reset}")
    if res["password"]:
        pw_disp = _sanitize_display(res["password"]) if show_password else f"{'•' * min(len(res['password']), 12)} {st.dim}(--show-password to reveal){st.reset}"
        print(f"  {st.dim}password:{st.reset} {pw_disp}")
    print("")

    for y in range(0, len(padded), 2):
        r0, r1 = padded[y], padded[y + 1]
        chars = []
        for a, b in zip(r0, r1):
            if use_ansi_qr:
                # fg=black (dark module), bg=white (light module)
                if a == "1" and b == "1":
                    chars.append("█")
                elif a == "0" and b == "0":
                    chars.append(" ")
                elif a == "1" and b == "0":
                    chars.append("▀")
                else:
                    chars.append("▄")
            else:
                if a == "0" and b == "0":
                    chars.append("█")
                elif a == "1" and b == "1":
                    chars.append(" ")
                elif a == "0" and b == "1":
                    chars.append("▀")
                else:
                    chars.append("▄")
        print(f"  {qr_on}{''.join(chars)}{qr_off}")


def _pretty_action(ok: bool, msg: str, err: str = "", no_color: bool = False) -> None:
    st, _, _ = _get_ui(no_color=no_color)
    if ok:
        print(f"{st.green}✓{st.reset} {_sanitize_display(msg)}")
    else:
        print(f"{getattr(st, 'red', st.yellow)}✗ {_sanitize_display(err or msg)}{st.reset}", file=sys.stderr)
        sys.exit(1)


def _print_help(no_color: bool = False) -> None:
    st, _, _ = _get_ui(no_color=no_color)
    try:
        from _cli_ui import render_help_box
        sections = [
            ("commands", [
                ("net [status] [--json]", "show interface, ip, dns, signal, traffic & vpn"),
                ("net list [--json]", "list saved vpn & wi-fi profiles"),
                ("net qr [--password-stdin] [ssid] [pw]", "render scannable wi-fi qr in terminal"),
                ("net connect [--password-stdin] <ssid>", "connect wi-fi without password on argv"),
                ("net hotspot <on|off|toggle> [ssid] [pw]", "control wi-fi hotspot (--password-stdin supported)"),
                ("net vpn <up|down|toggle> <name|uuid>", "connect, disconnect, or toggle vpn profile"),
                ("net forget <name|uuid>", "delete saved networkmanager profile"),
            ]),
            ("flags", [
                ("--json", "output machine-readable json (status / list)"),
                ("--kv | --pretty | --no-color", "control output formatting"),
            ]),
        ]
        print("\n".join(render_help_box("net", "networkmanager status, wi-fi qr, hotspot & vpn cli", sections, icon="󰤨", max_width=88, border_color=st.cyan, style=st)))
    except Exception:
        print(f"""{st.cyan}{st.bold}󰤨 net{st.reset} {st.dim}· networkmanager status, wi-fi qr, hotspot & vpn cli{st.reset}

{st.bold}usage:{st.reset}
  net [status] [--json]                        show interface, ip, dns, signal, traffic & vpn
  net list [--json]                            list saved vpn & wi-fi profiles
  net qr [ssid] [password] [--show-password]   render scannable wi-fi qr in terminal
  net connect [--password-stdin] <ssid>        connect wi-fi without password on argv
  net hotspot <on|off|toggle> [ssid] [pw]      control wi-fi hotspot
  net vpn <up|down|toggle> <name|uuid>         connect, disconnect, or toggle vpn profile
  net forget <name|uuid>                       delete saved networkmanager profile""")


def _detect_pretty(argv: list[str], as_json: bool) -> bool:
    if "--kv" in argv:
        return False
    if "--pretty" in argv or as_json:
        return True
    try:
        from _cli_ui import is_pretty_cli
        return is_pretty_cli(argv, ("net", "netctl"), raw_cmds=("status", "qr", "connect", "hotspot", "vpn", "forget", "list"))
    except Exception:
        return sys.stdout.isatty()

def main() -> None:
    args = sys.argv[1:]
    before_ddash = args[:args.index("--")] if "--" in args else args
    no_color = "--no-color" in before_ddash
    if any(a in ("-h", "--help", "help") for a in before_ddash):
        _print_help(no_color=no_color)
        return

    as_json = "--json" in before_ddash
    show_pw = "--show-password" in before_ddash
    pw_stdin = "--password-stdin" in before_ddash
    flags = {"--json", "--pretty", "--kv", "--no-color", "--show-password", "--password-stdin"}
    clean_args: list[str] = []
    after_ddash = False
    for a in args:
        if after_ddash:
            clean_args.append(a)
        elif a == "--":
            after_ddash = True
        elif a not in flags:
            clean_args.append(a)
    pretty = _detect_pretty(sys.argv, as_json=as_json)

    if not clean_args or clean_args[0].lower() == "status":
        if pretty:
            _pretty_status(as_json=as_json, no_color=no_color)
        else:
            cmd_status()
        return

    cmd = clean_args[0].lower()
    if cmd == "list":
        if pretty:
            _pretty_list(as_json=as_json, no_color=no_color)
        else:
            cmd_list()
    elif cmd == "qr":
        ssid = clean_args[1] if len(clean_args) > 1 else ""
        pw = sys.stdin.readline().rstrip("\r\n") if pw_stdin else (clean_args[2] if len(clean_args) > 2 else "")
        if pretty:
            _pretty_qr(ssid, pw, show_password=show_pw, no_color=no_color)
        else:
            cmd_qr(ssid, pw)
    elif cmd == "connect" and len(clean_args) >= 2:
        ssid = clean_args[1]
        pwd = sys.stdin.readline().rstrip("\r\n") if pw_stdin else ""
        if pretty:
            res = _do_connect(ssid, pwd)
            _pretty_action(res["ok"], f"connected to '{ssid}'", res.get("error", ""), no_color=no_color)
            if not res["ok"]:
                sys.exit(1)
        else:
            sys.exit(cmd_connect(ssid, pwd))
    elif cmd == "hotspot":
        act = clean_args[1].lower() if len(clean_args) > 1 else "toggle"
        ssid = clean_args[2] if len(clean_args) > 2 else "quickshell-ap"
        pwd = (
            sys.stdin.readline().rstrip("\r\n")
            if (pw_stdin and act in ("on", "toggle"))
            else (clean_args[3] if len(clean_args) > 3 else "")
        )
        if pretty:
            res = _do_hotspot(act, ssid, pwd)
            if res.get("note"):
                msg = str(res["note"])
            elif res.get("active"):
                msg = f"hotspot active: {res.get('ssid')}"
                if res.get("generated_password") and res.get("password"):
                    msg += f" (passphrase: {res['password']})"
            else:
                msg = "hotspot turned off"
            _pretty_action(res["ok"], msg, res.get("error", ""), no_color=no_color)
        else:
            cmd_hotspot(act, ssid, pwd)
    elif cmd == "vpn" and len(clean_args) >= 3:
        act, target = clean_args[1].lower(), clean_args[2]
        if pretty:
            res = _do_vpn(act, target)
            _pretty_action(res["ok"], f"vpn '{target}' {res['action']}", res.get("error", ""), no_color=no_color)
        else:
            cmd_vpn(act, target)
    elif cmd == "forget" and len(clean_args) >= 2:
        target = clean_args[1]
        if pretty:
            res = _do_forget(target)
            _pretty_action(res["ok"], f"deleted profile '{target}'", res.get("error", ""), no_color=no_color)
        else:
            cmd_forget(target)
    else:
        print(f"error: unknown net command '{' '.join(clean_args)}'. run 'net --help'", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
