import sys
import json
import time
import signal
import threading
from gi.repository import GLib, Gio

from fanctl.config import DBUS_NAME, DBUS_PATH, DBUS_XML
from fanctl.hardware import HardwareController
from fanctl.curve import CurveController
from fanctl.watchdog import UnstickEngine

OVERHEAT_TRIGGER_C = 92.0
OVERHEAT_CLEAR_C = 85.0


class FanDaemon:
    def __init__(self):
        self.hardware = HardwareController()
        self.curve = CurveController()
        self.unstick = UnstickEngine(self.hardware)

        self._state_lock = threading.Lock()
        self.mode = "curve"
        self._overheat_active = False
        self.auto_unstick = True
        self.auto_power_policy = True
        self._last_ac_state = None
        self._last_warn_ts = 0.0
        self.running = True
        self.loop = None
        self.cached_status = {
            "temp": 45.0,
            "max_temp": 45.0,
            "package_temp": 45.0,
            "core_temps": [],
            "nvme_temps": [],
            "gpu_temp": None,
            "speed_rpm": 0,
            "level": "auto",
            "mode": "curve",
            "curve_profile": "balanced",
            "cpu_mhz": 0,
            "cpu_min_mhz": 0,
            "cpu_max_mhz": 0,
            "is_locked": False,
            "load_1m": 0.0,
            "auto_unstick": True,
            "is_shocking": False,
            "ac_online": True,
            "auto_power_policy": True,
            "dgpu_state": "",
            "dgpu_control": "",
            "dgpu_autosuspend_ms": None,
        }

        if not self.hardware.check_fan_support():
            print("[FATAL] /proc/acpi/ibm/fan missing! check thinkpad_acpi fan_control=1")
            sys.exit(1)

        # daemon loop running in background
        self.worker_thread = threading.Thread(target=self._monitor_loop, daemon=True)
        self.worker_thread.start()

    def _restore_mode(self):
        # bring fan back to whatever mode user picked before shock
        with self._state_lock:
            if self.mode == "curve":
                target = self.curve.calculate_target_level(self.cached_status.get("temp", 50.0))
            else:
                target = self.mode
        self.hardware.write_fan_level(target)

    def _apply_power_source_policy(self, ac_online: bool | None) -> None:
        if ac_online is None:
            return
        with self._state_lock:
            if not self.auto_power_policy or self._last_ac_state == ac_online:
                return
            self._last_ac_state = ac_online
            target_curve = "balanced" if ac_online else "quiet"
            if self.curve.get_profile() != target_curve:
                self.curve.set_profile(target_curve)
        self.hardware.tune_dgpu_runtime_pm(5000 if ac_online else 1500, control="auto")

    def _monitor_loop(self):
        while self.running:
            try:
                sensors = self.hardware.read_sensors()
                cpu_freq = self.hardware.read_cpu_frequencies()
                fan_info = self.hardware.read_fan_status()
                ac_online = self.hardware.read_ac_online()
                self._apply_power_source_policy(ac_online)
                dgpu = self.hardware.read_dgpu_status()

                cpu_temp = sensors.get("cpu_temp", 45.0)
                max_temp = max(cpu_temp, sensors.get("max_temp", cpu_temp))
                on_battery = (ac_online is False)

                is_shocking = self.unstick.is_shocking
                target_level = None
                run_unstick = False
                overheat_entered = False
                if not is_shocking:
                    with self._state_lock:
                        if max_temp >= OVERHEAT_TRIGGER_C:
                            if not self._overheat_active:
                                overheat_entered = True
                            self._overheat_active = True
                        elif self._overheat_active and max_temp <= OVERHEAT_CLEAR_C:
                            self._overheat_active = False
                        if self._overheat_active:
                            target_level = "full-speed"
                        elif self.mode == "curve":
                            target_level = self.curve.calculate_target_level(cpu_temp)
                        run_unstick = self.auto_unstick

                    if overheat_entered:
                        print(f"[WARN] overheat override active ({max_temp:.1f}C): forcing full-speed", file=sys.stderr, flush=True)

                    if target_level is not None and fan_info.get("level") != target_level:
                        self.hardware.write_fan_level(target_level)

                    if run_unstick:
                        self.unstick.evaluate(cpu_freq, restore_callback=self._restore_mode, on_battery=on_battery)

                with self._state_lock:
                    self.cached_status = {
                        "temp": cpu_temp,
                        "max_temp": sensors.get("max_temp", cpu_temp),
                        "package_temp": sensors.get("package_temp", cpu_temp),
                        "core_temps": sensors.get("core_temps", []),
                        "nvme_temps": sensors.get("nvme_temps", []),
                        "gpu_temp": sensors.get("gpu_temp"),
                        "speed_rpm": fan_info.get("speed_rpm", 0),
                        "level": fan_info.get("level", "unknown"),
                        "mode": self.mode,
                        "curve_profile": self.curve.get_profile(),
                        "cpu_mhz": cpu_freq.get("avg_mhz", 0),
                        "cpu_min_mhz": cpu_freq.get("min_mhz", 0),
                        "cpu_max_mhz": cpu_freq.get("max_mhz", 0),
                        "is_locked": cpu_freq.get("is_locked", False),
                        "load_1m": cpu_freq.get("load_1m", 0.0),
                        "auto_unstick": self.auto_unstick,
                        "is_shocking": self.unstick.is_shocking,
                        "ac_online": ac_online,
                        "auto_power_policy": self.auto_power_policy,
                        "dgpu_state": dgpu.get("runtime_status", ""),
                        "dgpu_control": dgpu.get("control", ""),
                        "dgpu_autosuspend_ms": dgpu.get("autosuspend_ms"),
                    }
            except Exception as e:
                now = time.time()
                if now - self._last_warn_ts >= 30.0:
                    self._last_warn_ts = now
                    print(f"[WARN] fanctl monitor blip: {e}", file=sys.stderr, flush=True)

            time.sleep(1.0)

    def set_level(self, level: str) -> bool:
        with self._state_lock:
            overheat = self._overheat_active
        if overheat and level not in ("full-speed", "disengaged", "curve"):
            return False

        if level == "curve":
            with self._state_lock:
                self.mode = "curve"
                self.curve.reset()
                target = "full-speed" if self._overheat_active else self.curve.calculate_target_level(self.cached_status.get("temp", 50.0))
            self.hardware.write_fan_level(target)
            return True

        res = self.hardware.write_fan_level(level)
        if res:
            with self._state_lock:
                self.mode = level
        return res

    def get_status_json(self) -> str:
        with self._state_lock:
            return json.dumps(self.cached_status)

    def enable_auto_unstick(self, enable: bool) -> bool:
        with self._state_lock:
            self.auto_unstick = enable
        return True

    def trigger_unstick(self) -> bool:
        return self.unstick.trigger_unstick(restore_callback=self._restore_mode)

    def set_curve_profile(self, profile: str) -> bool:
        target = None
        with self._state_lock:
            res = self.curve.set_profile(profile)
            if res and self.mode == "curve":
                target = self.curve.calculate_target_level(self.cached_status.get("temp", 50.0))
        if target is not None:
            self.hardware.write_fan_level(target)
        return res

    def get_curve_profile(self) -> str:
        with self._state_lock:
            return self.curve.get_profile()

    def set_auto_power_policy(self, enable: bool) -> bool:
        should_apply = False
        with self._state_lock:
            self.auto_power_policy = bool(enable)
            if self.auto_power_policy:
                self._last_ac_state = None
                should_apply = True
        if should_apply:
            ac_online = self.hardware.read_ac_online()
            self._apply_power_source_policy(ac_online)
        return True

    def get_auto_power_policy(self) -> bool:
        with self._state_lock:
            return bool(self.auto_power_policy)

    def handle_method_call(self, conn, sender, object_path, interface_name, method_name, parameters, invocation):
        try:
            args = parameters.unpack()

            if method_name == "SetLevel":
                level = str(args[0])
                res = self.set_level(level)
                invocation.return_value(GLib.Variant("(b)", (res,)))

            elif method_name == "GetStatus":
                status_json = self.get_status_json()
                invocation.return_value(GLib.Variant("(s)", (status_json,)))

            elif method_name == "EnableAutoUnstick":
                val = bool(args[0])
                res = self.enable_auto_unstick(val)
                invocation.return_value(GLib.Variant("(b)", (res,)))

            elif method_name == "TriggerUnstick":
                res = self.trigger_unstick()
                invocation.return_value(GLib.Variant("(b)", (res,)))

            elif method_name == "SetCurveProfile":
                profile = str(args[0])
                res = self.set_curve_profile(profile)
                invocation.return_value(GLib.Variant("(b)", (res,)))

            elif method_name == "GetCurveProfile":
                prof = self.get_curve_profile()
                invocation.return_value(GLib.Variant("(s)", (prof,)))

            elif method_name == "SetAutoPowerPolicy":
                res = self.set_auto_power_policy(bool(args[0]))
                invocation.return_value(GLib.Variant("(b)", (res,)))

            elif method_name == "GetAutoPowerPolicy":
                invocation.return_value(GLib.Variant("(b)", (self.get_auto_power_policy(),)))

            else:
                invocation.return_dbus_error("org.freedesktop.DBus.Error.UnknownMethod", f"unknown method: {method_name}")
        except Exception as exc:
            invocation.return_dbus_error("org.thinkpad.FanControl.Error", str(exc))

def on_bus_acquired(conn, name, daemon):
    node_info = Gio.DBusNodeInfo.new_for_xml(DBUS_XML)
    conn.register_object(
        DBUS_PATH,
        node_info.interfaces[0],
        daemon.handle_method_call,
        None,
        None,
    )
    print(f"[READY] registered {name} on system dbus. fan curves and ec watchdog active.")

def main():
    daemon = FanDaemon()
    loop = GLib.MainLoop()
    daemon.loop = loop
    cleaned = {"done": False}

    def _cleanup():
        if cleaned["done"]:
            return
        cleaned["done"] = True
        daemon.running = False
        if daemon.worker_thread.is_alive():
            daemon.worker_thread.join(timeout=1.5)
        daemon.hardware.write_fan_level("auto")

    def _sig_handler(_sig, _frame):
        # never acquire locks or touch hardware inside a signal handler
        daemon.running = False
        GLib.idle_add(loop.quit)

    signal.signal(signal.SIGINT, _sig_handler)
    signal.signal(signal.SIGTERM, _sig_handler)

    Gio.bus_own_name(
        Gio.BusType.SYSTEM,
        DBUS_NAME,
        Gio.BusNameOwnerFlags.NONE,
        lambda conn, name: on_bus_acquired(conn, name, daemon),
        None,
        lambda conn, name: print("[FATAL] lost dbus name") or sys.exit(1),
    )

    try:
        loop.run()
    except KeyboardInterrupt:
        pass
    finally:
        _cleanup()

if __name__ == "__main__":
    main()
