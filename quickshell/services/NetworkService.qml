pragma Singleton
import QtQuick
import ".."
import Quickshell
import Quickshell.Networking

QtObject {
    id: root

    property bool wifiEnabled: Networking?.wifiEnabled ?? false
    onWifiEnabledChanged: {
        if (Networking && Networking.wifiEnabled !== wifiEnabled) {
            Networking.wifiEnabled = wifiEnabled;
        }
    }

    // quickshell dbus model is lazy as hell unless you listen to it
    property var _deviceList: []
    property var _networkList: []

    property Connections devConn: Connections {
        target: Networking?.devices ?? null
        function onValuesChanged() {
            root._deviceList = (Networking?.devices && Networking.devices.values) ? Networking.devices.values : [];
        }
    }

    // finding actual card without duck typing like a maniac
    readonly property WifiDevice wifiDevice: {
        for (let i = 0; i < _deviceList.length; i++) {
            const d = _deviceList[i];
            if (d && d.type === DeviceType.Wifi) return d;
        }
        return null;
    }

    onWifiDeviceChanged: {
        if (wifiDevice) {
            wifiDevice.scannerEnabled = true;
            root._networkList = (wifiDevice.networks && wifiDevice.networks.values) ? wifiDevice.networks.values : [];
        } else {
            root._networkList = [];
        }
    }

    readonly property WiredDevice wiredDevice: {
        for (let i = 0; i < _deviceList.length; i++) {
            const d = _deviceList[i];
            if (d && d.type === DeviceType.Wired) return d;
        }
        return null;
    }

    property Connections netConn: Connections {
        target: root.wifiDevice ? root.wifiDevice.networks : null
        function onValuesChanged() {
            root._networkList = (root.wifiDevice && root.wifiDevice.networks && root.wifiDevice.networks.values)
                ? root.wifiDevice.networks.values
                : [];
        }
    }

    // access point beaming photons into my head
    readonly property var connectedWifi: {
        for (let i = 0; i < _networkList.length; i++) {
            const n = _networkList[i];
            if (n && n.connected) return n;
        }
        return null;
    }

    readonly property bool isWiredConnected: wiredDevice?.hasLink ?? false
    readonly property bool isWifiConnected: (wifiDevice?.connected ?? false) || (connectedWifi !== null)
    readonly property bool isConnected: isWiredConnected || isWifiConnected

    readonly property string rawActiveSsid: {
        if (isWiredConnected) return "Ethernet";
        if (connectedWifi?.name) return connectedWifi.name;
        if (connectedWifi?.ssid) return connectedWifi.ssid;
        if (isWifiConnected) return "Wi-Fi";
        return isConnected ? "Online" : "Disconnected";
    }

    readonly property string activeSsid: {
        if (!isConnected) return "Disconnected";
        return (typeof Settings !== "undefined" && Settings && Settings.getNetworkAlias)
            ? Settings.getNetworkAlias(rawActiveSsid)
            : rawActiveSsid;
    }

    readonly property int signalStrength: {
        if (isWiredConnected) return 100;
        if (!connectedWifi) return (isWifiConnected ? 70 : 0);

        const rawSig = connectedWifi.signalStrength;
        const num = (rawSig === undefined || rawSig === null) ? NaN : Number(rawSig);
        if (!Number.isFinite(num) || num < 0) return 0;
        return Math.max(0, Math.min(100, Math.round(num <= 1.0 ? num * 100 : num)));
    }

    function toggleWifi() {
        if (Networking) Networking.wifiEnabled = !Networking.wifiEnabled;
    }

    function rescan() {
        // wake up babe new ap dropped
        if (wifiDevice) {
            wifiDevice.scannerEnabled = true;
        }
    }

    Component.onCompleted: {
        root._deviceList = (Networking?.devices && Networking.devices.values) ? Networking.devices.values : [];
        if (wifiDevice) {
            wifiDevice.scannerEnabled = true;
            root._networkList = (wifiDevice.networks && wifiDevice.networks.values) ? wifiDevice.networks.values : [];
        }
    }
}
