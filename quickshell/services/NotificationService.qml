pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

QtObject {
    id: root

    property var _rawNotifs: ({})
    property var _dismissedIds: ({})
    property var _closedIds: ({})
    property var _hookedIds: ({})
    property bool _replayingReload: true
    property int dndRemainingSec: 0

    function _trimClosedIds(): void {
        const keys = Object.keys(root._closedIds);
        if (keys.length <= 300) return;
        const drop = keys.length - 200;
        for (let i = 0; i < drop; ++i) {
            delete root._closedIds[keys[i]];
        }
    }

    property Timer dndCountdownTimer: Timer {
        interval: 1000
        repeat: true
        running: root.dndRemainingSec > 0 && Boolean(Settings?.dnd ?? false)
        onTriggered: {
            if (root.dndRemainingSec > 1) {
                root.dndRemainingSec -= 1;
            } else {
                root.dndRemainingSec = 0;
                if (Settings) {
                    Settings._suppressNextDndOsd = true;
                    Settings.dnd = false;
                }
            }
        }
    }

    function setDndForMinutes(minutes: int): void {
        if (!Settings) return;
        if (minutes <= 0) {
            dndRemainingSec = 0;
            Settings.dnd = false;
        } else {
            dndRemainingSec = minutes * 60;
            Settings.dnd = true;
        }
    }

    property PersistentProperties persist: PersistentProperties {
        id: notifPersist
        reloadableId: "qsNotificationServiceState"
        property var expiredIds: ({})
        property var dismissedIds: ({})
    }

    property Timer _replayTimer: Timer {
        interval: 500
        running: true
        repeat: false
        onTriggered: root._replayingReload = false
    }

    function _hookClosed(notification, nid): void {
        if (!notification) return;
        const hasId = nid !== undefined && nid !== null;
        const key = hasId ? String(nid) : "";
        if (key !== "" && root._hookedIds[key] && root._rawNotifs[nid] === notification) return;
        if (key !== "") root._hookedIds[key] = true;
        try {
            if (notification.closed && typeof notification.closed.connect === "function") {
                notification.closed.connect(function(_reason) {
                    if (key !== "") {
                        root._closedIds[key] = true;
                        delete root._hookedIds[key];
                        root._trimClosedIds();
                    }
                    if (hasId && root._rawNotifs[nid] === notification) {
                        delete root._rawNotifs[nid];
                    }
                });
            }
        } catch (e) {}
    }

    function _closeRawNotification(notification): void {
        if (!notification) return;
        let nid = null;
        try { nid = notification.id; } catch (e) { return; }
        const hasId = nid !== undefined && nid !== null;
        const key = hasId ? String(nid) : "";
        const alreadyClosed = key !== "" && Boolean(root._closedIds[key]);
        if (key !== "") {
            root._closedIds[key] = true;
            delete root._hookedIds[key];
            if (root._rawNotifs && root._rawNotifs[nid] === notification) {
                delete root._rawNotifs[nid];
            }
            root._trimClosedIds();
        }
        if (!alreadyClosed && typeof notification.dismiss === "function") {
            try { notification.dismiss(); } catch (e) {}
        }
        try { notification.tracked = false; } catch (e) {}
    }

    property NotificationServer server: NotificationServer {
        id: notifServer

        // telling dbus we are not living in the stone age
        actionsSupported: true
        actionIconsSupported: true
        bodyMarkupSupported: false
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        imageSupported: true
        persistenceSupported: true

        onNotification: (notification) => root.handleIncomingNotification(notification)
    }

    Component.onCompleted: {
        try {
            const existing = notifServer.trackedNotifications?.values
                ? [...notifServer.trackedNotifications.values]
                : (Array.isArray(notifServer.trackedNotifications) ? notifServer.trackedNotifications : []);
            for (const n of existing) {
                if (!n) continue;
                const nid = n.id;
                const hasId = nid !== undefined && nid !== null;
                if (hasId && ((notifPersist.dismissedIds && notifPersist.dismissedIds[nid]) || root._dismissedIds[nid])) {
                    root._closedIds[String(nid)] = true;
                    delete root._hookedIds[String(nid)];
                    try { n.tracked = false; } catch (e) {}
                } else {
                    if (hasId) root._rawNotifs[nid] = n;
                    root._hookClosed(n, nid);
                }
            }
        } catch (e) {}
    }

    function handleIncomingNotification(notification): void {
        if (!notification) return;
        const nid = notification.id;
        const hasId = nid !== undefined && nid !== null;
        const wasExpired = hasId && Boolean(notifPersist.expiredIds && notifPersist.expiredIds[nid]);
        const wasDismissed = hasId && Boolean(notifPersist.dismissedIds && notifPersist.dismissedIds[nid]);
        const isReloadReplay = Boolean(notification.lastGeneration) || root._replayingReload;

        // when quickshell hot-reloads, NotificationServer replays trackedNotifications;
        // keep previously expired ones in bell history without re-popping toasts, and purge dismissed ones safely
        if (isReloadReplay && (wasExpired || wasDismissed)) {
            if (wasDismissed) {
                if (notification.lastGeneration) {
                    if (hasId) {
                        root._closedIds[String(nid)] = true;
                        delete root._hookedIds[String(nid)];
                    }
                    try { notification.tracked = false; } catch (e) {}
                } else {
                    root._closeRawNotification(notification);
                }
                return;
            }
            if (hasId) root._rawNotifs[nid] = notification;
            root._hookClosed(notification, nid);
            notification.tracked = true;
            return;
        }

        // track so our notification center widget doesn't have amnesia
        if (hasId) {
            const key = String(nid);
            delete root._closedIds[key];
            if (root._rawNotifs[nid] !== notification) {
                delete root._hookedIds[key];
                root._rawNotifs[nid] = notification;
            }
        }
        root._hookClosed(notification, nid);
        notification.tracked = true;
        if (hasId) {
            delete root._dismissedIds[nid];
            if (notifPersist.expiredIds && notifPersist.expiredIds[nid]) {
                let nextExp = Object.assign({}, notifPersist.expiredIds);
                delete nextExp[nid];
                notifPersist.expiredIds = nextExp;
            }
            if (notifPersist.dismissedIds && notifPersist.dismissedIds[nid]) {
                let nextDis = Object.assign({}, notifPersist.dismissedIds);
                delete nextDis[nid];
                notifPersist.dismissedIds = nextDis;
            }
            root._rawNotifs[nid] = notification;
        }
        const safeNotif = root.sanitize(notification);
        root.notificationReceived(safeNotif);
    }

    signal notificationReceived(var notification)
    signal notificationDismissed(var id)
    signal allCleared()
    signal toggleRequested()
    signal openRequested()
    signal closeRequested()

    function normalizeImageUri(img: string): string {
        if (!img || typeof img !== "string") return "";
        if (img.startsWith("image://icon/") || img.startsWith("file:///")) return img;
        if (img.startsWith("/")) return "file://" + img.split("/").map(encodeURIComponent).join("/");
        return "";
    }

    function sanitize(notification): var {
        if (!notification) return null;

        let safeActions = [];
        try {
            if (notification.actions) {
                for (let i = 0; i < notification.actions.length; ++i) {
                    const act = notification.actions[i];
                    if (act) {
                        safeActions.push({
                            id: act.id ?? "",
                            text: act.text ?? "",
                            invoke: function() {
                                try {
                                    if (typeof act.invoke === "function") act.invoke();
                                } catch (e) {}
                            }
                        });
                    }
                }
            }
        } catch (e) {}

        const notifId = notification.id ?? Date.now();

        return {
            __sanitized: true,
            id: notifId,
            summary: String(notification.summary ?? ""),
            body: String(notification.body ?? ""),
            appName: String(notification.appName ?? "system"),
            desktopEntry: String(notification.desktopEntry ?? ""),
            appIcon: String(notification.appIcon ?? ""),
            urgency: Number(notification.urgency ?? 1),
            expireTimeout: Number(notification.expireTimeout ?? -1),
            resident: Boolean(notification.resident ?? false),
            image: root.normalizeImageUri(String(notification.image ?? "")),
            actions: safeActions,
            _entered: false,
            _elapsedMs: 0,
            dismiss: function() {
                root.dismiss(notifId);
            }
        };
    }

    function markExpired(id): void {
        if (id === undefined || id === null) return;
        let next = Object.assign({}, notifPersist.expiredIds || {});
        next[id] = true;
        notifPersist.expiredIds = next;
    }

    function dismiss(id): void {
        if (id === undefined || id === null) return;
        if (root._dismissedIds[id]) return;
        root._dismissedIds[id] = true;
        let nextDis = Object.assign({}, notifPersist.dismissedIds || {});
        nextDis[id] = true;
        notifPersist.dismissedIds = nextDis;
        if (notifPersist.expiredIds && notifPersist.expiredIds[id]) {
            let nextExp = Object.assign({}, notifPersist.expiredIds);
            delete nextExp[id];
            notifPersist.expiredIds = nextExp;
        }

        const uniqueTargets = [];
        try {
            const notifs = notifServer.trackedNotifications?.values
                ? [...notifServer.trackedNotifications.values]
                : (Array.isArray(notifServer.trackedNotifications) ? notifServer.trackedNotifications : []);
            for (const n of notifs) {
                try {
                    if (n && n.id === id && uniqueTargets.indexOf(n) === -1) uniqueTargets.push(n);
                } catch (e) {}
            }
        } catch (e) {}

        if (root._rawNotifs && root._rawNotifs[id]) {
            const raw = root._rawNotifs[id];
            if (uniqueTargets.indexOf(raw) === -1) uniqueTargets.push(raw);
            delete root._rawNotifs[id];
        }

        for (const n of uniqueTargets) {
            root._closeRawNotification(n);
        }

        root.notificationDismissed(id);
    }

    function toggle() {
        root.toggleRequested();
    }

    function open() {
        root.openRequested();
    }

    function close() {
        root.closeRequested();
    }

    readonly property var trackedNotifications: notifServer.trackedNotifications

    // nuking every active notification cleanly without double-closing destroyed objects
    function clearAll() {
        let nextDis = Object.assign({}, notifPersist.dismissedIds || {});
        const uniqueTargets = [];
        try {
            const notifs = notifServer.trackedNotifications?.values
                ? [...notifServer.trackedNotifications.values]
                : (Array.isArray(notifServer.trackedNotifications) ? notifServer.trackedNotifications : []);
            for (const n of notifs) {
                if (!n) continue;
                if (uniqueTargets.indexOf(n) === -1) uniqueTargets.push(n);
                try {
                    if (n.id !== undefined && n.id !== null) {
                        root._dismissedIds[n.id] = true;
                        nextDis[n.id] = true;
                    }
                } catch (e) {}
            }
            for (const key of Object.keys(root._rawNotifs)) {
                const raw = root._rawNotifs[key];
                root._dismissedIds[key] = true;
                nextDis[key] = true;
                if (raw && uniqueTargets.indexOf(raw) === -1) uniqueTargets.push(raw);
            }
            for (const n of uniqueTargets) {
                root._closeRawNotification(n);
            }
        } catch (e) {}
        notifPersist.dismissedIds = nextDis;
        notifPersist.expiredIds = {};
        root._rawNotifs = {};
        root.allCleared();
    }
}
