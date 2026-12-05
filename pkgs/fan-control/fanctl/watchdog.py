import time
import threading
from fanctl.hardware import HardwareController

class UnstickEngine:
    def __init__(self, hardware: HardwareController):
        self.hardware = hardware
        self._lock = threading.Lock()
        self.is_shocking = False
        self.last_shock_time = 0.0
        self.shock_cooldown = 30.0
        self.locked_streak = 0

    def trigger_unstick(self, restore_callback=None) -> bool:
        with self._lock:
            if self.is_shocking:
                return False
            self.is_shocking = True

        def _shock_worker():
            try:
                # blast ec with full power to break bd prochot lock
                self.hardware.write_fan_level("full-speed")
                time.sleep(2.5)
                self.hardware.write_fan_level("7")
                time.sleep(1.0)
            finally:
                self.last_shock_time = time.time()
                self.is_shocking = False
                self.locked_streak = 0
                if restore_callback:
                    restore_callback()

        t = threading.Thread(target=_shock_worker, daemon=True)
        t.start()
        return True

    def evaluate(self, cpu_stats: dict, restore_callback=None, on_battery: bool = False) -> bool:
        # waking up the cpu from its 400mhz coma only if genuinely stuck
        if self.is_shocking:
            return False

        cooldown = 60.0 if on_battery else self.shock_cooldown
        load_gate = 0.65 if on_battery else 0.35

        now = time.time()
        if (now - self.last_shock_time) < cooldown:
            return False

        is_locked = cpu_stats.get("is_locked", False)
        load_1m = cpu_stats.get("load_1m", 0.0)

        # idle alder lake cores sit at 400mhz when you aren't doing anything
        # raise load gate on battery so brief idle dips do not spin fans needlessly
        if is_locked and load_1m >= load_gate:
            self.locked_streak += 1
        else:
            self.locked_streak = max(0, self.locked_streak - 1)

        # require 4 consecutive seconds of 400mhz throttling under load
        if self.locked_streak >= 4:
            return self.trigger_unstick(restore_callback)

        return False
