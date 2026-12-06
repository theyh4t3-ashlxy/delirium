pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

QtObject {
    id: root

    property var _rawNotifs: ({})
    property var _dismissedIds: ({})
    property var _closedObjs: new WeakSet()
    property var _hookedObjs: new WeakSet()
    property bool _replayingReload: true
    property int dndRemainingSec: 0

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
        if (!notification || root._hookedObjs.has(notification)) return;
        root._hookedObjs.add(notification);
        try {
            if (notification.closed && typeof notification.closed.connect === "function") {
                notification.closed.connect(function(_reason) {
                    root._closedObjs.add(notification);
                    if (nid !== undefined && nid !== null && root._rawNotifs[nid] === notification) {
                        delete root._rawNotifs[nid];
                    }
                });
            }
        } catch (e) {}
    }

    function _closeRawNotification(notification): void {
        if (!notification) return;
        const alreadyClosed = root._closedObjs.has(notification);
        root._closedObjs.add(notification);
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
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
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
                    root._closedObjs.add(n);
                    try { n.tracked = false; } catch (e) {}
                } else {
                    root._hookClosed(n, nid);
                    if (hasId) root._rawNotifs[nid] = n;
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
                    root._closedObjs.add(notification);
                    try { notification.tracked = false; } catch (e) {}
                } else {
                    root._closeRawNotification(notification);
                }
                return;
            }
            root._hookClosed(notification, nid);
            notification.tracked = true;
            if (hasId) {
                root._rawNotifs[nid] = notification;
            }
            return;
        }

        // track so our notification center widget doesn't have amnesia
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
        if (img.startsWith("image://") || img.startsWith("file://")) return img;
        if (img.startsWith("/")) return "file://" + img;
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

        const uniqueTargets = new Set();
        try {
            const notifs = notifServer.trackedNotifications?.values
                ? [...notifServer.trackedNotifications.values]
                : (Array.isArray(notifServer.trackedNotifications) ? notifServer.trackedNotifications : []);
            for (const n of notifs) {
                try {
                    if (n && n.id === id) uniqueTargets.add(n);
                } catch (e) {}
            }
        } catch (e) {}

        if (root._rawNotifs && root._rawNotifs[id]) {
            uniqueTargets.add(root._rawNotifs[id]);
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
        const uniqueTargets = new Set();
        try {
            const notifs = notifServer.trackedNotifications?.values
                ? [...notifServer.trackedNotifications.values]
                : (Array.isArray(notifServer.trackedNotifications) ? notifServer.trackedNotifications : []);
            for (const n of notifs) {
                if (!n) continue;
                uniqueTargets.add(n);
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
                if (raw) uniqueTargets.add(raw);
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
