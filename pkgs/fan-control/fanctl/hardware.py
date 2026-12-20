import os
import re
import glob
import threading
from fanctl.config import PROC_FAN

class HardwareController:
    def __init__(self):
        # if this lock dies the whole kernel is next
        self.lock = threading.Lock()
        self._cache_tick = 0
        self._hwmon_inputs: list[tuple[str, str, str]] = []
        self._cpufreq_paths: list[str] = []
        self._ac_online_paths: list[str] = []
        self._dgpu_dev: str | None = None
        self._dgpu_driver: str = ""
        self._dgpu_probed = False

    def _refresh_sysfs_cache(self, force: bool = False) -> None:
        if not force and self._cache_tick > 0 and (self._cache_tick % 60) != 0:
            self._cache_tick += 1
            return
        self._cache_tick += 1

        inputs: list[tuple[str, str, str]] = []
        for hwmon_dir in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
            name_file = os.path.join(hwmon_dir, "name")
            name = ""
            if os.path.exists(name_file):
                try:
                    with open(name_file, "r") as f:
                        name = f.read().strip()
                except Exception:
                    pass
            # skip GPU hwmons (especially nouveau) so 1s polling never wakes dGPU from D3cold
            if name in ("nouveau", "nvidia", "amdgpu"):
                continue
            for temp_input in sorted(glob.glob(os.path.join(hwmon_dir, "temp*_input"))):
                label_file = temp_input.replace("_input", "_label")
                label = ""
                if os.path.exists(label_file):
                    try:
                        with open(label_file, "r") as f:
                            label = f.read().strip()
                    except Exception:
                        pass
                inputs.append((name, label, temp_input))
        self._hwmon_inputs = inputs

        self._cpufreq_paths = sorted(glob.glob("/sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq"))

        ac_paths: list[str] = []
        for ps_dir in sorted(glob.glob("/sys/class/power_supply/*")):
            try:
                with open(os.path.join(ps_dir, "type"), "r") as f:
                    if f.read().strip() == "Mains":
                        ac_paths.append(os.path.join(ps_dir, "online"))
            except OSError:
                continue
        self._ac_online_paths = ac_paths

        dgpu_dev = None
        dgpu_drv = ""
        for card in sorted(glob.glob("/sys/class/drm/card*/device")):
            if not re.fullmatch(r"card[0-9]+", os.path.basename(os.path.dirname(card))):
                continue
            try:
                with open(os.path.join(card, "vendor"), "r") as f:
                    vendor = f.read().strip().lower()
                if vendor and vendor != "0x8086":
                    dgpu_dev = os.path.realpath(card)
                    drv_link = os.path.join(dgpu_dev, "driver")
                    if os.path.islink(drv_link):
                        dgpu_drv = os.path.basename(os.path.realpath(drv_link))
                    break
            except OSError:
                continue
        self._dgpu_dev = dgpu_dev
        self._dgpu_driver = dgpu_drv
        self._dgpu_probed = True

    def check_fan_support(self) -> bool:
        return os.path.exists(PROC_FAN)

    def read_fan_status(self) -> dict:
        info = {"status": "unknown", "speed_rpm": 0, "level": "unknown"}
        if not os.path.exists(PROC_FAN):
            return info

        try:
            with open(PROC_FAN, "r") as f:
                for line in f:
                    parts = line.strip().split(":")
                    if len(parts) == 2:
                        k, v = parts[0].strip(), parts[1].strip()
                        if k == "status":
                            info["status"] = v
                        elif k == "speed":
                            try:
                                info["speed_rpm"] = int(v.split()[0])
                            except (ValueError, IndexError):
                                info["speed_rpm"] = 0
                        elif k == "level":
                            info["level"] = v
        except Exception:
            # ibm acpi being finicky as usual
            pass
        return info

    def write_fan_level(self, level: str) -> bool:
        valid = [str(i) for i in range(8)] + ["auto", "full-speed", "disengaged"]
        if level not in valid:
            return False

        with self.lock:
            try:
                with open(PROC_FAN, "w") as f:
                    f.write(f"level {level}\n")
                return True
            except Exception:
                # permissions or acpi refusing to cooperate
                return False

    def read_sensors(self) -> dict:
        self._refresh_sysfs_cache()
        cpu_temps = []
        package_temp = None
        core_temps = []
        nvme_temps = []
        gpu_temp = None

        overheat_seen = False
        stale = False
        for name, label, temp_input in self._hwmon_inputs:
            try:
                with open(temp_input, "r") as f:
                    t = float(f.read().strip()) / 1000.0
                if t >= 120:
                    overheat_seen = True
                    continue
                if t <= 0:
                    continue

                if name == "coretemp":
                    cpu_temps.append(t)
                    if "Package" in label:
                        package_temp = t
                    elif "Core" in label:
                        core_temps.append({"label": label, "temp": round(t, 1)})
                elif name == "thinkpad":
                    if label == "CPU":
                        cpu_temps.append(t)
                    elif label == "GPU":
                        gpu_temp = round(t, 1)
                elif name == "nvme":
                    nvme_label = label if label else "NVMe"
                    nvme_temps.append({"label": nvme_label, "temp": round(t, 1)})
                elif "acpitz" in name or "k10temp" in name:
                    cpu_temps.append(t)
            except FileNotFoundError:
                stale = True
            except Exception:
                pass
        if stale:
            self._refresh_sysfs_cache(force=True)

        # fail-safe thermal fallback: force high cooling on sensor failure or >=120C runaway
        if overheat_seen:
            primary_temp = 100.0
        elif package_temp is not None:
            primary_temp = package_temp
        elif cpu_temps:
            primary_temp = max(cpu_temps)
        else:
            primary_temp = 75.0

        def _core_sort_key(item: dict) -> tuple[int, str]:
            m = re.search(r"(\d+)$", item["label"])
            return (int(m.group(1)) if m else 0, item["label"])

        return {
            "cpu_temp": round(primary_temp, 1),
            "package_temp": round(package_temp, 1) if package_temp is not None else None,
            "core_temps": sorted(core_temps, key=_core_sort_key),
            "nvme_temps": nvme_temps,
            "gpu_temp": gpu_temp,
            "max_temp": round(max(cpu_temps), 1) if cpu_temps else round(primary_temp, 1),
        }

    def read_cpu_frequencies(self) -> dict:
        if not self._cpufreq_paths:
            self._refresh_sysfs_cache(force=True)
        freqs = []
        for path in self._cpufreq_paths:
            try:
                with open(path, "r") as f:
                    freqs.append(int(f.read().strip()) // 1000)
            except Exception:
                pass

        load_1m = 0.0
        try:
            with open("/proc/loadavg", "r") as f:
                load_1m = float(f.read().split()[0])
        except Exception:
            pass

        if not freqs:
            return {"avg_mhz": 0, "min_mhz": 0, "max_mhz": 0, "load_1m": load_1m, "is_locked": False}

        avg_mhz = sum(freqs) // len(freqs)
        min_mhz = min(freqs)
        max_mhz = max(freqs)
        is_locked = max_mhz <= 450

        return {
            "avg_mhz": avg_mhz,
            "min_mhz": min_mhz,
            "max_mhz": max_mhz,
            "load_1m": load_1m,
            "is_locked": is_locked,
        }

    def read_ac_online(self) -> bool | None:
        if not self._ac_online_paths:
            self._refresh_sysfs_cache(force=True)
        mains = []
        for online_path in self._ac_online_paths:
            try:
                with open(online_path, "r") as f:
                    on = f.read().strip() == "1"
                if on:
                    return True
                mains.append(on)
            except OSError:
                continue
        return any(mains) if mains else None

    def _find_dgpu_device(self) -> str | None:
        if not self._dgpu_probed:
            self._refresh_sysfs_cache(force=True)
        return self._dgpu_dev

    def read_dgpu_status(self) -> dict:
        dev = self._find_dgpu_device()
        if not dev:
            return {"pci": "", "driver": "", "runtime_status": "", "control": "", "autosuspend_ms": None}
        info = {
            "pci": os.path.basename(dev),
            "driver": self._dgpu_driver,
            "runtime_status": "",
            "control": "",
            "autosuspend_ms": None,
        }
        for key, rel in (("runtime_status", "power/runtime_status"), ("control", "power/control"), ("autosuspend_ms", "power/autosuspend_delay_ms")):
            try:
                with open(os.path.join(dev, rel), "r") as f:
                    raw = f.read().strip()
                info[key] = int(raw) if key == "autosuspend_ms" else raw
            except (OSError, ValueError):
                pass
        return info

    def tune_dgpu_runtime_pm(self, autosuspend_ms: int, control: str = "auto") -> bool:
        dev = self._find_dgpu_device()
        if not dev:
            return False
        wrote = False
        with self.lock:
            for rel, val in (("power/control", control), ("power/autosuspend_delay_ms", str(autosuspend_ms))):
                p = os.path.join(dev, rel)
                if not os.path.exists(p):
                    continue
                try:
                    with open(p, "w") as f:
                        f.write(f"{val}\n")
                    wrote = True
                except OSError:
                    pass
        return wrote
