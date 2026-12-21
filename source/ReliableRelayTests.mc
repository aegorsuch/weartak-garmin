import Toybox.Communications;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;
import Toybox.WatchUi;

(:test)
function selfStatusRequiresCurrentCapability(logger) as Boolean {
    var relay = new TestSelfStatusRelay();
    relay.applyRelayStatus({"relaySession" => "old", "reliableDelivery" => true, "selfStatus" => 1});
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 0);
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true});
    Test.assertEqual(relay.envelopes.size(), 0);
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true, "selfStatus" => 1});
    Test.assertEqual(relay.envelopes.size(), 1);
    var envelope = relay.envelopes[0];
    var payload = envelope.get("payload") as Dictionary;
    Test.assertEqual(envelope.get("msgType"), "self_status");
    Test.assertEqual(payload.get("session"), "test-session");
    Test.assertEqual(payload.get("deviceUid"), "watch-1");
    Test.assertEqual(payload.get("model"), "GARMIN");
    Test.assertEqual(payload.get("version"), 1);
    Test.assertEqual(payload.get("seq"), 1);
    Test.assertEqual((payload.get("ppe") as Dictionary).get("level"), "MOPP 1");
    relay.clock += 119999;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 1);
    relay.clock++;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 2);
    Test.assertEqual((relay.envelopes[1].get("payload") as Dictionary).get("seq"), 2);
    return true;
}

(:test)
function selfStatusRefreshSurvivesInvalidReplyStorage(logger) as Boolean {
    var relay = new TestSelfStatusRelay();
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true, "selfStatus" => 1});
    Test.assertEqual(relay.envelopes.size(), 1);
    relay.pointReplies.restoreFailed = true;
    relay.clock += 120000;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 2);
    Test.assertEqual((relay.envelopes[1].get("payload") as Dictionary).get("seq"), 2);
    return true;
}

(:test)
function selfStatusDraftPersistenceAndSharing(logger) as Boolean {
    var relay = new TestSelfStatusRelay();
    var status = new UserSelfStatus(relay);
    relay.selfStatusCallback = status.method(:snapshot);
    Test.assert(status.validTimestamp("2024-02-29T23:59:59Z"));
    Test.assert(!status.validTimestamp("2023-02-29T23:59:59Z"));
    Test.assert(!status.validTimestamp("2024-01-01T24:00:00Z"));
    Test.assert(!status.validNote("bad\nnote"));
    Test.assert(status.savePpe("MOPP 2"));
    Test.assert(status.snapshot().get("ppe") == null);
    Test.assert(!status.savePpe("MOPP 9"));
    var draft = status.newLaceDraft();
    Test.assert(!status.saveLace(draft));
    relay.completeLaceDraft(draft);
    draft.put("liquid", "YELLOW");
    draft.put("urgentWia", 2);
    draft.put("liquidNeeds", "Water");
    Test.assert(status.saveLace(draft));
    draft.put("urgentWia", 9);
    Test.assertEqual(status.lace.get("urgentWia"), 2);
    Test.assert(status.snapshot().get("lace") == null);
    Test.assert(status.setEnabled(:ppe, true));
    Test.assert(status.setEnabled(:lace, true));
    var snapshot = status.snapshot();
    Test.assertEqual((snapshot.get("ppe") as Dictionary).get("level"), "MOPP 2");
    Test.assert((snapshot.get("ppe") as Dictionary).get("savedAt") instanceof String);
    Test.assertEqual((snapshot.get("lace") as Dictionary).get("urgentWia"), 2);
    Test.assertEqual((snapshot.get("lace") as Dictionary).get("liquid"), "YELLOW");
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true, "selfStatus" => 1});
    Test.assertEqual(relay.envelopes.size(), 1);
    var sent = relay.envelopes[0].get("payload") as Dictionary;
    Test.assertEqual((sent.get("ppe") as Dictionary).get("level"), "MOPP 2");
    Test.assertEqual((sent.get("lace") as Dictionary).get("urgentWia"), 2);
    var restored = new UserSelfStatus(relay);
    Test.assert(restored.ppeEnabled && restored.laceEnabled);
    Test.assertEqual(restored.lace.get("liquidNeeds"), "Water");
    relay.storageAvailable = false;
    Test.assert(!status.savePpe("MOPP 4"));
    Test.assertEqual(status.ppe.get("level"), "MOPP 2");
    Test.assert(!status.setEnabled(:lace, false));
    Test.assert(status.laceEnabled);
    relay.storageAvailable = true;
    draft.put("kia", 100);
    Test.assert(!status.saveLace(draft));
    Test.assert(status.clear(:lace));
    Test.assert(status.lace == null && !status.laceEnabled);
    Test.assert(status.ppeEnabled);
    Test.assertEqual(relay.envelopes.size(), 2);
    var cleared = relay.envelopes[1].get("payload") as Dictionary;
    Test.assert(cleared.get("lace") == null);
    Test.assertEqual((cleared.get("ppe") as Dictionary).get("level"), "MOPP 2");
    Test.assertEqual(cleared.get("seq"), 2);
    Test.assert(status.setEnabled(:ppe, false));
    Test.assertEqual(relay.envelopes.size(), 3);
    relay.clock += 120000;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 3);
    relay.stored.put("userSelfStatus", {"ppeEnabled" => true, "laceEnabled" => false, "ppe" => null});
    var invalid = new UserSelfStatus(relay);
    Test.assert(invalid.restoreFailed);
    Test.assert(!invalid.savePpe("MOPP 0"));
    return true;
}

(:test)
function selfStatusUsesDeviceStorage(logger) as Boolean {
    Application.Storage.deleteValue("testUserSelfStatus");
    var relay = new TestStoredSelfStatusRelay();
    var status = new UserSelfStatus(relay);
    Test.assert(status.savePpe("None"));
    var draft = status.newLaceDraft();
    relay.completeLaceDraft(draft);
    draft.put("equipmentNotes", "Test");
    Test.assert(status.saveLace(draft));
    Test.assert(status.setEnabled(:lace, true));
    var restored = new UserSelfStatus(relay);
    Test.assertEqual(restored.ppe.get("level"), "None");
    Test.assertEqual(restored.lace.get("equipmentNotes"), "Test");
    Test.assert(restored.laceEnabled && !restored.ppeEnabled);
    Test.assert(restored.clear(:lace));
    var cleared = new UserSelfStatus(relay);
    Test.assert(cleared.lace == null && !cleared.laceEnabled);
    Application.Storage.deleteValue("testUserSelfStatus");
    return true;
}

(:test)
function selfStatusEditorKeepsDraftSeparate(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var original = app.selfStatus;
    var relay = new TestSelfStatusRelay();
    var status = new UserSelfStatus(relay);
    app.selfStatus = status;
    var draft = status.newLaceDraft();
    relay.completeLaceDraft(draft);
    draft.put("ammo", "RED");
    Test.assert(status.saveLace(draft));
    var menu = buildUserStatusMenu(app, :lace);
    Test.assertEqual(menu.getItem(0).getId(), :editStatus);
    Test.assertEqual(menu.getItem(1).getId(), :shareStatus);
    var editor = new UserStatusEditorDelegate(app, :lace, menu.getItem(0));
    var editorMenu = editor.build();
    var counts = createMenu("Casualties");
    addUserStatusCountGroups(counts);
    Test.assertEqual(counts.getItem(0).getLabel(), "0-9");
    Test.assertEqual(counts.getItem(0).getId(), 0);
    Test.assertEqual(counts.getItem(9).getLabel(), "90-99");
    Test.assertEqual(counts.getItem(9).getId(), 90);
    Test.assert(counts.getItem(10) == null);
    Test.assertEqual(editorMenu.getItem(2).getId(), "ammo");
    Test.assertEqual(editorMenu.getItem(2).getSubLabel(), "RED");
    editor.draft.put("ammo", "BLACK");
    Test.assertEqual(status.lace.get("ammo"), "RED");
    var saved = relay.stored.get("userSelfStatus") as Dictionary;
    Test.assertEqual((saved.get("lace") as Dictionary).get("ammo"), "RED");
    app.selfStatus = original;
    return true;
}

(:test)
class TestReliableRelay extends TakClient {
    var clock as Number = 1000;
    var epoch as Number = 100000;
    var envelopes as Array<Dictionary> = [];
    var listeners as Array<Communications.ConnectionListener> = [];
    var stored as Dictionary = {};
    var storageAvailable as Boolean = true;

    function initialize() {
        TakClient.initialize();
        status = :connected;
        relaySession = "test-session";
        addEvent("test-event", null);
    }

    function startRelayRuntime() as Void {}
    function phoneRelayAvailable() as Boolean { return true; }
    function loadOfflineValue(key as String) { return stored.get(key); }
    function saveOfflineValue(key as String, value) as Boolean {
        if (!storageAvailable) { return false; }
        stored.put(key, value instanceof Array ? value.slice(0, value.size()) : value);
        return true;
    }
    function relayNow() as Number { return clock; }
    function relayEpochNow() as Number { return epoch; }
    function transmitEnvelope(envelope as Dictionary, listener as Communications.ConnectionListener) as Void {
        envelopes.add(envelope);
        listeners.add(listener);
    }
    function addEvent(id as String, key as String?) as Void {
        Test.assert(pointReplies.add({"messageId" => id, "createdAt" => epoch,
            "msgType" => "chat", "key" => key,
            "payload" => {"messageId" => id, "createdAt" => epoch, "text" => "Rgr",
                "replyTo" => "recipient"}}, epoch));
    }
    function result(id as String, ok as Boolean) as Void {
        applyRelayResult({"messageId" => id, "relaySession" => relaySession, "ok" => ok});
    }
    function waitForRetry(delay as Number) as Void {
        var count = envelopes.size();
        Test.assert(pointReplyInFlight == null);
        Test.assertEqual(pointReplyRetryAt, clock + delay);
        clock += delay - 1;
        flushPointReplies();
        Test.assertEqual(envelopes.size(), count);
        clock++;
        flushPointReplies();
        Test.assertEqual(envelopes.size(), count + 1);
        flushPointReplies();
        Test.assertEqual(envelopes.size(), count + 1);
    }
}

(:test)
class TestSelfStatusRelay extends TestReliableRelay {
    function initialize() {
        TestReliableRelay.initialize();
        pointReplies.replies = [];
        selfStatusCallback = method(:snapshot);
    }

    function selfStatusDeviceUid() { return "watch-1"; }
    function snapshot() { return {"ppe" => {"level" => "MOPP 1", "savedAt" => null}}; }
    function completeLaceDraft(draft as Dictionary) as Void {
        var levels = ["liquid", "ammo", "casualty", "equipment"];
        for (var i = 0; i < levels.size(); i++) { draft.put(levels[i], "GREEN"); }
        var counts = ["urgentWia", "priorityWia", "routineWia", "kia"];
        for (var i = 0; i < counts.size(); i++) { draft.put(counts[i], 0); }
    }
}

(:test)
class TestStoredSelfStatusRelay extends TestSelfStatusRelay {
    function loadOfflineValue(key as String) {
        return key.equals("userSelfStatus") ? Application.Storage.getValue("testUserSelfStatus")
            : TestReliableRelay.loadOfflineValue(key);
    }
    function saveOfflineValue(key as String, value) as Boolean {
        if (!key.equals("userSelfStatus")) { return TestReliableRelay.saveOfflineValue(key, value); }
        Application.Storage.setValue("testUserSelfStatus", value);
        return true;
    }
}

(:test)
function reliableRelayFixtureIsolation(logger) as Boolean {
    var first = new TestReliableRelay();
    Test.assert(first.loadOfflineValue("manualAlertState") == null);
    Test.assertEqual(first.pointReplies.replies.size(), 1);
    Test.assertEqual(first.envelopes.size(), 0);
    first.storageAvailable = false;
    Test.assert(!first.savePointReplies());
    first.storageAvailable = true;
    Test.assert(first.savePointReplies());
    var second = new TestReliableRelay();
    Test.assertEqual((second.stored.get("pointReplies") as Array).size(), 0);
    Test.assertEqual(second.pointReplies.replies.size(), 1);
    Test.assertEqual(second.envelopes.size(), 0);
    return true;
}

(:test)
function reliableRelayNegotiation(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayNegotiating = true;
    relay.relayNegotiationAt = relay.clock;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 0);
    relay.applyRelayStatus({"relaySession" => "old", "reliableDelivery" => true});
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => "true"});
    Test.assert(relay.relayNegotiating);
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true});
    Test.assertEqual(relay.envelopes.size(), 1);
    relay.listeners[0].onComplete();
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    Test.assertEqual((relay.stored.get("pointReplies") as Array).size(), 0);
    return true;
}

(:test)
function reliableRelayRetryPayload(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    relay.listeners[0].onError();
    relay.waitForRetry(5000);
    for (var i = 0; i < relay.envelopes.size(); i++) {
        var envelope = relay.envelopes[i];
        Test.assertEqual(envelope.get("msgType"), "chat");
        var payload = envelope.get("payload") as Dictionary;
        Test.assertEqual(payload.size(), 5);
        Test.assertEqual(payload.get("messageId"), "test-event");
        Test.assertEqual(payload.get("createdAt"), relay.epoch);
        Test.assertEqual(payload.get("text"), "Rgr");
        Test.assertEqual(payload.get("replyTo"), "recipient");
        Test.assertEqual(payload.get("relaySession"), relay.relaySession);
    }
    Test.assert((relay.pointReplies.replies[0].get("payload") as Dictionary).get("relaySession") == null);
    return true;
}

(:test)
function reliableRelayTimeoutBoundary(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    relay.clock += 29999;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 1);
    Test.assertEqual(relay.pointReplyInFlight, "test-event");
    relay.clock++;
    relay.flushPointReplies();
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.waitForRetry(5000);
    return true;
}

(:test)
function reliableRelayBackoffSchedule(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    var delays = [5000, 10000, 20000, 40000, 60000, 60000];
    for (var i = 0; i < delays.size(); i++) {
        relay.result("test-event", false);
        Test.assertEqual(relay.pointReplies.replies.size(), 1);
        relay.waitForRetry(delays[i]);
    }
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplyRetryDelay, 5000);
    Test.assertEqual(relay.pointReplyRetryAt, 0);
    Test.assert(relay.pointReplyInFlight == null);
    relay.addEvent("next-event", null);
    relay.flushPointReplies();
    relay.result("next-event", false);
    relay.waitForRetry(5000);
    return true;
}

(:test)
function reliableRelayStaleCallbacks(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    var oldListener = relay.listeners[0];
    oldListener.onError();
    relay.waitForRetry(5000);
    // Disable reliable delivery so a stale success would incorrectly dequeue the new attempt.
    relay.relayResultRequired = false;
    oldListener.onComplete();
    oldListener.onError();
    Test.assertEqual(relay.pointReplyInFlight, "test-event");
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplyRetryDelay, 10000);
    Test.assertEqual(relay.envelopes.size(), 2);
    return true;
}

(:test)
function reliableRelayMalformedResults(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    var invalid = [
        {"messageId" => "test-event", "relaySession" => "old", "ok" => true},
        {"messageId" => "other", "relaySession" => relay.relaySession, "ok" => true},
        {"messageId" => "test-event", "relaySession" => relay.relaySession, "ok" => "true"},
        {"messageId" => "test-event", "relaySession" => relay.relaySession, "ok" => 1},
        {"messageId" => "test-event", "ok" => true},
        {"relaySession" => relay.relaySession, "ok" => true}
    ];
    for (var i = 0; i < invalid.size(); i++) {
        relay.applyRelayResult(invalid[i]);
        Test.assertEqual(relay.pointReplies.replies.size(), 1);
        Test.assertEqual(relay.pointReplyInFlight, "test-event");
        Test.assertEqual(relay.pointReplyRetryAt, 0);
    }
    return true;
}

(:test)
function reliableRelayDuplicateAcknowledgement(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.addEvent("next-event", null);
    relay.flushPointReplies();
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplyInFlight, "next-event");
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplyInFlight, "next-event");
    Test.assertEqual(relay.envelopes.size(), 2);
    relay.result("next-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    return true;
}

(:test)
function reliableRelayReconnect(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    var oldListener = relay.listeners[0];
    var oldSession = relay.relaySession;
    relay.disconnect();
    Test.assert(relay.pointReplyInFlight == null);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.result("test-event", true);
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 1);
    relay.connect();
    var hello = relay.envelopes[1];
    Test.assertEqual(hello.get("msgType"), "relay_hello");
    Test.assert(!oldSession.equals(relay.relaySession));
    Test.assertEqual((hello.get("payload") as Dictionary).get("relaySession"), relay.relaySession);
    relay.listeners[1].onComplete();
    Test.assertEqual(relay.envelopes.size(), 3);
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true});
    Test.assertEqual(relay.envelopes.size(), 4);
    relay.applyRelayResult({"messageId" => "test-event", "relaySession" => oldSession, "ok" => true});
    oldListener.onComplete();
    oldListener.onError();
    Test.assertEqual(relay.pointReplyInFlight, "test-event");
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual((relay.envelopes[3].get("payload") as Dictionary).get("relaySession"), relay.relaySession);
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    return true;
}

(:test)
function reliableRelayAcknowledgementStorageFailure(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    Test.assert(relay.savePointReplies());
    relay.flushPointReplies();
    relay.storageAvailable = false;
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual((relay.stored.get("pointReplies") as Array).size(), 1);
    relay.waitForRetry(5000);
    relay.storageAvailable = true;
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    Test.assertEqual((relay.stored.get("pointReplies") as Array).size(), 0);
    return true;
}

(:test)
function reliableRelayLegacyStorageFailure(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.flushPointReplies();
    relay.storageAvailable = false;
    relay.listeners[0].onComplete();
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.waitForRetry(5000);
    relay.storageAvailable = true;
    relay.listeners[1].onComplete();
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    Test.assertEqual(relay.pointReplyRetryDelay, 5000);
    return true;
}

(:test)
function reliableRelayReplacementInFlight(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.pointReplies.replies[0].put("key", "same-point");
    relay.flushPointReplies();
    relay.addEvent("replacement-event", "same-point");
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplyInFlight, "replacement-event");
    relay.listeners[0].onError();
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplyInFlight, "replacement-event");
    relay.result("replacement-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    return true;
}

(:test)
function reliableRelayExpiryInFlight(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    relay.flushPointReplies();
    relay.epoch += 86399;
    relay.flushPointReplies();
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.epoch++;
    relay.flushPointReplies();
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    Test.assert(relay.pointReplyInFlight == null);
    Test.assertEqual((relay.stored.get("pointReplies") as Array).size(), 0);
    relay.addEvent("fresh-event", null);
    relay.flushPointReplies();
    relay.result("test-event", true);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplyInFlight, "fresh-event");
    relay.listeners[0].onError();
    Test.assertEqual(relay.pointReplyInFlight, "fresh-event");
    return true;
}

(:test)
function reliableRelayEventCreationClock(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.status = :idle;
    relay.pointReplies.replies = [];
    Test.assert(relay.queueRelay("chat", {"text" => "Rgr", "replyTo" => "recipient"}, null));
    var event = relay.pointReplies.replies[0];
    Test.assertEqual(event.get("createdAt"), relay.epoch);
    Test.assertEqual((event.get("payload") as Dictionary).get("createdAt"), relay.epoch);
    Test.assertEqual(event.get("messageId"), "garmin-event-100000-1");
    return true;
}

(:test)
function reliableRelayQueueStorageFailure(logger) as Boolean {
    var relay = new TestReliableRelay();
    Test.assert(relay.savePointReplies());
    relay.storageAvailable = false;
    Test.assert(!relay.queueRelay("chat", {"text" => "New", "replyTo" => "recipient"}, null));
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplies.replies[0].get("messageId"), "test-event");
    Test.assertEqual((relay.stored.get("pointReplies") as Array).size(), 1);
    Test.assertEqual(relay.envelopes.size(), 0);
    return true;
}

(:test)
function reliableRelayRestartRestoresPendingEvent(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayResultRequired = true;
    Test.assert(relay.savePointReplies());
    relay.flushPointReplies();
    var restarted = new TestReliableRelay();
    restarted.pointReplies = new OfflineRelayQueue();
    restarted.pointReplies.restore(relay.stored.get("pointReplies"), restarted.epoch);
    restarted.relayResultRequired = true;
    restarted.flushPointReplies();
    Test.assertEqual(restarted.pointReplyInFlight, "test-event");
    Test.assertEqual((restarted.envelopes[0].get("payload") as Dictionary).get("messageId"), "test-event");
    restarted.result("test-event", true);
    Test.assertEqual(restarted.pointReplies.replies.size(), 0);
    return true;
}

(:test)
function reliableRelayLegacyFallbackBoundary(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.relayNegotiating = true;
    relay.relayNegotiationAt = relay.clock;
    relay.clock += 14999;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 0);
    relay.clock++;
    relay.flushPointReplies();
    Test.assertEqual(relay.envelopes.size(), 1);
    Test.assert((relay.envelopes[0].get("payload") as Dictionary).get("relaySession") == null);
    relay.listeners[0].onComplete();
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    return true;
}

(:test)
function reliableRelayMissingHelloNeverDowngrades(logger) as Boolean {
    var relay = new TestReliableRelay();
    relay.applyRelayStatus({"relaySession" => relay.relaySession, "reliableDelivery" => true});
    relay.disconnect();
    relay.connect();
    relay.listeners[1].onComplete();
    relay.clock += 15000;
    relay.flushPointReplies();
    Test.assert(relay.relayResultRequired);
    Test.assertEqual(relay.envelopes.size(), 4);
    relay.listeners[3].onComplete();
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplyInFlight, "test-event");
    return true;
}

(:test)
class TestRelayMenuDelegate extends NetworkPreferencesDelegate {
    var relay as TakClient;

    function initialize(application as StandaloneApp, relayMenu as WatchUi.Menu2, client as TakClient) {
        NetworkPreferencesDelegate.initialize(application, relayMenu);
        relay = client;
    }

    function getRelayClient() as TakClient { return relay; }
}

(:test)
function reliableRelayCompanionMenuToggle(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var menu = buildTakRelayMenu(app);
    var relay = new TestReliableRelay();
    relay.status = :idle;
    var delegate = new TestRelayMenuDelegate(app, menu, relay);
    var companion = menu.getItem(menu.findItemById(:wearTakCompanionRelay));
    var atak = menu.getItem(menu.findItemById(:atakRelayToggle));
    Test.assert(companion != null && atak != null);
    Test.assertEqual(companion.getLabel(), "WearTAK Companion");
    Test.assert(menu.findItemById(:wearTakCompanionSetup) >= 0);
    delegate.onClientStatusChanged();
    Test.assertEqual(companion.getSubLabel(), toolToggleLabel(false));
    Test.assertEqual(atak.getSubLabel(), toolToggleLabel(false));
    delegate.onSelect(companion);
    Test.assertEqual(relay.status, :connecting);
    Test.assertEqual(relay.envelopes.size(), 1);
    Test.assertEqual(companion.getSubLabel(), toolToggleLabel(true));
    Test.assertEqual(atak.getSubLabel(), toolToggleLabel(true));
    delegate.onSelect(atak);
    Test.assertEqual(relay.status, :idle);
    Test.assertEqual(companion.getSubLabel(), toolToggleLabel(false));
    Test.assertEqual(atak.getSubLabel(), toolToggleLabel(false));
    delegate.onSelect(atak);
    Test.assertEqual(relay.status, :connecting);
    delegate.onSelect(companion);
    Test.assertEqual(relay.status, :idle);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(companion.getSubLabel(), atak.getSubLabel());
    return true;
}
