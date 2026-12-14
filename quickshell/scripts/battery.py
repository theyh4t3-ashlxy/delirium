#!/usr/bin/env python3
"""
battery.py — sysfs, TLP, ACPI platform_profile, intel_pstate, and fanctl backend
for Quickshell's BatteryPopup widget.
"""
import glob
import json
import os
import shutil
import subprocess
import sys


def _read_text(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def _run_root(shell_cmd: str, timeout: int = 8) -> tuple[bool, str]:
    """Run a root command using passwordless sudo (-n) first, then pkexec fallback."""
    if shutil.which("sudo"):
        try:
            res = subprocess.run(
                ["sudo", "-n", "sh", "-c", shell_cmd],
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
            if res.returncode == 0:
                return True, res.stdout.strip()
            err = (res.stderr or res.stdout or "").strip()
        except Exception as exc:
            err = str(exc)
    else:
        err = "sudo unavailable"

    if shutil.which("pkexec"):
        try:
            res = subprocess.run(
                ["pkexec", "sh", "-c", shell_cmd],
                capture_output=True,
                text=True,
                timeout=20,
                check=False,
            )
            if res.returncode == 0:
                return True, res.stdout.strip()
            err = (res.stderr or res.stdout or err).strip()
        except Exception as exc:
            err = str(exc)

    return False, err or "permission denied"


def _discover_battery() -> str | None:
    patterns = [
        "/sys/class/power_supply/BAT*",
        "/sys/class/power_supply/CMB*",
        "/sys/class/power_supply/BATT*",
        "/sys/class/power_supply/macsmc-battery",
    ]
    for pattern in patterns:
        for m in sorted(glob.glob(pattern)):
            if os.path.isdir(m):
                return m
    return None


def _normalize_profile(raw: str) -> str:
    s = (raw or "").strip().lower()
    if s in ("low-power", "power-saver", "saver", "quiet"):
        return "power-saver"
    if s in ("performance", "perf", "max"):
        return "performance"
    if s == "balanced":
        return "balanced"
    return s or "balanced"


def _detect_power_state() -> dict:
    info: dict[str, str] = {}

    # Check powerprofilesctl first if user actually runs PPD / tuned-ppd
    if shutil.which("powerprofilesctl"):
        try:
            cur = subprocess.check_output(
                ["powerprofilesctl", "get"], text=True, timeout=2
            ).strip()
            if cur:
                info["backend"] = "ppd"
                info["profile"] = _normalize_profile(cur)
                lst = subprocess.check_output(
                    ["powerprofilesctl", "list"], text=True, timeout=2
                )
                choices = []
                for p in ("power-saver", "balanced", "performance"):
                    if p in lst:
                        choices.append(p)
                info["choices"] = " ".join(choices) if choices else "power-saver balanced"
        except Exception:
            pass

    if "backend" not in info:
        pp_raw = _read_text("/sys/firmware/acpi/platform_profile")
        pp_choices_raw = _read_text("/sys/firmware/acpi/platform_profile_choices")
        has_tlp = bool(shutil.which("tlp"))
        if pp_raw or pp_choices_raw:
            info["backend"] = "tlp+acpi" if has_tlp else "acpi"
            info["profile"] = _normalize_profile(pp_raw)
            mapped = []
            for tok in pp_choices_raw.split():
                n = _normalize_profile(tok)
                if n not in mapped:
                    mapped.append(n)
            info["choices"] = " ".join(mapped) if mapped else "power-saver balanced"
        else:
            info["backend"] = "tlp+cpufreq" if has_tlp else "cpufreq"
            epp0 = _read_text("/sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference")
            if epp0 in ("power", "balance_power"):
                info["profile"] = "power-saver" if epp0 == "power" else "balanced"
            elif epp0 == "performance":
                info["profile"] = "performance"
            else:
                info["profile"] = "balanced"
            avail_epp = _read_text("/sys/devices/system/cpu/cpufreq/policy0/energy_performance_available_preferences")
            if "performance" in avail_epp.split():
                info["choices"] = "power-saver balanced performance"
            else:
                info["choices"] = "power-saver balanced"

    epp = _read_text("/sys/devices/system/cpu/cpufreq/policy0/energy_performance_preference")
    if epp:
        info["epp"] = epp
    epp_avail = _read_text("/sys/devices/system/cpu/cpufreq/policy0/energy_performance_available_preferences")
    if epp_avail:
        info["epp_choices"] = epp_avail
    gov = _read_text("/sys/devices/system/cpu/cpufreq/policy0/scaling_governor")
    if gov:
        info["governor"] = gov

    no_turbo = _read_text("/sys/devices/system/cpu/intel_pstate/no_turbo")
    if no_turbo in ("0", "1"):
        info["turbo"] = "1" if no_turbo == "0" else "0"

    return info


def _detect_ac_online() -> bool | None:
    mains: list[bool] = []
    for ps_dir in sorted(glob.glob("/sys/class/power_supply/*")):
        if _read_text(os.path.join(ps_dir, "type")) != "Mains":
            continue
        online_raw = _read_text(os.path.join(ps_dir, "online"))
        if not online_raw:
            continue
        is_on = online_raw == "1"
        if is_on:
            return True
        mains.append(is_on)
    return any(mains) if mains else None


def _find_dgpu_device(cards: list[str] | None = None) -> str | None:
    drm_cards = cards if cards is not None else sorted(glob.glob("/sys/class/drm/card[0-9]"))
    for card in drm_cards:
        dev = os.path.join(card, "device")
        vendor = _read_text(os.path.join(dev, "vendor")).lower()
        if vendor and vendor != "0x8086":
            return os.path.realpath(dev)
    if len(drm_cards) > 1:
        for c in reversed(drm_cards):
            dev = os.path.join(c, "device")
            if _read_text(os.path.join(dev, "power/runtime_status")):
                return os.path.realpath(dev)
    return None


def _detect_dgpu_info() -> tuple[int, dict[str, object]]:
    cards = sorted(glob.glob("/sys/class/drm/card[0-9]"))
    gpu_count = len(cards)
    info: dict[str, object] = {
        "state": "",
        "control": "",
        "driver": "",
        "pci": "",
        "autosuspend_ms": None,
    }
    dev = _find_dgpu_device(cards)
    if dev:
        info["pci"] = os.path.basename(dev)
        drv_link = os.path.join(dev, "driver")
        if os.path.islink(drv_link):
            info["driver"] = os.path.basename(os.path.realpath(drv_link))
        info["state"] = _read_text(os.path.join(dev, "power/runtime_status"))
        info["control"] = _read_text(os.path.join(dev, "power/control"))
        delay = _read_text(os.path.join(dev, "power/autosuspend_delay_ms"))
        if delay.lstrip("-").isdigit():
            info["autosuspend_ms"] = int(delay)
    return gpu_count, info


def _query_fan_daemon_json() -> dict | None:
    """Read fan-control status via busctl first (~7ms) instead of spawning PyGObject (~155ms)."""
    busctl = shutil.which("busctl")
    if busctl:
        try:
            raw = subprocess.check_output(
                [
                    busctl,
                    "--system",
                    "--json=short",
                    "call",
                    "org.thinkpad.FanControl",
                    "/org/thinkpad/FanControl",
                    "org.thinkpad.FanControl",
                    "GetStatus",
                ],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=2,
            ).strip()
            envelope = json.loads(raw)
            payload = (envelope.get("data") or [""])[0]
            if payload:
                return json.loads(payload)
        except Exception:
            pass

    else:
        fanctl = shutil.which("fanctl")
        if fanctl:
            try:
                raw = subprocess.check_output([fanctl, "json"], text=True, stderr=subprocess.DEVNULL, timeout=2).strip()
                return json.loads(raw)
            except Exception:
                pass
    return None


def _detect_fan_telemetry() -> dict:
    out: dict[str, str] = {}
    data = _query_fan_daemon_json()
    if isinstance(data, dict):
        out["fan_available"] = "1"
        out["cpu_temp"] = str(round(float(data.get("temp") if data.get("temp") is not None else 0.0), 1))
        out["fan_rpm"] = str(int(data.get("speed_rpm") if data.get("speed_rpm") is not None else 0))
        out["fan_level"] = str(data.get("level", "auto"))
        out["fan_mode"] = str(data.get("mode", "auto"))
        out["curve_profile"] = str(data.get("curve_profile", "balanced"))
        out["cpu_mhz"] = str(int(data.get("cpu_mhz") if data.get("cpu_mhz") is not None else 0))
        out["cpu_locked"] = "1" if data.get("is_locked") else "0"
        out["auto_unstick"] = "1" if data.get("auto_unstick", True) else "0"
        out["is_shocking"] = "1" if data.get("is_shocking") else "0"
        if data.get("ac_online") is not None:
            out["ac_online"] = "1" if data.get("ac_online") else "0"
        if "auto_power_policy" in data:
            out["auto_power_policy"] = "1" if data.get("auto_power_policy", True) else "0"
        nvmes = data.get("nvme_temps") or []
        if nvmes:
            comp = next((n for n in nvmes if "composite" in str(n.get("label", "")).lower()), nvmes[0])
            nvme_t = comp.get("temp")
            out["nvme_temp"] = str(round(float(nvme_t if nvme_t is not None else 0.0), 1))
        return out

    # Fallback reading /proc/acpi/ibm/fan and cpufreq directly
    if os.path.exists("/proc/acpi/ibm/fan"):
        out["fan_available"] = "1"
        for line in _read_text("/proc/acpi/ibm/fan").splitlines():
            if ":" in line:
                k, v = [p.strip() for p in line.split(":", 1)]
                if k == "speed" and v.split():
                    out["fan_rpm"] = v.split()[0]
                elif k == "level":
                    out["fan_level"] = v
                    out["fan_mode"] = v
    freqs = []
    for path in glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq"):
        txt = _read_text(path)
        if txt.isdigit():
            freqs.append(int(txt) // 1000)
    if freqs:
        avg_mhz = sum(freqs) // len(freqs)
        out["cpu_mhz"] = str(avg_mhz)
        out["cpu_locked"] = "1" if max(freqs) <= 450 else "0"
    return out


def probe_battery() -> None:
    bat = _discover_battery()
    if bat:
        print(f"name={os.path.basename(bat)}")
        cycles_v = _read_text(os.path.join(bat, "cycle_count"))
        if cycles_v:
            print(f"cycles={cycles_v}")
        start_v = _read_text(os.path.join(bat, "charge_control_start_threshold"))
        end_v = _read_text(os.path.join(bat, "charge_control_end_threshold"))
        if not start_v:
            start_v = _read_text(os.path.join(bat, "charge_start_threshold"))
        if not end_v:
            end_v = _read_text(os.path.join(bat, "charge_stop_threshold"))
        if start_v:
            print(f"start={start_v}")
        if end_v:
            print(f"stop={end_v}")

        volt_raw = _read_text(os.path.join(bat, "voltage_now"))
        if volt_raw.isdigit():
            print(f"voltage={int(volt_raw) / 1_000_000:.2f}")

        for f_full, f_des in [
            ("energy_full", "energy_full_design"),
            ("charge_full", "charge_full_design"),
        ]:
            full_val = _read_text(os.path.join(bat, f_full))
            if full_val:
                print(f"full={full_val}")
                des_val = _read_text(os.path.join(bat, f_des))
                if des_val:
                    print(f"design={des_val}")
                break

    loadavg = _read_text("/proc/loadavg")
    if loadavg:
        print(f"load={loadavg.split()[0]}")

    gpus, dgpu = _detect_dgpu_info()
    print(f"gpus={gpus}")
    if dgpu["state"]:
        print(f"dgpu_state={dgpu['state']}")
    if dgpu["control"]:
        print(f"dgpu_control={dgpu['control']}")
    if dgpu["driver"]:
        print(f"dgpu_driver={dgpu['driver']}")
    if dgpu["pci"]:
        print(f"dgpu_pci={dgpu['pci']}")
    if dgpu["autosuspend_ms"] is not None:
        print(f"dgpu_autosuspend={dgpu['autosuspend_ms']}")

    ac_on = _detect_ac_online()
    if ac_on is not None:
        print(f"ac_online={'1' if ac_on else '0'}")

    for k, v in _detect_power_state().items():
        print(f"{k}={v}")

    for k, v in _detect_fan_telemetry().items():
        if k == "ac_online" and ac_on is not None:
            continue
        print(f"{k}={v}")


def set_profile(target: str) -> None:
    norm = _normalize_profile(target)
    if norm not in ("power-saver", "balanced", "performance"):
        print(f"ok=false\nerror=invalid profile {target}")
        return

    if shutil.which("powerprofilesctl"):
        res = subprocess.run(
            ["powerprofilesctl", "set", norm],
            capture_output=True, text=True, check=False, timeout=5
        )
        if res.returncode == 0:
            print(f"ok=true\nprofile={norm}")
            return

    if shutil.which("tlp"):
        ok, err = _run_root(f"tlp {norm}", timeout=10)
        if ok:
            print(f"ok=true\nprofile={norm}")
            return

    acpi_map = {
        "power-saver": "low-power",
        "balanced": "balanced",
        "performance": "performance",
    }
    # Alder Lake warning in configuration.nix: use balance_power instead of raw "power" to avoid 400MHz stall
    epp_map = {
        "power-saver": "balance_power",
        "balanced": "balance_performance",
        "performance": "performance",
    }

    acpi_val = acpi_map[norm]
    epp_val = epp_map[norm]
    cmd_parts = []
    if os.path.exists("/sys/firmware/acpi/platform_profile"):
        cmd_parts.append(f"printf '%s\\n' '{acpi_val}' > /sys/firmware/acpi/platform_profile")
    cmd_parts.append(
        f"for p in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do "
        f"[ -w \"$p\" ] && printf '%s\\n' '{epp_val}' > \"$p\" || true; done"
    )
    ok, err = _run_root(" && ".join(cmd_parts))
    if ok:
        print(f"ok=true\nprofile={norm}\nepp={epp_val}")
    else:
        print(f"ok=false\nerror={err}")


def set_epp(epp: str) -> None:
    allowed = ("power", "balance_power", "balance_performance", "performance", "default")
    val = (epp or "").strip().lower()
    if val not in allowed:
        print(f"ok=false\nerror=invalid epp {epp}")
        return
    cmd = (
        f"wrote=0; for p in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do "
        f"[ -w \"$p\" ] && printf '%s\\n' '{val}' > \"$p\" && wrote=1; done; [ \"$wrote\" -eq 1 ]"
    )
    ok, err = _run_root(cmd)
    print(f"ok={'true' if ok else 'false'}")
    if ok:
        print(f"epp={val}")
    else:
        print(f"error={err}")


def set_turbo(state: str) -> None:
    s = (state or "").strip().lower()
    if s in ("1", "on", "true", "enable", "enabled"):
        enable = True
    elif s in ("0", "off", "false", "disable", "disabled"):
        enable = False
    else:
        print(f"ok=false\nerror=invalid turbo state {state}")
        return
    no_turbo = "0" if enable else "1"
    path = "/sys/devices/system/cpu/intel_pstate/no_turbo"
    if not os.path.exists(path):
        print("ok=false\nerror=intel_pstate no_turbo unavailable")
        return
    ok, err = _run_root(f"printf '%s\\n' '{no_turbo}' > {path}")
    print(f"ok={'true' if ok else 'false'}")
    if ok:
        print(f"turbo={'1' if enable else '0'}")
    else:
        print(f"error={err}")


def set_thresholds(start_s: str, stop_s: str) -> None:
    try:
        start_v = int(start_s)
        stop_v = int(stop_s)
    except ValueError:
        print("ok=false\nerror=invalid threshold values")
        return

    start_v = max(10, min(95, start_v))
    stop_v = max(start_v + 5, min(100, stop_v))
    bat = _discover_battery()
    bat_name = os.path.basename(bat) if bat else "BAT0"

    cmds = []
    if shutil.which("tlp"):
        cmds.append(f"tlp setcharge {start_v} {stop_v} {bat_name}")
    elif bat:
        s_path = os.path.join(bat, "charge_control_start_threshold")
        e_path = os.path.join(bat, "charge_control_end_threshold")
        cmds.append(f"[ -w '{s_path}' ] && printf '%s\\n' '{start_v}' > '{s_path}' || true")
        cmds.append(f"[ -w '{e_path}' ] && printf '%s\\n' '{stop_v}' > '{e_path}'")

    if not cmds:
        print("ok=false\nerror=charge threshold sysfs not found")
        return

    ok, err = _run_root(" && ".join(cmds), timeout=10)
    print(f"ok={'true' if ok else 'false'}")
    if ok:
        print(f"start={start_v}\nstop={stop_v}")
    else:
        print(f"error={err}")


def run_fan_action(sub: str, arg: str = "") -> None:
    if not shutil.which("fanctl"):
        print("ok=false\nerror=fanctl not installed")
        return

    if sub == "curve" and arg in ("quiet", "balanced", "aggressive"):
        cmd = ["fanctl", "curve", arg]
    elif sub == "level" and arg:
        cmd = ["fanctl", "set", arg]
    elif sub == "unstick":
        cmd = ["fanctl", "unstick"]
    elif sub == "watchdog" and arg in ("on", "off"):
        cmd = ["fanctl", "watchdog", arg]
    elif sub == "policy" and arg in ("on", "off"):
        cmd = ["fanctl", "policy", arg]
    else:
        print("ok=false\nerror=invalid fan command")
        return

    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=5, check=False)
        ok = res.returncode == 0
        print(f"ok={'true' if ok else 'false'}")
        if not ok:
            print(f"error={(res.stderr or res.stdout).strip()}")
    except Exception as exc:
        print(f"ok=false\nerror={exc}")


def run_dgpu_action(mode: str = "status", as_json: bool = False) -> None:
    dev = _find_dgpu_device()
    if not dev:
        if as_json:
            print(json.dumps({"present": False}))
        else:
            print("ok=false\nerror=no discrete gpu detected")
        return

    act = (mode or "status").strip().lower()
    if act in ("auto", "sleep", "suspend", "powersave"):
        ctrl = "auto"
    elif act in ("on", "active", "awake", "wake"):
        ctrl = "on"
    elif act in ("status", "show", "get"):
        ctrl = ""
    else:
        print(f"ok=false\nerror=invalid dgpu mode {mode}")
        sys.exit(1)

    if ctrl:
        cmds = [f"printf '%s\\n' '{ctrl}' > '{os.path.join(dev, 'power/control')}'"]
        delay_path = os.path.join(dev, "power/autosuspend_delay_ms")
        if ctrl == "auto" and os.path.exists(delay_path):
            cmds.append(f"printf '1500\\n' > '{delay_path}'")
        ok, err = _run_root(" && ".join(cmds), timeout=8)
        _, info = _detect_dgpu_info()
        if as_json:
            print(json.dumps({"ok": ok, **info, "error": err if not ok else ""}, indent=2))
            return
        print(f"ok={'true' if ok else 'false'}")
        if info["state"]:
            print(f"dgpu_state={info['state']}")
        if info["control"]:
            print(f"dgpu_control={info['control']}")
        if not ok:
            print(f"error={err}")
        return

    _, info = _detect_dgpu_info()
    if as_json:
        print(json.dumps({"present": True, **info}, indent=2))
    else:
        print(f"dgpu_pci={info['pci']}\ndgpu_driver={info['driver']}\ndgpu_state={info['state']}\ndgpu_control={info['control']}\ndgpu_autosuspend={info['autosuspend_ms']}")


def _pretty_status(as_json: bool = False) -> None:
    from _cli_ui import get_style, render_box, render_kv_tree, render_meter, term_size

    bat = _discover_battery()
    data: dict[str, object] = {}
    data["ac_online"] = _detect_ac_online()
    if bat:
        bname = os.path.basename(bat)
        cap = _read_text(os.path.join(bat, "capacity"))
        bstat = _read_text(os.path.join(bat, "status"))
        full_val = _read_text(os.path.join(bat, "energy_full")) or _read_text(os.path.join(bat, "charge_full"))
        des_val = _read_text(os.path.join(bat, "energy_full_design")) or _read_text(os.path.join(bat, "charge_full_design"))
        health = round(100.0 * int(full_val) / int(des_val), 1) if (full_val.isdigit() and des_val.isdigit() and int(des_val) > 0) else None
        data["battery"] = {
            "name": bname,
            "capacity": int(cap) if cap.isdigit() else cap,
            "status": bstat.lower(),
            "cycles": int(_read_text(os.path.join(bat, "cycle_count")) or 0),
            "start": _read_text(os.path.join(bat, "charge_control_start_threshold")) or _read_text(os.path.join(bat, "charge_start_threshold")),
            "stop": _read_text(os.path.join(bat, "charge_control_end_threshold")) or _read_text(os.path.join(bat, "charge_stop_threshold")),
            "health_pct": health,
        }
    data["power"] = _detect_power_state()
    data["fan"] = _detect_fan_telemetry()
    gpus, dgpu = _detect_dgpu_info()
    data["gpus"] = {"count": gpus, **dgpu}

    if as_json:
        print(json.dumps(data, indent=2))
        return

    st = get_style()
    binfo = data.get("battery") or {}
    pinfo = data["power"]
    finfo = data["fan"]
    dgpu_state = dgpu.get("state") or ""
    dgpu_ctrl = dgpu.get("control") or ""
    ac_online = data.get("ac_online")
    src_label = f"{st.green}● ac online{st.reset}" if ac_online else (f"{st.yellow}○ battery{st.reset}" if ac_online is False else f"{st.dim}unknown{st.reset}")
    turbo = f"{st.green}on{st.reset}" if pinfo.get("turbo", "1") == "1" else f"{st.dim}off{st.reset}"
    pol_str = "on" if finfo.get("auto_power_policy", "1") == "1" else "off"

    cap_raw = binfo.get("capacity")
    cap_pct = float(cap_raw) if isinstance(cap_raw, (int, float)) or (isinstance(cap_raw, str) and cap_raw.isdigit()) else None
    bat_meter = render_meter(cap_pct, width=10, style=st, warn_low=True)
    bstat_str = str(binfo.get("status", "?"))
    health_val = binfo.get("health_pct")
    health_str = f"{health_val}%" if health_val is not None else "?"

    try:
        cpu_temp_f = float(finfo.get("cpu_temp", ""))
        cpu_t_col = st.green if cpu_temp_f < 70 else (st.yellow if cpu_temp_f < 85 else st.red)
    except Exception:
        cpu_t_col = st.white
    dgpu_col = st.green if dgpu_state in ("suspended", "D3cold") else (st.yellow if dgpu_state else st.dim)

    rows = [
        ("battery", f"{bat_meter} {st.dim}({bstat_str} · {src_label}{st.dim}){st.reset}"),
        ("thresholds", f"{binfo.get('start', '?')}% – {binfo.get('stop', '?')}% {st.dim}· health {health_str} · {binfo.get('cycles', '?')} cycles{st.reset}"),
        ("power", f"{st.cyan}{pinfo.get('profile', '?')}{st.reset} · epp={st.magenta}{pinfo.get('epp', '?')}{st.reset} · gov={pinfo.get('governor', '?')} · turbo={turbo}"),
        ("thermals", f"cpu {finfo.get('cpu_mhz', '?')}mhz @ {cpu_t_col}{finfo.get('cpu_temp', '?')}°c{st.reset} · nvme {finfo.get('nvme_temp', '?')}°c"),
        ("fan", f"{st.cyan}{finfo.get('fan_rpm', '?')} rpm{st.reset} ({finfo.get('curve_profile', '?')} · ac/bat={pol_str})"),
        ("gpus", f"{gpus} detected · dgpu={dgpu_col}{dgpu_state or 'n/a'}{st.reset} ({dgpu_ctrl or 'n/a'}) · {st.dim}{pinfo.get('backend', '?')}{st.reset}"),
    ]
    lines = render_kv_tree(rows, key_width=13, style=st)
    cols, _ = term_size()
    print("\n".join(render_box(lines, width=min(cols, 96), title=f"{st.cyan}{st.bold}󰁹 pwr · power & thermals{st.reset}", style=st, border_color=st.cyan)))


def _print_help() -> None:
    from _cli_ui import get_style, render_help_box
    st = get_style()
    sections = [
        ("inspection & live watch", [
            ("pwr [status] [--json]", "show battery, power profile, clocks, fan & gpu state"),
            ("pwr watch [sec]", "live refreshing thermal & power dashboard"),
            ("pwr ac [--json]", "check ac vs battery online state"),
            ("pwr probe", "raw k=v telemetry (for quickshell)"),
        ]),
        ("tuning & hardware control", [
            ("pwr profile <perf|bal|saver>", "switch acpi / power-profiles-daemon profile"),
            ("pwr epp <policy>", "set intel_pstate energy performance preference"),
            ("pwr turbo <on|off>", "toggle intel_pstate cpu turbo boost"),
            ("pwr thresholds <start> <stop>", "set thinkpad battery charge thresholds"),
            ("pwr dgpu [status|auto|on]", "inspect or toggle discrete gpu runtime pm"),
            ("pwr fan <curve|level|...>", "forward curve/level/watchdog commands to fanctl"),
        ]),
    ]
    print("\n".join(render_help_box(
        "pwr",
        "thinkpad battery, cpu & fan controller",
        sections,
        icon="󰁹",
        max_width=92,
        border_color=st.cyan,
        style=st,
    )))


def main() -> None:
    args = sys.argv[1:]
    if "--kv" in args and not any(a in ("-h", "--help", "help", "--pretty", "--json") for a in args):
        clean = [a for a in args if a not in ("--kv", "--no-color")]
        if not clean or clean[0].lower() == "probe":
            probe_battery()
            return

    from _cli_ui import is_pretty_cli
    import time
    if any(a in ("-h", "--help", "help") for a in args):
        _print_help()
        return

    as_json = "--json" in args
    clean_args = [a for a in args if a not in ("--json", "--pretty", "--kv", "--no-color")]
    pretty = is_pretty_cli(sys.argv, ("pwr", "battery"), raw_cmds=("probe", "set-profile", "set-epp", "set-turbo", "set-thresholds", "fan-curve", "fan-level", "fan-unstick", "fan-watchdog", "fan-policy", "dgpu", "ac"))

    if not clean_args:
        if pretty:
            _pretty_status(as_json=as_json)
        else:
            probe_battery()
        return

    cmd = clean_args[0].lower()
    if cmd == "status":
        _pretty_status(as_json=as_json)
    elif cmd == "ac":
        ac_on = _detect_ac_online()
        if as_json:
            print(json.dumps({"ac_online": ac_on}))
        else:
            print("ac" if ac_on else ("bat" if ac_on is False else "unknown"))
    elif cmd == "dgpu":
        run_dgpu_action(clean_args[1] if len(clean_args) > 1 else "status", as_json=as_json)
    elif cmd == "watch":
        interval = float(clean_args[1]) if len(clean_args) > 1 else 1.5
        try:
            while True:
                sys.stdout.write("\033[H\033[J")
                _pretty_status(as_json=False)
                time.sleep(interval)
        except KeyboardInterrupt:
            print()
    elif cmd == "probe":
        probe_battery()
    elif cmd in ("set-profile", "profile") and len(clean_args) >= 2:
        set_profile(clean_args[1])
    elif cmd in ("set-epp", "epp") and len(clean_args) >= 2:
        set_epp(clean_args[1])
    elif cmd in ("set-turbo", "turbo") and len(clean_args) >= 2:
        val = "1" if clean_args[1].lower() in ("1", "true", "on", "enable") else ("0" if clean_args[1].lower() in ("0", "false", "off", "disable") else clean_args[1])
        set_turbo(val)
    elif cmd in ("set-thresholds", "thresholds") and len(clean_args) >= 3:
        set_thresholds(clean_args[1], clean_args[2])
    elif cmd == "fan" and len(clean_args) >= 2:
        sub = clean_args[1].lower()
        run_fan_action(sub, clean_args[2] if len(clean_args) > 2 else "")
    elif cmd == "fan-curve" and len(clean_args) >= 2:
        run_fan_action("curve", clean_args[1])
    elif cmd == "fan-level" and len(clean_args) >= 2:
        run_fan_action("level", clean_args[1])
    elif cmd == "fan-unstick":
        run_fan_action("unstick")
    elif cmd == "fan-watchdog" and len(clean_args) >= 2:
        run_fan_action("watchdog", clean_args[1])
    elif cmd == "fan-policy" and len(clean_args) >= 2:
        run_fan_action("policy", clean_args[1])
    else:
        print(f"error=unknown command or missing args: {' '.join(clean_args)}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
