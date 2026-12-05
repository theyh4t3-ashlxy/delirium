pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.UPower

QtObject {
    id: root

    property bool enabled: true
    readonly property bool onBattery: Boolean(UPower.onBattery)
    readonly property real activeScale: {
        if (!onBattery || !(Settings?.idleBatteryAware ?? true)) return 1.0;
        const raw = Number(Settings?.idleBatteryScale);
        const safe = Number.isFinite(raw) ? raw : 0.5;
        return Math.max(0.25, Math.min(1.0, safe));
    }
    readonly property string sessionScriptPath: decodeURIComponent(Qt.resolvedUrl("../scripts/session.py").toString().replace(/^file:\/\//, ""))

    function scaledTimeout(rawSec, minSec) {
        return Math.max(minSec, Math.round(rawSec * activeScale));
    }

    onEnabledChanged: {
        if (!root.enabled) {
            Quickshell.execDetached(["brightnessctl", "-r"]);
        }
        if (typeof Settings !== "undefined" && Settings?._initialized) {
            Settings.requestOsdShow(
                "caffeine",
                Theme.iconCoffee,
                root.enabled ? 0 : 100,
                root.enabled ? "off" : "awake",
                root.enabled ? "system auto-sleep enabled" : "sleep inhibited (caffeine on)"
            );
        }
    }

    // Must be assigned to a property inside QtObject!
    property IpcHandler ipc: IpcHandler {
        target: "idle_internal"

        function toggle(): bool {
            root.enabled = !root.enabled;
            return root.enabled;
        }

        function status(): bool {
            return root.enabled;
        }

        function set(state: bool): bool {
            root.enabled = state;
            return root.enabled;
        }
    }

    // dim screen on idle
    property IdleMonitor dimMonitor: IdleMonitor {
        enabled: root.enabled && (Settings?.idleDimEnabled ?? true) && (Settings?.idleDimSeconds ?? 150) > 0
        timeout: root.scaledTimeout(Settings?.idleDimSeconds ?? 150, 10)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!root.enabled || !(Settings?.idleDimEnabled ?? true)) return;
            Quickshell.execDetached(isIdle ? ["brightnessctl", "-s", "set", "10%"] : ["brightnessctl", "-r"]);
        }
    }

    // lock screen natively via Quickshell
    property IdleMonitor lockMonitor: IdleMonitor {
        enabled: root.enabled && (Settings?.idleLockEnabled ?? true) && (Settings?.idleLockSeconds ?? 300) > 0
        timeout: root.scaledTimeout(Settings?.idleLockSeconds ?? 300, 15)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!root.enabled || !(Settings?.idleLockEnabled ?? true) || !isIdle) return;
            Quickshell.execDetached(["qs", "ipc", "call", "lock", "lock"]);
        }
    }

    // turn off monitors via native Hyprland IPC
    property IdleMonitor dpmsMonitor: IdleMonitor {
        enabled: root.enabled && (Settings?.idleDpmsEnabled ?? true) && (Settings?.idleDpmsSeconds ?? 330) > 0
        timeout: root.scaledTimeout(Settings?.idleDpmsSeconds ?? 330, 20)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!root.enabled || !(Settings?.idleDpmsEnabled ?? true)) return;

            let action = isIdle ? "disable" : "enable";
            Settings.dispatchDpms(action);
        }
    }

    // suspend system
    property IdleMonitor suspendMonitor: IdleMonitor {
        enabled: root.enabled && (Settings?.idleSuspendEnabled ?? true) && (Settings?.idleSuspendSeconds ?? 600) > 0
        timeout: root.scaledTimeout(Settings?.idleSuspendSeconds ?? 600, 30)
        respectInhibitors: true
        onIsIdleChanged: {
            if (!root.enabled || !(Settings?.idleSuspendEnabled ?? true) || !isIdle) return;
            Quickshell.execDetached(["python3", root.sessionScriptPath, "suspend"]);
        }
    }
}
