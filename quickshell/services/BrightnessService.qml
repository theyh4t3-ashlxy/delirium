pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property string device: "intel_backlight"
    property int current: 0
    property int max: 19393
    readonly property int percent: max > 0 ? Math.round((current / max) * 100) : 0

    property bool _hasMax: false
    property bool _hasCurrent: false
    property bool _ready: false
    signal brightnessChanged(int newPercent)

    readonly property string detectScript: decodeURIComponent(Qt.resolvedUrl("../scripts/detect-backlight.zsh").toString().replace(/^file:\/\//, ""))

    // detects amdgpu, intel, etc automatically
    property Process detectProc: Process {
        id: detectProc
        command: [root.detectScript]
        running: true
        stdout: SplitParser {
            onRead: data => {
                let d = data.trim();
                if (d.length > 0 && d !== root.device) {
                    root._ready = false;
                    root._hasMax = false;
                    root._hasCurrent = false;
                    root.device = d;
                }
            }
        }
    }

    property FileView maxFile: FileView {
        path: "/sys/class/backlight/" + root.device + "/max_brightness"
        printErrors: false
        onLoaded: {
            let val = parseInt(text().trim(), 10);
            if (!isNaN(val) && val > 0) {
                root.max = val;
                root._hasMax = true;
                if (root._hasCurrent && !root._ready) root._ready = true;
            }
        }
    }

    property FileView brightnessFile: FileView {
        path: "/sys/class/backlight/" + root.device + "/brightness"
        printErrors: false
        watchChanges: true
        onLoaded: {
            let val = parseInt(text().trim(), 10);
            if (!isNaN(val)) {
                let prev = root.percent;
                root.current = val;
                root._hasCurrent = true;
                if (root._ready && root._hasMax && root.max > 1) {
                    let next = Math.round((val / root.max) * 100);
                    if (next !== prev) {
                        root.brightnessChanged(next);
                    }
                } else if (root._hasMax && root.max > 1) {
                    root._ready = true;
                }
            }
        }
        onFileChanged: reload()
    }

    function setBrightnessPercent(pct) {
        let clamped = Math.max(1, Math.min(100, Math.round(pct)));
        Quickshell.execDetached(["brightnessctl", "set", clamped + "%"]);
    }

    function setBrightness(pct) {
        setBrightnessPercent(pct);
    }

    function step(delta: int): void {
        let next = Math.max(1, Math.min(100, root.percent + delta));
        setBrightnessPercent(next);
    }
}
