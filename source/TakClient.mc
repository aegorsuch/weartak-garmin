import Toybox.Communications;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

(:extendedCode)
class PhoneRelayListener extends Communications.ConnectionListener {
    var client;
    var generation as Number;

    function initialize(relayClient) {
        ConnectionListener.initialize();
        client = relayClient;
        generation = relayClient.relayGeneration;
    }

    function onComplete() as Void {
        if (generation == client.relayGeneration) { client.onRelayTransmitComplete(); }
    }

    function onError() as Void {
        if (generation == client.relayGeneration) { client.onRelayTransmitError(); }
    }

    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        if (generation == client.relayGeneration && client.relayEnabled) { client.onPhoneMessage(message); }
    }
}


(:extendedCode)
class PointReplyListener extends Communications.ConnectionListener {
    var client;
    var messageId as String;
    var attempt as Number;

    function initialize(relayClient, id as String) {
        ConnectionListener.initialize();
        client = relayClient;
        messageId = id;
        attempt = relayClient.pointReplyAttempt;
    }

    function onComplete() as Void {
        if (attempt == client.pointReplyAttempt) { client.onPointReplyComplete(messageId); }
    }

    function onError() as Void {
        if (attempt == client.pointReplyAttempt) { client.onPointReplyError(messageId); }
    }
}

class MarkerDeleteListener extends Communications.ConnectionListener {
    var client;
    var generation as Number;
    function initialize(relayClient) {
        ConnectionListener.initialize();
        client = relayClient;
        generation = client.relayGeneration;
    }
    function onComplete() as Void {}
    function onError() as Void {
        if (!client.relayEnabled || generation != client.relayGeneration) { return; }
        System.println("Garmin marker deletion handoff failed; remote deletion unconfirmed");
        WatchUi.showToast("Removed locally; remote delete unconfirmed", null);
    }
}

// Relays watch input to ATAK; server connectivity, credentials, identity, and PLI stay on the phone.
(:extendedCode)
class BloodhoundRelayListener extends Communications.ConnectionListener {
    var client;
    var generation as Number;
    var payload as Dictionary;

    function initialize(relayClient, command as Dictionary) {
        ConnectionListener.initialize();
        client = relayClient;
        generation = client.relayGeneration;
        payload = command;
    }

    function onComplete() as Void {}

    function onError() as Void {
        if (generation == client.relayGeneration) {
            client.bloodhoundSync.transportError(payload);
        }
    }
}

class RouteNavigationRelayListener extends Communications.ConnectionListener {
    var client;
    var generation as Number;
    var payload as Dictionary;
    function initialize(relayClient, command as Dictionary) {
        ConnectionListener.initialize();
        client = relayClient; generation = client.relayGeneration; payload = command;
    }
    function onComplete() as Void {}
    function onError() as Void {
        if (generation == client.relayGeneration) { client.routeNavigationSync.transportError(payload); }
    }
}

class TakClient {
    var relayEnabled as Boolean = false;
    var relayRuntimeRunning as Boolean = false;
    var status as Symbol = :idle;
    var lastResponseCode as Number?  = null;
    var lastPosition as Position.Info?  = null;
    var alerting as Boolean = false;
    var alertType as String = "Manual Alert";
    var automatedAlertUids = {};
    var automatedAlertSentAt = {};
    var automatedAlertSequence as Number = 0;
    var statusCallback as Method?  = null;
    var incomingCotCallback as Method? = null;
    var incomingRouteCallback as Method? = null;
    var incomingSourceRemovedCallback as Method? = null;
    var incomingUserLifecycleCallback as Method? = null;
    var incomingChatCallback as Method? = null;
    var channelsCallback as Method? = null;
    var phoneSettingsCallback as Method? = null;
    var watchSettingsCallback as Method? = null;
    var dataSync as DataSyncClient;
    var bloodhoundSync as BloodhoundSync;
    var routeNavigationSync as RouteNavigationSync;
    var selfStatus as SelfStatusSync;
    var lastRelayMessageType as String? = null;
    var lastRelayMessageTime as Time.Moment? = null;
    var pointReplies as OfflineRelayQueue;
    var pointReplyInFlight as String? = null;
    var pointReplySequence as Number = 0;
    var outboxTimer as Timer.Timer;
    var relayResultRequired as Boolean = false;
    var chatGroupsSupported as Boolean = false;
    var relayGeneration as Number = 0;
    var relaySession as String = "";
    var relayNegotiating as Boolean = false;
    var relayNegotiationAt as Number = 0;
    var pointReplyAttempt as Number = 0;
    var pointReplySentAt as Number = 0;
    var pointReplyRetryAt as Number = 0;
    var pointReplyRetryDelay as Number = 5000;
    var userProfileCallback as Method? = null;
    var locationRequestSequence as Number = 0;
    var phoneLocationSupported as Boolean = false;
    var markerDeleteSupported as Boolean = false;
    var unitPreferencesCallback as Method? = null;
    var relayReadyCallback as Method? = null;
    var relayStatusAccepted as Boolean = false;
    var relayReadyNotified as Boolean = false;

    function initialize() {
        selfStatus = new SelfStatusSync(self);
        dataSync = new DataSyncClient(self);
        bloodhoundSync = new BloodhoundSync();
        bloodhoundSync.sendCallback = method(:sendBloodhoundMessage);
        bloodhoundSync.reportErrorCallback = method(:reportBloodhoundError);
        routeNavigationSync = new RouteNavigationSync(bloodhoundSync);
        routeNavigationSync.sendCallback = method(:sendRouteNavigationMessage);
        pointReplies = new OfflineRelayQueue();
        var sequence = loadOfflineValue("pointReplySequence");
        if (sequence instanceof Number) { pointReplySequence = sequence; }
        pointReplies.restore(loadOfflineValue("pointReplies"), relayEpochNow());
        discardLegacyQueuedMarkerDeletes();
        if (pointReplies.expiredOnRestore > 0) {
            System.println("TAK offline events expired during restart");
        }
        savePointReplies();
        var savedAlertUids = loadOfflineValue("automatedAlertUids");
        if (savedAlertUids instanceof Dictionary) { automatedAlertUids = savedAlertUids; }
        var savedAlert = loadOfflineValue("manualAlertState");
        if (savedAlert instanceof Dictionary) {
            alerting = savedAlert.get("active") == true;
            var type = savedAlert.get("type");
            if (type instanceof String) { alertType = type; }
        }
        outboxTimer = new Timer.Timer();
        relayEnabled = loadOfflineValue("companionRelayEnabled") == true;
    }

    function startRelayRuntime() as Void {
        if (!phoneRelayAvailable()) { return; }
        outboxTimer.start(method(:flushPointReplies), 5000, true);
        var listener = new PhoneRelayListener(self);
        Communications.registerForPhoneAppMessages(listener.method(:onPhoneMessage));
    }

    function stopRelayRuntime() as Void {
        outboxTimer.stop();
        Communications.registerForPhoneAppMessages(null);
        relayRuntimeRunning = false;
    }

    function resumeRelay() as Void {
        if (relayEnabled) {
            if (!relayRuntimeRunning) { status = :idle; }
            connect();
        }
    }

    function saveRelayEnabled(enabled as Boolean) as Boolean {
        if (saveOfflineValue("companionRelayEnabled", enabled)) { return true; }
        System.println("Companion relay preference not saved; relay state unchanged");
        WatchUi.showToast(relayLabel("saveFailed"), null);
        return false;
    }

    function relayStateLabel() as String {
        var state = !relayEnabled ? Rez.Strings.LabelDisabled
            : status == :connected ? Rez.Strings.StatusConnected
            : status == :connecting ? Rez.Strings.StatusConnecting
            : status == :failed ? Rez.Strings.StatusFailed : Rez.Strings.StatusIdle;
        return WatchUi.loadResource(state);
    }

    function relayLabel(key as String) as String {
        // A localizable resource dictionary avoids the legacy 254-string-symbol limit.
        return (WatchUi.loadResource(Rez.JsonData.RelayLabels) as Dictionary).get(key) as String;
    }

    function phoneRelayAvailable() as Boolean {
        return RouteNavigation.platformPhoneRelayAvailable();
    }

    function loadOfflineValue(key as String) {
        return Application.Storage.getValue(key);
    }

    function updatePosition(info as Position.Info) as Void {
        lastPosition = info;
    }

    function sendPli(intervalSeconds as Number, callsign as String, role as String, team as String,
            heartRate as Number?, age as Number, includeBatdok as Boolean) as Void {
        var now = Time.now();
        var payload = {
            "tStart" => cotTimestamp(now),
            "tStale" => cotTimestamp(now.add(new Time.Duration(intervalSeconds * 2 + 15))),
            "callsign" => callsign,
            "role" => role,
            "team" => team,
            "age" => age,
            "includeBatdok" => includeBatdok
        };
        if (heartRate != null && !selfStatus.supported) { payload.put("hr", heartRate); }
        if (lastPosition != null && lastPosition.speed != null) {
            payload.put("speed", lastPosition.speed);
        }
        transmit("pli", payload);
    }

    function setAlerting(value as Boolean) as Void {
        if (alerting == value) {
            return;
        }
        if (!value) {
            if (!sendEmergency(:CANCEL)) { return; }
            alertType = "Manual Alert";
        }
        alerting = value;
        saveOfflineValue("manualAlertState", {"active" => alerting, "type" => alertType});
        WatchUi.requestUpdate();
    }

    function isAlerting() as Boolean {
        return alerting;
    }

    function getAlertType() as String {
        return alertType;
    }

    function activateManualAlert(type as String) as Boolean {
        if (alerting && alertType.equals(type)) { return true; }
        var previous = alertType;
        alertType = type;
        if (!sendEmergency(:ALERT)) { alertType = previous; return false; }
        alerting = true;
        saveOfflineValue("manualAlertState", {"active" => alerting, "type" => alertType});
        WatchUi.requestUpdate();
        return true;
    }

    function isConnected() as Boolean {
        return relayEnabled && status == :connected;
    }

    function connect() as Void {
        if (!relayEnabled) {
            if (!saveRelayEnabled(true)) { return; }
            relayEnabled = true;
        }
        if (status == :connecting || isConnected()) {
            return;
        }
        status = :connecting;
        relayStatusAccepted = false;
        relayReadyNotified = false;
        selfStatus.reset();
        if (unitPreferencesCallback != null) { unitPreferencesCallback.invoke(null); }
        if (incomingUserLifecycleCallback != null) { incomingUserLifecycleCallback.invoke("reset", {}); }
        bloodhoundSync.connectionChanged(false);
        routeNavigationSync.connectionChanged(false);
        chatGroupsSupported = false;
        phoneLocationSupported = false;
        markerDeleteSupported = false;
        relayGeneration++;
        pointReplyAttempt++;
        pointReplyInFlight = null;
        relaySession = relayEpochNow().toString() + "-" + relayNow().toString() + "-" + relayGeneration.toString();
        bloodhoundSync.relaySession = relaySession;
        routeNavigationSync.relaySession = relaySession;
        relayNegotiating = true;
        relayNegotiationAt = relayNow();
        pointReplyRetryAt = 0;
        if (relayRuntimeRunning) { stopRelayRuntime(); }
        try {
            startRelayRuntime();
            relayRuntimeRunning = true;
        } catch (error instanceof Lang.Exception) {
            stopRelayRuntime();
            relayRuntimeRunning = false;
            status = :failed;
            System.println("Companion relay runtime could not start");
            Diagnostics.record(Diagnostics.RELAY_ERROR);
            WatchUi.showToast(relayLabel("startFailed"), null);
            notifyStatusChanged();
            return;
        }
        transmit("relay_hello", {"watchLabel" => "Garmin watch", "protocolVersion" => 1,
            "relaySession" => relaySession, "bloodhoundVersion" => 1, "routeVersion" => 1, "routeNavigationVersion" => 1,
            "entitySyncVersion" => 2, "unitPrefsVersion" => 1,
            "watchUid" => getWatchDeviceUid()});
        notifyStatusChanged();
    }

    function disconnect() as Void {
        if (!relayEnabled) { return; }
        if (!saveRelayEnabled(false)) { return; }
        var error = phoneSettingsCallback != null ? releasePhoneManagement() : null;
        if (error != null) {
            if (!saveRelayEnabled(true)) {
                System.println("Companion relay disable rollback failed; saved state may differ after restart");
                WatchUi.showToast(relayLabel("rollbackFailed"), null);
                return;
            }
            WatchUi.showToast(error, null);
            return;
        }
        selfStatus.clearRemote();
        relayEnabled = false;
        stopRelayRuntime();
        relayRuntimeRunning = false;
        selfStatus.reset();
        relayStatusAccepted = false;
        relayReadyNotified = false;
        if (dataSync.requestId != null) { dataSync.fail(Rez.Strings.DataSyncRelayOff); }
        automatedAlertSentAt = {};
        relayGeneration++;
        pointReplyAttempt++;
        pointReplyInFlight = null;
        relayNegotiating = false;
        relaySession = "";
        if (unitPreferencesCallback != null) { unitPreferencesCallback.invoke(null); }
        status = :idle;
        chatGroupsSupported = false;
        phoneLocationSupported = false;
        markerDeleteSupported = false;
        bloodhoundSync.connectionChanged(false);
        routeNavigationSync.connectionChanged(false);
        if (incomingSourceRemovedCallback != null) { incomingSourceRemovedCallback.invoke("phone-relay"); }
        if (incomingUserLifecycleCallback != null) { incomingUserLifecycleCallback.invoke("reset", {}); }
        notifyStatusChanged();
        WatchUi.requestUpdate();
    }

    function onRelayTransmitComplete() as Void {
        if (!relayEnabled || status != :connecting) {
            return;
        }
        status = :connected;
        notifyRelayReady();
        selfStatus.flush(true);
        transmit("entity_sync_request", {"limit" => MAP_RETAINED_LIMIT, "protocolVersion" => 1, "routeVersion" => 1});
        flushPointReplies();
        notifyStatusChanged();
    }

    function onRelayTransmitError() as Void {
        if (!relayEnabled || status == :idle) {
            return;
        }
        Diagnostics.record(Diagnostics.RELAY_ERROR);
        selfStatus.reset();
        relayStatusAccepted = false;
        relayReadyNotified = false;
        automatedAlertSentAt = {};
        relayGeneration++;
        pointReplyAttempt++;
        pointReplyInFlight = null;
        relayNegotiating = false;
        status = :failed;
        chatGroupsSupported = false;
        phoneLocationSupported = false;
        markerDeleteSupported = false;
        bloodhoundSync.connectionChanged(false);
        routeNavigationSync.connectionChanged(false);
        notifyStatusChanged();
        WatchUi.requestUpdate();
    }

    function sendBloodhoundMessage(msgType as String, payload as Dictionary) as Boolean {
        if (!isConnected() || !bloodhoundSync.connected) { return false; }
        try {
            transmitEnvelope({"msgType" => msgType, "payload" => payload},
                new BloodhoundRelayListener(self, payload));
        } catch (error) {
            return false;
        }
        return true;
    }

    function sendRouteNavigationMessage(msgType as String, payload as Dictionary) as Boolean {
        if (!isConnected() || !routeNavigationSync.connected) { return false; }
        try {
            transmitEnvelope({"msgType" => msgType, "payload" => payload},
                new RouteNavigationRelayListener(self, payload));
        } catch (error) {
            System.println("TAK route navigation transport failed: " + error.getErrorMessage());
            return false;
        }
        return true;
    }

    function reportBloodhoundError(message as String) as Void {
        System.println("Bloodhound sync: " + message);
        WatchUi.showToast(message, null);
    }

    function sendMarker(id as String, location as Position.Location?, type as Symbol, label as String, remark as String) as Boolean {
        return queueMarker(id, location, type, label, remark, false);
    }

    function sendSelfMarker(id as String, location as Position.Location?, type as Symbol, label as String, remark as String) as Boolean {
        return queueMarker(id, location, type, label, remark, phoneLocationSupported);
    }

    function requestLocation(action as String) as Void {
        if (!isConnected()) { return; }
        locationRequestSequence++;
        var id = "garmin-location-" + relaySession + "-" + relayNow() + "-" + locationRequestSequence;
        // Fresh-fix hints are immediate controls, not durable TAK writes that could block the outbox.
        transmit("location_request", {"action" => action, "requestId" => id, "messageId" => id,
            "createdAt" => relayEpochNow(), "relaySession" => relaySession});
    }

    function queueMarker(id as String, location as Position.Location?, type as Symbol, label as String,
            remark as String, atSelf as Boolean) as Boolean {
        var markerType = type == :hostile ? "a-h-G-T" : type == :friendly ? "a-f-G-T" : type == :neutral ? "a-n-G-T" : "a-u-G-T";
        var payload = {
            "uid" => "garmin-marker-" + id,
            "localId" => id, "type" => markerType,
            "title" => label, "remark" => remark, "tStart" => cotTimestamp(Time.now()),
            "tStale" => cotTimestamp(Time.now().add(new Time.Duration(86400)))
        };
        if (atSelf) { payload.put("locationSource", "phone"); }
        if (location != null) {
            var degrees = location.toDegrees();
            payload.put("lat", degrees[0]);
            payload.put("lon", degrees[1]);
        }
        return queueRelay("marker", payload, "marker-" + id);
    }

    function deleteMarker(id as String) as Boolean {
        if (pointReplies.restoreFailed) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.OfflineStorageFailed), null);
            return false;
        }
        var previous = pointReplies.replies.slice(0, pointReplies.replies.size());
        var canceledInFlight = false;
        for (var i = pointReplies.replies.size() - 1; i >= 0; i--) {
            var entry = pointReplies.replies[i];
            if (!("marker-" + id).equals(entry.get("key"))
                    || !(entry.get("msgType").equals("marker") || entry.get("msgType").equals("marker_delete"))) { continue; }
            if (pointReplyInFlight != null && pointReplyInFlight.equals(entry.get("messageId"))) { canceledInFlight = true; }
            pointReplies.replies.remove(entry);
        }
        if (previous.size() != pointReplies.replies.size() && !savePointReplies()) {
            pointReplies.replies = previous;
            return false;
        }
        if (canceledInFlight) {
            pointReplyInFlight = null;
            pointReplyAttempt++;
            pointReplyRetryAt = 0;
            pointReplyRetryDelay = 5000;
        }
        if (!isConnected() || !relayStatusAccepted || !markerDeleteSupported) {
            System.println("Garmin marker removed locally; no compatible connected delete relay");
            WatchUi.showToast("Removed locally; remote delete unavailable", null);
            return true;
        }
        pointReplySequence++;
        var now = relayEpochNow();
        var messageId = "garmin-delete-" + relaySession + "-" + now.toString() + "-" + pointReplySequence.toString();
        try {
            transmitEnvelope({"msgType" => "marker_delete", "payload" => {
                "uid" => "garmin-marker-" + id, "relaySession" => relaySession,
                "messageId" => messageId, "createdAt" => now
            }}, new MarkerDeleteListener(self));
            WatchUi.showToast("Remote delete requested; TAK unconfirmed", null);
        } catch (error) {
            System.println("Garmin marker deletion handoff failed: " + error.getErrorMessage());
            WatchUi.showToast("Removed locally; remote delete unconfirmed", null);
        }
        return true;
    }

    function discardLegacyQueuedMarkerDeletes() as Void {
        for (var i = pointReplies.replies.size() - 1; i >= 0; i--) {
            if (pointReplies.replies[i].get("msgType").equals("marker_delete")) {
                pointReplies.replies.remove(pointReplies.replies[i]);
                System.println("Garmin discarded legacy queued marker deletion; remote deletion unconfirmed");
            }
        }
    }

    function sendSosEvent() as Void {
        activateManualAlert("Manual Alert");
    }

    function sendEmergency(state as Symbol) as Boolean {
        return queueRelay("emergency", {
            "uid" => "garmin-sos", "state" => state == :ALERT ? "ALERT" : "CANCEL",
            "alertType" => alertType,
            "category" => "Manual Alert",
            "type" => manualAlertCotType(alertType, state),
            "priority" => 1,
            "tStart" => cotTimestamp(Time.now()),
            "tStale" => cotTimestamp(Time.now().add(new Time.Duration(86400)))
        }, "manual-alert");
    }

    function sendAutomatedAlert(category as String, description as String) as Boolean {
        var now = Time.now();
        var uid = automatedAlertUids.get(category);
        if (uid == null) {
            automatedAlertSequence += 1;
            uid = "garmin-auto-" + now.value().toString() + "-" + automatedAlertSequence.toString();
            automatedAlertUids.put(category, uid);
        } else if (automatedAlertSentAt.hasKey(category) && now.value() - automatedAlertSentAt.get(category) < 240) {
            return true;
        }
        if (!saveOfflineValue("automatedAlertUids", automatedAlertUids)) { return false; }
        var queued = queueRelay("emergency", {
            "uid" => uid, "state" => "ALERT", "catg" => category, "desc" => description,
            "tStart" => cotTimestamp(now),
            "tStale" => cotTimestamp(now.add(new Time.Duration(86400)))
        }, "auto-" + category);
        if (queued) { automatedAlertSentAt.put(category, now.value()); }
        return queued;
    }

    function clearAutomatedAlert(category as String) as Void {
        var uid = automatedAlertUids.get(category);
        if (uid == null) {
            return;
        }

        if (!queueRelay("emergency", {
                "uid" => uid, "state" => "CANCEL",
                "tStart" => cotTimestamp(Time.now()),
                "tStale" => cotTimestamp(Time.now().add(new Time.Duration(86400)))
            }, "auto-" + category)) { return; }
        automatedAlertUids.remove(category);
        automatedAlertSentAt.remove(category);
        saveOfflineValue("automatedAlertUids", automatedAlertUids);
    }

    function isLocalAlertUid(uid as String) as Boolean {
        if (alerting && uid.equals("garmin-sos")) { return true; }
        var categories = automatedAlertUids.keys();
        for (var index = 0; index < categories.size(); index++) {
            var category = categories[index];
            if (!(category instanceof String)) { continue; }
            var localUid = automatedAlertUids.get(category as String);
            if (localUid instanceof String && uid.equals(localUid as String)) { return true; }
        }
        return false;
    }

    function sendChatReply(replyTo as String, text as String) as Void {
        queueRelay("chat", {"replyTo" => replyTo, "text" => text}, null);
    }

    function sendChatMessage(text as String, senderCallsign as String) as Void {
        queueRelay("chat", {
            "roomUid" => "All Chat Rooms",
            "roomTitle" => "All Chat Rooms",
            "msg" => text,
            "cs" => senderCallsign.length() == 0 ? "Garmin" : senderCallsign
        }, null);
    }

    function queuePointReply(recipientUid as String, pointUid as String, text as String) as Boolean {
        if (recipientUid.length() == 0) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyNoSender), null);
            return false;
        }
        return queueRelay("chat", {
            "recipientUid" => recipientUid,
            "replyTo" => recipientUid, "pointUid" => pointUid,
            "text" => text
        }, null);
    }

    function queueRelay(msgType as String, payload as Dictionary, key as String?) as Boolean {
        if (!canRouteChat(msgType, payload)) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.ChatGroupUnsupported), null);
            return false;
        }
        if (pointReplies.restoreFailed) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.OfflineStorageFailed), null);
            return false;
        }
        expirePointReplies();
        var textSize = 0;
        var values = payload.values();
        for (var i = 0; i < values.size(); i++) {
            var value = values[i];
            if (value instanceof String) { textSize += value.length(); }
        }
        if (textSize > 512) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.OfflineDetailsTooLong), null);
            return false;
        }
        pointReplySequence += 1;
        var now = relayEpochNow();
        var id = "garmin-event-" + now.toString() + "-" + pointReplySequence.toString();
        payload.put("messageId", id);
        payload.put("createdAt", now);
        var previous = pointReplies.replies.slice(0, pointReplies.replies.size());
        var discarded = filterUnsupportedQueuedChats();
        if (!pointReplies.add({"messageId" => id, "createdAt" => now,
                "msgType" => msgType, "payload" => payload, "key" => key}, now)) {
            pointReplies.replies = previous;
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyQueueFull), null);
            return false;
        }
        if (!savePointReplies()) { pointReplies.replies = previous; return false; }
        if (discarded > 0) {
            System.println("TAK relay discarded unsupported queued group chats: " + discarded.toString());
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.ChatGroupsDiscarded), null);
        } else {
            WatchUi.showToast(WatchUi.loadResource(msgType.equals("marker") ? Rez.Strings.MarkerStored : Rez.Strings.PointReplyQueued), null);
        }
        flushPointReplies();
        return true;
    }

    function filterUnsupportedQueuedChats() as Number {
        var removed = 0;
        for (var i = pointReplies.replies.size() - 1; i >= 0; i--) {
            var entry = pointReplies.replies[i];
            if (pointReplyInFlight != null && pointReplyInFlight.equals(entry.get("messageId"))) { continue; }
            if (!canRouteChat(entry.get("msgType") as String, entry.get("payload") as Dictionary)) {
                pointReplies.replies.remove(entry);
                removed++;
            }
        }
        return removed;
    }

    function savePointReplies() as Boolean {
        if (pointReplies.restoreFailed) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.OfflineStorageFailed), null);
            System.println("TAK offline queue unreadable; stored events not overwritten");
            return false;
        }
        if (!saveOfflineValue("pointReplySequence", pointReplySequence)) { return false; }
        return saveOfflineValue("pointReplies", pointReplies.replies);
    }

    function saveOfflineValue(key as String, value) as Boolean {
        try {
            Application.Storage.setValue(key, value);
            return true;
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK offline storage full: " + error.getErrorMessage());
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK offline storage unavailable: " + error.getErrorMessage());
        }
        WatchUi.showToast(WatchUi.loadResource(Rez.Strings.OfflineStorageFailed), null);
        return false;
    }

    function expirePointReplies() as Void {
        if (pointReplies.expiredOnRestore > 0) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyExpired), null);
            pointReplies.expiredOnRestore = 0;
        }
        if (pointReplies.expire(relayEpochNow()) > 0) {
            if (pointReplyInFlight != null) {
                var retained = false;
                for (var i = 0; i < pointReplies.replies.size(); i++) {
                    if (pointReplies.replies[i].get("messageId").equals(pointReplyInFlight)) {
                        retained = true;
                        break;
                    }
                }
                if (!retained) {
                    pointReplyInFlight = null;
                    pointReplyAttempt++;
                    pointReplyRetryAt = 0;
                    pointReplyRetryDelay = 5000;
                }
            }
            savePointReplies();
            System.println("TAK relay: unsent point replies expired");
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyExpired), null);
        }
    }

    function flushPointReplies() as Void {
        if (!relayEnabled) { return; }
        selfStatus.flush(false);
        if (dataSync.requestId != null && System.getTimer() - dataSync.requestedAt >= 65000) {
            dataSync.fail(Rez.Strings.DataSyncTimeout);
        }
        bloodhoundSync.checkTimeouts();
        routeNavigationSync.checkTimeouts();
        if (pointReplies.restoreFailed) { return; }
        expirePointReplies();
        var now = relayNow();
        if (!isConnected()) { return; }
        if (relayNegotiating) {
            if (now - relayNegotiationAt < 15000) { return; }
            relayNegotiating = false;
            // Never downgrade a previously negotiated reliable connection on a lost hello reply.
        }
        if (pointReplyInFlight != null) {
            if (now - pointReplySentAt < 30000) { return; }
            retryPointReply("TAK relay acknowledgement timed out; event retained");
        }
        if (now < pointReplyRetryAt || pointReplies.replies.size() == 0) { return; }
        var reply = null;
        for (var i = 0; i < pointReplies.replies.size(); i++) {
            var candidate = pointReplies.replies[i];
            var payload = candidate.get("payload") as Dictionary;
            var source = payload.get("locationSource");
            if (candidate.get("msgType").equals("marker") && payload.get("lat") == null
                    && (!(source instanceof String) || !source.equals("phone"))) { continue; }
            if (!canRouteChat(candidate.get("msgType") as String, payload)) { continue; }
            reply = candidate;
            break;
        }
        if (reply == null) { return; }
        pointReplyInFlight = reply.get("messageId") as String;
        pointReplyAttempt++;
        pointReplySentAt = now;
        lastRelayMessageType = "-> " + reply.get("msgType").toString();
        lastRelayMessageTime = Time.now();
        sendQueuedPointReply(reply);
    }

    function sendQueuedPointReply(reply as Dictionary) as Void {
        if (!relayEnabled) { return; }
        var original = reply.get("payload") as Dictionary;
        var payload = {};
        var keys = original.keys();
        for (var i = 0; i < keys.size(); i++) { payload.put(keys[i], original.get(keys[i])); }
        if (relayResultRequired) { payload.put("relaySession", relaySession); }
        transmitEnvelope({"msgType" => reply.get("msgType"), "payload" => payload},
            new PointReplyListener(self, pointReplyInFlight as String));
    }

    function transmitEnvelope(envelope as Dictionary, listener as Communications.ConnectionListener) as Void {
        if (!relayEnabled) { return; }
        Diagnostics.record(Diagnostics.RELAY_TRANSMITTED);
        deliverEnvelope(envelope, listener);
    }

    function deliverEnvelope(envelope as Dictionary, listener as Communications.ConnectionListener) as Void {
        Communications.transmit(envelope, null, listener);
    }

    function relayNow() as Number {
        return System.getTimer();
    }

    function relayEpochNow() as Number {
        return Time.now().value();
    }

    function retryPointReply(detail as String) as Void {
        Diagnostics.record(Diagnostics.RELAY_ERROR);
        pointReplyInFlight = null;
        pointReplyAttempt++;
        pointReplyRetryAt = relayNow() + pointReplyRetryDelay;
        pointReplyRetryDelay = pointReplyRetryDelay < 30000 ? pointReplyRetryDelay * 2 : 60000;
        System.println(detail);
        WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyFailed), null);
    }

    function onPointReplyComplete(id as String) as Void {
        if (!relayEnabled) { return; }
        if (pointReplyInFlight == null || !pointReplyInFlight.equals(id)) { return; }
        if (relayResultRequired) { return; }
        pointReplyInFlight = null;
        // This acknowledges only the phone handoff, not TAK delivery.
        var previous = pointReplies.replies.slice(0, pointReplies.replies.size());
        pointReplies.remove(id);
        if (!savePointReplies()) {
            pointReplies.replies = previous;
            retryPointReply("TAK relay: unable to persist handoff; event retained");
            return;
        }
        pointReplyAttempt++;
        pointReplyRetryDelay = 5000;
        pointReplyRetryAt = 0;
        WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyHandedOff), null);
        flushPointReplies();
    }

    function onPointReplyError(id as String) as Void {
        if (!relayEnabled) { return; }
        if (pointReplyInFlight == null || !pointReplyInFlight.equals(id)) { return; }
        retryPointReply("TAK relay: phone handoff failed; event retained for retry");
    }

    function setChannelsCallback(callback as Method?) as Void {
        channelsCallback = callback;
    }

    function requestChannelServers() as Void {
        transmit("channels_servers_request", {});
    }

    function requestChannels(serverIndex as Number) as Void {
        transmit("channels_request", {"serverIndex" => serverIndex});
    }

    function updateChannel(serverIndex as Number, bitPosition as Number, active as Boolean) as Void {
        transmit("channels_update", {
            "serverIndex" => serverIndex,
            "bitpos" => bitPosition,
            "active" => active
        });
    }

    function transmit(msgType as String, payload as Dictionary) as Void {
        if (!relayEnabled) { return; }
        lastRelayMessageType = "-> " + msgType;
        lastRelayMessageTime = Time.now();
        transmitEnvelope({"msgType" => msgType, "payload" => payload}, new PhoneRelayListener(self));
    }

    function onPhoneMessage(message as Communications.PhoneAppMessage) as Void {
        if (!relayEnabled) { return; }
        if (!(message.data instanceof Dictionary)) {
            return;
        }
        handlePhoneEnvelope(message.data as Dictionary);
    }

    function handlePhoneEnvelope(envelope as Dictionary) as Void {
        if (!relayEnabled) { return; }
        var msgType = envelope.get("msgType");
        var payload = envelope.get("payload");
        if (!(msgType instanceof String) || !(payload instanceof Dictionary)) {
            Diagnostics.record(Diagnostics.RELAY_ERROR);
            System.println("TAK relay ingress absent: invalid envelope");
            return;
        }
        lastRelayMessageType = "<- " + msgType.toString();
        lastRelayMessageTime = Time.now();
        Diagnostics.record(Diagnostics.RELAY_RECEIVED);
        if (msgType.equals("route") || msgType.equals("route_remove") || msgType.equals("routes_reset")
                || msgType.equals("routes_error")) {
            if (incomingRouteCallback != null) { incomingRouteCallback.invoke(msgType, payload); }
            return;
        }
        if (msgType.equals("missions_servers_response") || msgType.equals("missions_response")
                || msgType.equals("missions_error")) {
            dataSync.receive(msgType, payload);
            return;
        }
        if (msgType.equals("bloodhound_control")) {
            bloodhoundSync.receiveControl(payload as Dictionary);
            return;
        }
        if (msgType.equals("phone_route_navigation")) {
            routeNavigationSync.receiveState(payload);
            return;
        }
        if (msgType.equals("route_navigation_ack")) {
            routeNavigationSync.receiveAck(payload);
            return;
        }
        if (msgType.equals("bloodhound_control_result")) {
            bloodhoundSync.receiveResult(payload as Dictionary);
            return;
        }
        if (msgType.equals("set_settings")) {
            var transactionId = settingsTransactionId(payload as Dictionary);
            if (payload.hasKey("transactionId") && transactionId == null) {
                transmit("settings_set_ack", {
                    "ok" => false,
                    "error" => "Invalid settings transaction ID"
                });
                return;
            }
            applyPhoneSettings(payload as Dictionary, transactionId);
            return;
        }
        if (msgType.equals("release_phone_management")) {
            receivePhoneManagementRelease(envelope, payload as Dictionary);
            return;
        }
        if (msgType.equals("request_settings")) {
            var requestPayload = payload as Dictionary;
            var transactionId = settingsTransactionId(requestPayload);
            if (requestPayload.hasKey("transactionId") && transactionId == null) {
                System.println("TAK settings request rejected: invalid transaction ID");
                return;
            }
            sendWatchSettings(transactionId);
            return;
        }
        if (msgType.equals("request_user_profile")) {
            sendUserProfile(payload as Dictionary);
            return;
        }
        if (msgType.equals("relay_status")) {
            applyRelayStatus(payload as Dictionary);
            return;
        }
        if (msgType.equals("relay_result")) {
            applyRelayResult(payload as Dictionary);
            return;
        }
        if (msgType.equals("entity_remove")) {
            if (isCurrentEntitySession(envelope)
                    && payload.get("scope") instanceof String
                    && (payload.get("scope") as String).equals("phone-relay-users")
                    && incomingUserLifecycleCallback != null) {
                incomingUserLifecycleCallback.invoke("remove", payload);
            }
            return;
        }
        if ((msgType.equals("chat") || msgType.equals("chat_received")) && incomingChatCallback != null) {
            incomingChatCallback.invoke(payload as Dictionary);
            return;
        }
        if ((msgType == "channels_servers_response" || msgType == "channels_response" || msgType == "channels_error")
                && channelsCallback != null) {
            channelsCallback.invoke(msgType.toString(), payload as Dictionary);
            return;
        }
        if ((!msgType.equals("entity") && !msgType.equals("entities")) || incomingCotCallback == null) {
            if (msgType.equals("entity") || msgType.equals("entities")) {
                System.println("TAK relay ingress absent: no entity callback");
            }
            return;
        }
        if (msgType.equals("entity")) {
            if (payload.get("isUser") == true && !isCurrentEntitySession(envelope)) { return; }
            forwardEntity(payload as Dictionary);
            return;
        }
        var entities = (payload as Dictionary).get("entities");
        if (payload.get("replaceUsers") == true) {
            if (!isCurrentEntitySession(envelope) || !(payload.get("scope") instanceof String)
                    || !(payload.get("scope") as String).equals("phone-relay-users")
                    || !(entities instanceof Array)) { return; }
            if (incomingUserLifecycleCallback != null) {
                incomingUserLifecycleCallback.invoke("snapshot", payload);
            }
        }
        if (entities instanceof Array) {
            for (var index = 0; index < entities.size(); index++) {
                if (entities[index] instanceof Dictionary) {
                    if (entities[index].get("isUser") == true && !isCurrentEntitySession(envelope)) { continue; }
                    forwardEntity(entities[index] as Dictionary);
                }
            }
        }
    }

    function isCurrentEntitySession(envelope as Dictionary) as Boolean {
        var session = envelope.get("relaySession");
        return relayEnabled && (status == :connecting || status == :connected) && relaySession.length() > 0
            && session instanceof String && relaySession.equals(session as String);
    }

    (:extendedCode)
    function settingsTransactionId(payload as Dictionary) as String? {
        if (!payload.hasKey("transactionId")) { return null; }
        var value = payload.get("transactionId");
        if (!(value instanceof String) || !isValidSettingsTransactionId(value as String)) {
            return null;
        }
        return value as String;
    }

    (:extendedCode)
    function releasePhoneManagement() as String? {
        if (phoneSettingsCallback == null) { return "Settings are not available"; }
        var error = phoneSettingsCallback.invoke(null);
        if (error instanceof String) { return error as String; }
        if (error != null) { return "Phone management could not be released"; }
        return null;
    }

    (:extendedCode)
    function receivePhoneManagementRelease(envelope as Dictionary, request as Dictionary) as Void {
        var requestId = request.get("requestId");
        var session = envelope.get("relaySession");
        var ack = {"ok" => false};
        var error = null;
        if (requestId instanceof String && isValidSettingsTransactionId(requestId as String)) {
            ack.put("requestId", requestId);
            // GCM supplies no sender identity. Fence destructive requests to the current hello.
            if ((status != :connecting && status != :connected) || relaySession.length() == 0
                    || !(session instanceof String) || !relaySession.equals(session as String)) {
                error = "No matching active relay session";
            } else {
                error = releasePhoneManagement();
            }
        } else {
            error = "Invalid release request ID";
        }
        ack.put("ok", error == null);
        if (error != null) { ack.put("error", error); }
        transmit("phone_management_release_ack", ack);
    }

    (:extendedCode)
    function isValidSettingsTransactionId(value as String) as Boolean {
        if (value.length() != 36) { return false; }
        var hexadecimal = "0123456789abcdefABCDEF";
        for (var index = 0; index < value.length(); index++) {
            var character = value.substring(index, index + 1);
            if (index == 8 || index == 13 || index == 18 || index == 23) {
                if (!character.equals("-")) { return false; }
                continue;
            }
            var found = false;
            for (var digit = 0; digit < hexadecimal.length(); digit++) {
                if (character.equals(hexadecimal.substring(digit, digit + 1))) {
                    found = true;
                    break;
                }
            }
            if (!found) { return false; }
        }
        return true;
    }

    (:extendedCode)
    function applyPhoneSettings(payload as Dictionary, transactionId as String?) as Void {
        if (phoneSettingsCallback == null) {
            transmitSettingsAck(transactionId, false, "Settings are not available");
            return;
        }
        var error = phoneSettingsCallback.invoke(payload);
        if (error instanceof String) {
            transmitSettingsAck(transactionId, false, error as String);
        } else if (error != null) {
            transmitSettingsAck(transactionId, false, "Settings could not be applied");
        } else {
            transmitSettingsAck(transactionId, true, null);
            sendWatchSettings(transactionId);
        }
    }

    (:extendedCode)
    function transmitSettingsAck(transactionId as String?, ok as Boolean, error as String?) as Void {
        var payload = {"ok" => ok};
        if (transactionId != null) { payload.put("transactionId", transactionId); }
        if (error != null) { payload.put("error", error); }
        transmit("settings_set_ack", payload);
    }

    (:extendedCode)
    function sendWatchSettings(transactionId as String?) as Void {
        if (watchSettingsCallback == null) { return; }
        var settings = watchSettingsCallback.invoke();
        if (settings instanceof Dictionary) {
            var snapshot = settings as Dictionary;
            if (transactionId != null) { snapshot.put("transactionId", transactionId); }
            transmit("watch_settings", snapshot);
        }
    }

    (:extendedCode)
    function sendUserProfile(request as Dictionary) as Void {
        if (userProfileCallback == null) { return; }
        var profile = userProfileCallback.invoke();
        if (!(profile instanceof Dictionary)) { return; }
        var requestId = request.get("requestId");
        if (requestId instanceof String && requestId.length() > 0) {
            (profile as Dictionary).put("requestId", requestId);
        }
        transmit("user_profile", profile as Dictionary);
    }

    function applyRelayResult(payload as Dictionary) as Void {
        var messageId = payload.get("messageId");
        if (!isConnected() || !relayResultRequired || payload.get("relaySession") != relaySession ||
                !(payload.get("ok") instanceof Boolean) || !(messageId instanceof String) ||
                pointReplyInFlight == null || !pointReplyInFlight.equals(messageId)) { return; }
        if (payload.get("ok") != true) {
            var error = payload.get("error");
            if (error instanceof String && error.length() > 0) {
                WatchUi.showToast(error as String, null);
            }
            if (pointReplyInFlight != null && pointReplyInFlight.equals(messageId)) {
                retryPointReply("TAK relay: server rejected write; event retained");
            }
            return;
        }
        var previous = pointReplies.replies.slice(0, pointReplies.replies.size());
        pointReplies.remove(messageId as String);
        if (!savePointReplies()) {
            pointReplies.replies = previous;
            retryPointReply("TAK relay: unable to persist acknowledgement; event retained");
            return;
        }
        if (pointReplyInFlight != null && pointReplyInFlight.equals(messageId)) {
            pointReplyInFlight = null;
        }
        pointReplyAttempt++;
        pointReplyRetryDelay = 5000;
        pointReplyRetryAt = 0;
        WatchUi.showToast(WatchUi.loadResource(Rez.Strings.PointReplyHandedOff), null);
        flushPointReplies();
    }

    function applyRelayStatus(payload as Dictionary) as Void {
        if (!relayEnabled) { return; }
        if (!isCurrentEntitySession(payload) ||
                !(payload.get("reliableDelivery") instanceof Boolean)) { return; }
        applyRelayUnitPreference(payload);
        var selfStatusSupported = payload.get("selfStatus") instanceof Number && payload.get("selfStatus") == 1;
        if (!selfStatusSupported) { selfStatus.disable(); }
        else if (!selfStatus.supported) { selfStatus.supported = true; selfStatus.flush(true); }
        relayResultRequired = payload.get("reliableDelivery") == true;
        chatGroupsSupported = payload.get("chatGroups") == true;
        phoneLocationSupported = payload.get("phoneLocation") == true;
        markerDeleteSupported = payload.get("markerDelete") instanceof Number && payload.get("markerDelete") == 1;
        bloodhoundSync.relaySession = relaySession;
        bloodhoundSync.connectionChanged(payload.get("bloodhoundVersion") instanceof Number
            && payload.get("bloodhoundVersion") == 1 && payload.get("bloodhoundControl") == true);
        routeNavigationSync.relaySession = relaySession;
        routeNavigationSync.connectionChanged(payload.get("routeNavigationVersion") instanceof Number
            && payload.get("routeNavigationVersion") == 1);
        relayNegotiating = false;
        relayStatusAccepted = true;
        notifyRelayReady();
        flushPointReplies();
    }

    function notifyRelayReady() as Void {
        if (!isConnected() || !relayStatusAccepted || relayReadyNotified) { return; }
        relayReadyNotified = true;
        if (relayReadyCallback != null) { relayReadyCallback.invoke(); }
    }

    function getWatchDeviceUid() as String {
        return System.getDeviceSettings().uniqueIdentifier;
    }

    (:extendedCode)
    function applyRelayUnitPreference(payload as Dictionary) as Void {
        var version = payload.get("unitPrefsVersion");
        if (version == null) { return; }
        if (!(version instanceof Number) || version != 1) {
            System.println("TAK relay unit preference ignored: unsupported capability version");
            return;
        }
        var preferences = payload.get("unitPrefs");
        if (!(preferences instanceof Dictionary)) {
            System.println("TAK relay unit preference ignored: invalid preferences");
            return;
        }
        var rangePreference = (preferences as Dictionary).get("rab_rng_units_pref");
        if (!(rangePreference instanceof String)) {
            System.println("TAK relay unit preference ignored: invalid range preference");
            return;
        }
        var units = distanceUnitsForAtakRangePreference(rangePreference as String);
        if (units == null) {
            System.println("TAK relay unit preference ignored: unsupported range preference");
            return;
        }
        if (unitPreferencesCallback != null) {
            unitPreferencesCallback.invoke(units as String);
        }
    }

    function canRouteChat(msgType as String, payload as Dictionary) as Boolean {
        var roomUid = payload.get("roomUid");
        return !msgType.equals("chat") || payload.get("isGroup") != true
            || (roomUid instanceof String && roomUid.equals("All Chat Rooms")) || chatGroupsSupported;
    }

    function forwardEntity(entity as Dictionary) as Void {
        var uid = entity.get("uid");
        var latitude = entity.get("lat");
        var longitude = entity.get("lon");
        var cotType = entity.get("type");
        entity.put("__source", "phone-relay");
        if (uid != null && cotType instanceof String && cotType.equals("t-x-d-d")) {
            incomingCotCallback.invoke(uid.toString(), null, null, cotType, null, null, null, entity);
            return;
        }
        if (uid != null && cotType instanceof String && isIncomingAlertCleared(cotType, entity)) {
            incomingCotCallback.invoke(uid.toString(), null, null, cotType, null, null, null, entity);
            return;
        }
        if (uid != null && cotType instanceof String
                && (isIncomingAlert(cotType, entity) || (latitude != null && longitude != null))) {
            var callSign = entity.get("callSign");
            if (callSign == null) { callSign = entity.get("callsign"); }
            var team = entity.get("team");
            var role = entity.get("role");
            var group = entity.get("__group");
            if (group instanceof Dictionary) {
                if (team == null) { team = (group as Dictionary).get("name"); }
                if (role == null) { role = (group as Dictionary).get("role"); }
            }
            var contact = entity.get("contact");
            if (callSign == null && contact instanceof Dictionary) {
                callSign = (contact as Dictionary).get("callsign");
            }
            incomingCotCallback.invoke(
                uid.toString(),
                incomingCoordinateFloat(latitude),
                incomingCoordinateFloat(longitude),
                cotType.toString(),
                callSign == null ? null : callSign.toString(),
                team == null ? null : team.toString(),
                role == null ? null : role.toString(),
                entity
            );
            flushPointReplies();
        } else {
            System.println("TAK relay event rejected: missing uid, type, or usable coordinates");
        }
    }

    function cotTimestamp(moment as Time.Moment) as String {
        var info = Time.Gregorian.utcInfo(moment, Time.FORMAT_SHORT);
        return info.year.format("%04d") + "-" + info.month.format("%02d") + "-" + info.day.format("%02d")
            + "T" + info.hour.format("%02d") + ":" + info.min.format("%02d") + ":" + info.sec.format("%02d") + "Z";
    }

    function notifyStatusChanged() as Void {
        Diagnostics.record(isConnected() ? Diagnostics.RELAY_CONNECTED : Diagnostics.RELAY_DISCONNECTED);
        if (statusCallback != null) {
            statusCallback.invoke();
        }
    }

    function getLastRelayMessageSummary() as String {
        if (lastRelayMessageType == null || lastRelayMessageTime == null) {
            return "None";
        }
        var secondsAgo = Time.now().value() - lastRelayMessageTime.value();
        return lastRelayMessageType + " (" + secondsAgo.toString() + "s ago)";
    }

    function statusText() as String {
        if (status == :connecting) {
            return WatchUi.loadResource(Rez.Strings.StatusConnecting);
        } else if (status == :connected) {
            return WatchUi.loadResource(Rez.Strings.StatusConnected);
        } else if (status == :failed) {
            return WatchUi.loadResource(Rez.Strings.StatusFailed);
        }
        return WatchUi.loadResource(Rez.Strings.StatusIdle);
    }
}