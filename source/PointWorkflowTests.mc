import Toybox.Lang;
import Toybox.Test;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;

(:test)
function sharedMenuConstruction(logger) as Boolean {
    var menu = createMenu("Shared menu");
    addMenuEntry(menu, "Symbol", null, :symbolItem);
    addMenuEntry(menu, "Number", "Selected", 3);
    addMenuEntry(menu, "String", null, "remote-user");
    Test.assertEqual(menu.getItem(0).getLabel(), "Symbol");
    Test.assertEqual(menu.getItem(0).getId(), :symbolItem);
    Test.assertEqual(menu.getItem(1).getId(), 3);
    Test.assertEqual(menu.getItem(1).getSubLabel(), "Selected");
    Test.assertEqual(menu.getItem(2).getId(), "remote-user");
    var app = Application.getApp() as StandaloneApp;
    Test.assertEqual(app.text(Rez.Strings.TextBloodhound),
        Toybox.WatchUi.loadResource(Rez.Strings.TextBloodhound));
    var settings = buildSettingsMenu(app);
    var ids = [:devicePreferences, :displayPreferences, :networkPreferences, :alertingPreferences, :toolPreferences,
        :adminPreferences, :developerPreferences, :appVersion];
    for (var index = 0; index < ids.size(); index++) {
        Test.assertEqual(settings.getItem(index).getId(), ids[index]);
    }
    Test.assert(settings.getItem(ids.size()) == null);
    return true;
}

(:test)
function manualAlertCategories(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    app.getTakClient().alerting = false;
    var menu = buildSosMenu(app);
    var ids = [:alert911, :gateRunner, :geofenceBreached, :gunshot,
        :inContact, :injury, :ringTheBell, :uas, :vehicle, :visualCbrnExposure];
    for (var index = 0; index < ids.size(); index++) {
        var itemIndex = menu.findItemById(ids[index]);
        Test.assert(itemIndex >= 0);
        Test.assert(menu.getItem(itemIndex).getSubLabel() == null);
    }
    Test.assert(menu.findItemById(:gunshotInjury) < 0);
    Test.assert(!isBuiltInManualAlert("Gunshot Injury"));
    Test.assert(isBuiltInManualAlert("Gunshot"));
    Test.assert(isBuiltInManualAlert("Injury"));
    var previousLabel = "";
    for (var index = 0; menu.getItem(index) != null; index++) {
        var item = menu.getItem(index);
        if (item.getId() instanceof Dictionary || item.getId() == :addCustomAlert) { continue; }
        var label = (item.getLabel() as String).toLower();
        Test.assert(previousLabel.compareTo(label) <= 0);
        previousLabel = label;
    }
    var menuIndex = 0;
    while (menu.getItem(menuIndex) != null) { menuIndex++; }
    Test.assertEqual(menu.getItem(menuIndex - 1).getId(), :addCustomAlert);
    var delegate = new SosMenuDelegate(app, false);
    Test.assertEqual(delegate.alertTypeFor(:alert911), "911 Alert");
    Test.assertEqual(delegate.alertTypeFor(:geofenceBreached), "Geofence Breached");
    Test.assertEqual(delegate.alertTypeFor(:inContact), "In Contact");
    Test.assertEqual(delegate.alertTypeFor(:ringTheBell), "Ring The Bell");
    Test.assertEqual(delegate.alertTypeFor(:visualCbrnExposure), "Visual CBRN Exposure");
    Test.assertEqual(menu.getItem(menu.findItemById(:visualCbrnExposure)).getLabel(), "Visual CBRN Exposure");
    Test.assertEqual(manualAlertCotType("911 Alert", :ALERT), "b-a-o-tbl");
    Test.assertEqual(manualAlertCotType("Ring The Bell", :ALERT), "b-a-o-pan");
    Test.assertEqual(manualAlertCotType("Geofence Breached", :ALERT), "b-a-g");
    Test.assertEqual(manualAlertCotType("In Contact", :ALERT), "b-a-o-opn");
    Test.assertEqual(manualAlertCotType("Gunshot", :ALERT), "b-a-o");
    Test.assertEqual(manualAlertCotType("Injury", :ALERT), "b-a-o");
    Test.assertEqual(manualAlertCotType("Visual CBRN Exposure", :ALERT), "b-a-o");
    Test.assertEqual(manualAlertCotType("Visual CBRN Exposure", :CANCEL), "b-a-o-can");
    Test.assertEqual(manualAlertCotType("Custom Test", :ALERT), "b-a-o");
    Test.assertEqual(manualAlertCotType("911 Alert", :CANCEL), "b-a-o-can");
    Test.assertEqual(app.alertTypeLabel("911 Alert"), app.text(Rez.Strings.TextAlert911));
    Test.assertEqual(app.alertTypeLabel("Geofence Breached"), app.text(Rez.Strings.TextGeofenceBreached));
    Test.assertEqual(app.alertTypeLabel("In Contact"), app.text(Rez.Strings.TextInContact));
    Test.assertEqual(app.alertTypeLabel("Ring The Bell"), app.text(Rez.Strings.TextRingTheBell));
    Test.assertEqual(incomingPointCategory("b-a-o-tbl", {"emergency" => {"type" => "911 Alert"}}), "911 Alert");
    Test.assertEqual(incomingPointCategory("b-a-o-tbl", {"emergency" => {"type" => "Geofence Breached"}}), "Geofence Breached");
    Test.assertEqual(incomingPointCategory("b-a-o-tbl", {"emergency" => {"type" => "In Contact"}}), "In Contact");
    Test.assertEqual(incomingPointCategory("b-a-o-tbl", {"emergency" => {"type" => "Ring The Bell"}}), "Ring The Bell");
    return true;
}

(:test)
class TestMapPositionInfo {
    var position;
    var accuracy = Toybox.Position.QUALITY_USABLE;

    function initialize(location) {
        position = location;
    }
}

(:test)
class TestEntitySyncRelay extends TestPointRelay {
    var sentKind as String = "";
    var sentPayload as Dictionary = {};

    function initialize() {
        TestPointRelay.initialize();
        pointReplies.replies = [];
    }

    function transmit(kind as String, payload as Dictionary) as Void {
        sentKind = kind;
        sentPayload = payload;
    }
}

(:test)
function nearestMapItemThreshold(logger) as Boolean {
    var nearest = new NearestMapItems();
    Test.assertEqual(nearest.pointIds.size(), 0);
    for (var i = 998; i >= 0; i--) { nearest.add(i.toString(), i); }
    var ids = nearest.pointIds;
    Test.assertEqual(ids.size(), 99);
    for (var i = 0; i < 99; i++) { Test.assert(ids.indexOf(i.toString()) != -1); }
    nearest.add("far", 2000);
    Test.assertEqual(nearest.pointIds.size(), 99);
    Test.assert(nearest.pointIds.indexOf("far") == -1);
    nearest.add("closer", -1);
    Test.assert(nearest.pointIds.indexOf("closer") != -1);
    Test.assert(nearest.pointIds.indexOf("98") == -1);
    var tied = new NearestMapItems();
    for (var i = 0; i < 999; i++) { tied.add(i.toString(), 0); }
    Test.assertEqual(tied.pointIds.size(), 99);
    var relay = new TestEntitySyncRelay();
    relay.status = :connecting;
    relay.onRelayTransmitComplete();
    Test.assertEqual(relay.sentKind, "entity_sync_request");
    Test.assertEqual(relay.sentPayload.get("limit"), 999);
    Test.assertEqual(relay.sentPayload.get("protocolVersion"), 1);
    return true;
}

(:test)
class TestMapSelectionView extends StandaloneMapView {
    var openedId = null;
    var selectionMenu = null;

    function initialize() {
        StandaloneMapView.initialize();
        entityPruneTimer.stop();
        setApplication(Application.getApp() as StandaloneApp);
        markers = {};
        pointLocations = {};
        pointDetails = {};
        pointOrder = [];
        incomingIds = [];
        incomingDetails = {};
        incomingLastSeen = {};
        dismissedIncomingPoints = {};
        hiddenMapTeams = [];
        hiddenMapRoles = [];
        drawnPointIds = [];
        pendingSelfPoints = [];
        currentPosition = null;
        routePositionUsable = true;
        screenWidth = 200;
        screenHeight = 200;
        mapTopLeft = new Position.Location({:latitude => 1.0, :longitude => -1.0, :format => :degrees});
        mapBottomRight = new Position.Location({:latitude => -1.0, :longitude => 1.0, :format => :degrees});
    }

    function showPointTypeMenu(id) as Void {
        openedId = id;
    }

    function showSelfMenu() as Void {
        openedId = :self;
    }

    function showMapSelectionMenu(ids as Array<String>, includeSelf as Boolean) as Void {
        selectionMenu = buildMapSelectionMenu(self, ids, includeSelf);
    }
}

(:test)
function overlappingMapSelection(logger) as Boolean {
    var map = new TestMapSelectionView();
    var center = new Position.Location({:latitude => 0.0, :longitude => 0.0, :format => :degrees});
    Test.assert(map.isLocationAtScreen(center, 114, 100));
    Test.assert(!map.isLocationAtScreen(center, 115, 100));
    map.pointLocations.put("local", center);
    map.pointDetails.put("local", {"title" => "Local marker", "type" => :friendly});
    map.drawnPointIds = ["local"];
    map.showMapItemsAtScreen(100, 100);
    Test.assertEqual(map.openedId, "local");
    Test.assert(map.selectionMenu == null);
    map.openedId = null;
    map.showMapItemsAtScreen(150, 150);
    Test.assert(map.openedId == null);
    Test.assert(map.selectionMenu == null);

    map.updateIncomingCot("near", 0.0, 0.10, "a-f-G-U-C", "Alpha", "Blue", null, {});
    map.updateIncomingCot("edge", 0.0, 0.13, "a-n-G", "Bravo", null, null, {});
    map.updateIncomingCot("outside", 0.0, 0.15, "a-n-G", "Outside", null, null, {});
    map.updateIncomingCot("undrawn", 0.0, 0.0, "a-n-G", "Undrawn", null, null, {});
    map.drawnPointIds = ["local", "cot-near", "cot-edge", "cot-outside", "deleted"];
    var hits = map.pointsAtScreen(100, 100);
    Test.assertEqual(hits.size(), 3);
    Test.assertEqual(hits[0], "local");
    Test.assertEqual(hits[1], "cot-near");
    Test.assertEqual(hits[2], "cot-edge");
    map.currentPosition = center;
    map.showMapItemsAtScreen(100, 100);
    Test.assert(map.openedId == null);
    var menu = map.selectionMenu;
    Test.assertEqual(menu.getItem(0).getLabel(), "Alpha");
    Test.assertEqual(menu.getItem(0).getId(), "cot-near");
    Test.assertEqual(menu.getItem(1).getLabel(), "Bravo");
    Test.assertEqual(menu.getItem(1).getId(), "cot-edge");
    Test.assertEqual(menu.getItem(2).getLabel(), "Local marker");
    Test.assertEqual(menu.getItem(2).getSubLabel(), map.getPointTypeLabel("local"));
    Test.assertEqual(menu.getItem(3).getId(), :self);
    Test.assertEqual(menu.getItem(4).getId(), :cancel);
    Test.assert(menu.getItem(5) == null);
    var delegate = new MapSelectionMenuDelegate(map);
    delegate.onSelect(menu.getItem(0));
    Test.assertEqual(map.openedId, "cot-near");
    delegate.onSelect(menu.getItem(2));
    Test.assertEqual(map.openedId, "local");
    delegate.onSelect(menu.getItem(3));
    Test.assertEqual(map.openedId, :self);

    map.hiddenMapTeams = ["blue"];
    Test.assertEqual(map.pointsAtScreen(100, 100).size(), 2);
    map.drawnPointIds = [];
    map.selectionMenu = null;
    map.openedId = null;
    map.showMapItemsAtScreen(100, 100);
    Test.assertEqual(map.openedId, :self);
    Test.assert(map.selectionMenu == null);
    map.mapTopLeft = null;
    Test.assert(!map.isSelfAtScreen(100, 100));
    map.mapTopLeft = new Position.Location({:latitude => 1.0, :longitude => -1.0, :format => :degrees});
    var offscreen = new Position.Location({:latitude => 0.0, :longitude => 1.01, :format => :degrees});
    Test.assert(!map.isLocationAtScreen(offscreen, 199, 100));
    var callsign = map.application.getCallsign();
    Test.assertEqual(map.selfMarkerLabel(), callsign.length() == 0 ? "You" : callsign + " (you)");
    return true;
}

(:test)
function coordinateFormatting(logger) as Boolean {
    var map = new StandaloneMapView();
    Test.assertEqual(map.mgrsFromLatLon(38.8977, -77.0365), "18S UJ 23394 07395");
    Test.assertEqual(map.mgrsFromLatLon(51.5074, -0.1278), "30U XC 99316 10164");
    var sydney = map.mgrsFromLatLon(-33.8688, 151.2093);
    Test.assertEqual(sydney, "56H LH 34370 50948");
    Test.assertEqual(map.mgrsFromLatLon(60.0, 6.0), "32V LM 32705 55206");
    Test.assertEqual(map.mgrsFromLatLon(78.0, 15.0), "33X WG 00000 58370");
    Test.assertEqual(map.mgrsFromLatLon(85.0, 0.0), "MGRS unavailable");
    Test.assertEqual(teamColorValue("Blue"), Graphics.createColor(255, 0, 0, 255));
    Test.assertEqual(teamColorValue("dark blue"), Graphics.createColor(255, 0, 0, 139));
    return true;
}

(:test)
function retainedMapEntitiesAndNearestDrawing(logger) as Boolean {
    var map = new StandaloneMapView();
    map.setApplication(Application.getApp() as StandaloneApp);
    map.entityPruneTimer.stop();
    map.markers = {};
    map.pointLocations = {};
    map.pointDetails = {};
    map.pointOrder = [];
    map.dismissedIncomingPoints = {};
    map.hiddenMapTeams = [];
    map.hiddenMapRoles = [];
    map.currentPosition = new Toybox.Position.Location({
        :latitude => 0.0, :longitude => 0.0, :format => :degrees});
    for (var i = 0; i < 999; i++) {
        map.updateIncomingCot("nearest-" + i, i * 0.00001, 0.0, "a-f-G-U-C",
            "User", i < 100 ? "Red" : "Blue", null, {"__source" => "sitx"});
    }
    Test.assertEqual(map.incomingIds.size(), 999);
    Test.assertEqual(map.pointLocations.size(), 999);
    Test.assertEqual(map.markers.size(), 0);
    Test.assertEqual(map.markerArray().size(), 99);
    Test.assertEqual(map.markers.size(), 0);
    for (var i = 0; i < 99; i++) {
        Test.assert(map.drawnPointIds.indexOf("cot-nearest-" + i) != -1);
    }
    Test.assert(map.drawnPointIds.indexOf("cot-nearest-99") == -1);
    map.hiddenMapTeams = ["red"];
    Test.assertEqual(map.markerArray().size(), 99);
    for (var i = 100; i < 199; i++) {
        Test.assert(map.drawnPointIds.indexOf("cot-nearest-" + i) != -1);
    }
    var groups = map.incomingUserGroups(true);
    for (var i = 0; i < groups.size(); i++) {
        Test.assertEqual(groups[i].get("count"), groups[i].get("key").equals("red") ? 100 : 899);
    }
    Test.assertEqual(map.pointLocations.size(), 999);
    map.hiddenMapTeams = [];
    var moved = new Toybox.Position.Location({
        :latitude => 0.00998, :longitude => 0.0, :format => :degrees});
    map.markersDirty = false;
    map.updatePosition(new TestMapPositionInfo(moved));
    Test.assert(map.markersDirty);
    Test.assertEqual(map.markerArray().size(), 99);
    for (var i = 900; i < 999; i++) {
        Test.assert(map.drawnPointIds.indexOf("cot-nearest-" + i) != -1);
    }
    map.updateIncomingCot("nearest-0", 0.02, 0.0, "a-f-G-U-C", "Updated", "Red", null, {"__source" => "sitx"});
    Test.assertEqual(map.incomingIds.size(), 999);
    map.bloodhoundPointId = "cot-nearest-0";
    map.updateIncomingCot("overflow", 0.0, 0.0, "a-f-G-U-C", null, null, null, {"__source" => "sitx"});
    Test.assertEqual(map.incomingIds.size(), 999);
    Test.assert(!map.pointLocations.hasKey("cot-nearest-0"));
    Test.assert(map.pointLocations.hasKey("cot-overflow"));
    Test.assert(!map.isBloodhoundActive());
    map.incomingLastSeen.put("cot-overflow", Time.now().value() - 301);
    Test.assert(map.pruneIncomingEntities());
    Test.assertEqual(map.incomingIds.size(), 998);
    map.setMapMarker(map.markerArray());
    map.clear();
    map.incomingIds = [];
    map.incomingDetails = {};
    map.incomingLastSeen = {};
    map.pointLocations = {};
    map.markers = {};
    map.drawnPointIds = [];
    Test.assertEqual(map.markerArray().size(), 0);
    map.currentPosition = null;
    map.centerOn(null);
    map.updateIncomingCot("far", 20.0, 0.0, "a-n-G", null, null, null, {});
    map.updateIncomingCot("center", 0.0, 0.0, "a-n-G", null, null, null, {});
    Test.assertEqual(map.markerArray().size(), 2);
    Test.assertEqual(map.pointAtScreen(map.screenWidth / 2, map.screenHeight / 2), "cot-center");
    // With 99 nearer items, the remote point at map center must not remain tappable.
    map.currentPosition = new Toybox.Position.Location({
        :latitude => 20.0, :longitude => 0.0, :format => :degrees});
    for (var i = 0; i < 99; i++) {
        map.updateIncomingCot("near-watch-" + i, 20.0 + i * 0.00001, 0.0, "a-n-G", null, null, null, {});
    }
    map.pointLocations.put("local-test", map.currentPosition);
    map.markers.put("local-test", map.newPlatformMarker(map.currentPosition));
    Test.assertEqual(map.markerArray().size(), 99);
    Test.assert(map.drawnPointIds.indexOf("local-test") != -1);
    Test.assert(map.drawnPointIds.indexOf("cot-center") == -1);
    Test.assert(map.pointAtScreen(map.screenWidth / 2, map.screenHeight / 2) == null);
    return true;
}

(:test)
class TestPointRelay extends TakClient {
    var accept as Boolean = true;
    var lastReply as String = "";
    var lastRecipient as String = "";

    function initialize() {
        TakClient.initialize();
        relayEnabled = true;
    }

    function startRelayRuntime() as Void {}
    function stopRelayRuntime() as Void { relayRuntimeRunning = false; }
    function deliverEnvelope(envelope as Dictionary, listener as Toybox.Communications.ConnectionListener) as Void {}

    function queuePointReply(recipientUid as String, pointUid as String, text as String) as Boolean {
        lastReply = text;
        lastRecipient = recipientUid;
        return accept;
    }
}

(:test)
function pointReplyCapacity(logger) as Boolean {
    var queue = new OfflineRelayQueue();
    for (var i = 0; i < 20; i++) {
        Test.assert(queue.add({"messageId" => i.toString(), "recipientUid" => "sender",
            "text" => "Roger", "createdAt" => 100}, 100));
    }
    Test.assert(!queue.add({"messageId" => "overflow", "createdAt" => 100}, 100));
    Test.assertEqual(queue.replies.size(), 20);
    queue.remove("10");
    Test.assertEqual(queue.replies.size(), 19);
    Test.assertEqual(queue.replies[10].get("messageId"), "11");
    return true;
}

(:test)
function pointReplyExpiry(logger) as Boolean {
    var queue = new OfflineRelayQueue();
    queue.add({"messageId" => "old", "createdAt" => 100}, 100);
    queue.add({"messageId" => "recent", "createdAt" => 101}, 101);
    Test.assertEqual(queue.expire(86499), 0);
    Test.assertEqual(queue.expire(86500), 1);
    Test.assertEqual(queue.replies[0].get("messageId"), "recent");
    Test.assertEqual(queue.expire(86501), 1);
    Test.assertEqual(queue.replies.size(), 0);
    return true;
}

(:test)
function pointReplyRestore(logger) as Boolean {
    var queue = new OfflineRelayQueue();
    queue.restore([null, {"messageId" => 42},
        {"messageId" => "stable-id", "recipientUid" => "sender",
            "replyTo" => "sender", "pointUid" => "point", "text" => "In Position",
            "createdAt" => 100},
        {"messageId" => "future", "recipientUid" => "sender", "text" => "Roger", "createdAt" => 300}], 200);
    Test.assertEqual(queue.replies.size(), 1);
    Test.assert(queue.restoreFailed);
    Test.assertEqual(queue.replies[0].get("messageId"), "stable-id");
    var payload = queue.replies[0].get("payload") as Dictionary;
    Test.assertEqual(payload.get("recipientUid"), "sender");
    Test.assertEqual(payload.get("pointUid"), "point");
    queue.remove("not-present");
    Test.assertEqual(queue.replies.size(), 1);
    return true;
}

(:test)
function offlineRelayCoalescing(logger) as Boolean {
    var queue = new OfflineRelayQueue();
    queue.add({"messageId" => "active", "createdAt" => 100, "key" => "alert",
        "msgType" => "emergency", "payload" => {"state" => "ALERT"}}, 100);
    queue.add({"messageId" => "cancel", "createdAt" => 101, "key" => "alert",
        "msgType" => "emergency", "payload" => {"state" => "CANCEL"}}, 101);
    queue.remove("active");
    Test.assertEqual(queue.replies.size(), 1);
    Test.assertEqual(queue.replies[0].get("messageId"), "cancel");
    queue.add({"messageId" => "marker", "createdAt" => 101, "key" => "point",
        "msgType" => "marker", "payload" => {"uid" => "point"}}, 101);
    queue.add({"messageId" => "delete", "createdAt" => 102, "key" => "point",
        "msgType" => "marker_delete", "payload" => {"uid" => "point"}}, 102);
    Test.assertEqual(queue.replies.size(), 2);
    var restored = new OfflineRelayQueue();
    restored.restore(queue.replies, 200);
    Test.assertEqual(restored.replies.size(), 2);
    Test.assertEqual(restored.replies[1].get("messageId"), "delete");
    return true;
}

(:test)
function offlineLocationPendingPoint(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    var original = map.takClient;
    var relay = new TestPointRelay();
    relay.status = :idle;
    relay.pointReplies.replies = [];
    map.setTakClient(relay);
    Test.assert(map.addPoint(null, :neutral, "Pending point", "120000Z"));
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    var entry = relay.pointReplies.replies[0];
    var payload = entry.get("payload") as Dictionary;
    var id = payload.get("localId") as String;
    Test.assert(payload.get("lat") == null);
    var messageId = entry.get("messageId") as String;
    map.resolvePendingPoints(new Toybox.Position.Location({:latitude => 38.0, :longitude => -77.0, :format => :degrees}));
    Test.assert(map.pointLocations.hasKey(id));
    var resolvedLatitude = payload.get("lat") as Double;
    Test.assert(resolvedLatitude > 37.99999 && resolvedLatitude < 38.00001);
    Test.assertEqual(relay.pointReplies.replies[0].get("messageId"), messageId);
    map.deletePoint(id);
    Test.assert(!map.pointLocations.hasKey(id));
    Test.assertEqual(relay.pointReplies.replies.size(), 0);
    relay.pointReplies.replies = [];
    relay.savePointReplies();
    map.takClient = original;
    return true;
}

(:test)
function offlineAlertAndChatHandoff(logger) as Boolean {
    var relay = new TestPointRelay();
    relay.status = :idle;
    relay.pointReplies.replies = [];
    Test.assert(relay.activateManualAlert("Gunshot"));
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    relay.setAlerting(false);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    var cancellation = relay.pointReplies.replies[0];
    var payload = cancellation.get("payload") as Dictionary;
    Test.assertEqual(payload.get("state"), "CANCEL");
    Test.assertEqual(payload.get("alertType"), "Gunshot");
    relay.pointReplyInFlight = cancellation.get("messageId") as String;
    Test.assert(relay.activateManualAlert("Injury"));
    var newerId = relay.pointReplies.replies[0].get("messageId") as String;
    relay.onPointReplyComplete(cancellation.get("messageId") as String);
    Test.assertEqual(relay.pointReplies.replies.size(), 1);
    Test.assertEqual(relay.pointReplies.replies[0].get("messageId"), newerId);
    relay.sendChatReply("original-recipient", "Rgr");
    Test.assertEqual(relay.pointReplies.replies.size(), 2);
    var chat = relay.pointReplies.replies[1].get("payload") as Dictionary;
    Test.assertEqual(chat.get("replyTo"), "original-recipient");
    var restored = new OfflineRelayQueue();
    restored.restore(Application.Storage.getValue("pointReplies"), Time.now().value());
    Test.assertEqual(restored.replies.size(), 2);
    Test.assertEqual(restored.replies[1].get("messageId"), chat.get("messageId"));
    relay.pointReplies.replies = [];
    relay.savePointReplies();
    relay.alerting = false;
    relay.saveOfflineValue("manualAlertState", {"active" => false, "type" => "Manual Alert"});
    return true;
}

(:test)
function incomingPointClassification(logger) as Boolean {
    Test.assert(isIncomingMapPoint("a-n-G", {"how" => "h-g-i-g-o"}));
    Test.assert(!isIncomingMapPoint("a-f-G-U-C", {"how" => "h-e"}));
    Test.assert(!isIncomingMapPoint("a-f-G", {}));
    Test.assert(isIncomingMapPoint("a-f-G", {"isPoint" => true}));
    Test.assert(!isIncomingMapPoint("a-f-G", {"isPoint" => false, "how" => "h-e"}));
    Test.assert(isIncomingMapPoint("a-f-G-U-C", {"takv" => {"device" => "Map Marker"}}));
    Test.assert(!isIncomingMapPoint("b-t-f", {"how" => "h-e"}));
    Test.assertEqual(incomingPointSender({"senderUID" => "sender"}), "sender");
    Test.assertEqual(incomingPointSender({"link" => {"relation" => "p-p", "uid" => "creator"}}), "creator");
    Test.assertEqual(incomingPointSender({"link" => {"relation" => "other", "uid" => "not-sender"}}), "");
    Test.assertEqual(incomingPointRevision({"tStart" => "revision"}), "revision");
    return true;
}

(:test)
function bloodhoundIncomingPointsMenu(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    map.dismissedIncomingPoints = {};
    var mainMenu = buildMainMenu(app);
    Test.assertEqual(mainMenu.getItem(0).getLabel(), app.text(Rez.Strings.TextBloodhound));
    var mainMenuIds = RouteNavigation.platformMapAvailable()
        ? [:incomingPoints, :chat, :managePoints, :dropPoint, :sos, :map, :settings]
        : [:incomingPoints, :chat, :managePoints, :dropPoint, :sos, :settings];
    for (var i = 0; i < mainMenuIds.size(); i++) {
        Test.assertEqual(mainMenu.getItem(i).getId(), mainMenuIds[i]);
    }
    Test.assert(mainMenu.getItem(mainMenuIds.size()) == null);
    map.currentPosition = new Toybox.Position.Location({:latitude => 38.0, :longitude => -77.0, :format => :degrees});
    map.updateIncomingCot("menu-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null,
        {"isPoint" => true, "time" => "revision-1"});
    Test.assertEqual(map.incomingPointDetailLabel("cot-menu-point"), app.text(Rez.Strings.TextObstaclePoint) + " · 0 m");
    var menu = buildIncomingPointsMenu(app);
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(0).getLabel(), Toybox.WatchUi.loadResource(Rez.Strings.IncomingPointsRemoveAll));
    Test.assertEqual(menu.getItem(1).getId(), "cot-menu-point");
    Test.assertEqual(menu.getItem(1).getLabel(), "Checkpoint");
    Test.assert(menu.getItem(2) == null);
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    map.removeIncomingPoint("cot-menu-point", false);
    menu.onShow();
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), :empty);
    Test.assert(menu.getItem(2) == null);
    menu.onHide();
    return true;
}

(:test)
function bloodhoundRemoteAlerts(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    map.alertOrdering = {};
    map.alertSourceStates = {};
    map.dismissedIncomingPoints = {};
    var existingIncoming = map.incomingIds.slice(0, map.incomingIds.size());
    for (var existingIndex = 0; existingIndex < existingIncoming.size(); existingIndex++) {
        map.removeIncomingPoint(existingIncoming[existingIndex], false);
    }
    Test.assert(isIncomingAlert("b-a-o-tbl", {}));
    Test.assert(isIncomingAlert("a-f-G-U-C", {"emergency" => {"type" => "911 Alert"}}));
    Test.assert(isIncomingAlert("a-f-G-U-C", {"isAlert" => true}));
    Test.assert(!isIncomingAlert("a-f-G-U-C", {}));
    Test.assert(isIncomingAlertCleared("b-a-o-can", {}));
    Test.assert(isIncomingAlertCleared("b-a-o-tbl", {"emergency" => {"cancel" => "true"}}));
    Test.assert(isIncomingAlertCleared("a-f-G-U-C", {"isAlert" => true, "active" => false}));
    Test.assert(isIncomingAlertCleared("b-a-o-tbl", {"state" => "CANCEL"}));
    Test.assert(!isIncomingAlertCleared("b-a-o-tbl", {"emergency" => {"cancel" => false}}));
    Test.assert(!isIncomingAlertCleared("a-f-G-U-C", {"active" => false}));
    map.updateIncomingCot("alert-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null,
        {"isPoint" => true});
    var menu = buildIncomingPointsMenu(app);
    menu.onShow();
    map.updateIncomingCot("alert-first", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null, {});
    map.updateIncomingCot("alert-second", 38.0, -77.0, "a-f-G-U-C", "Patrol", null, null,
        {"isPoint" => true, "emergency" => {"type" => "911 Alert"}});
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), "cot-alert-second");
    Test.assertEqual(menu.getItem(1).getLabel(), "(" + Toybox.WatchUi.loadResource(Rez.Strings.IncomingAlertLabel) + ") Patrol");
    Test.assertEqual(menu.getItem(2).getId(), "cot-alert-first");
    Test.assertEqual(menu.getItem(3).getId(), "cot-alert-point");
    Test.assert(menu.getItem(4) == null);
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    var actions = buildIncomingPointActions(map, "cot-alert-second");
    Test.assertEqual(actions.getItem(1).getId(), :track);
    map.toggleBloodhound("cot-alert-second");
    var relay = new TestPointRelay();
    relay.incomingCotCallback = app.method(:onIncomingCot);
    relay.forwardEntity({"uid" => "alert-second", "type" => "a-f-G-U-C",
        "emergency" => {"cancel" => true}});
    Test.assert(!map.incomingDetails.hasKey("cot-alert-second"));
    Test.assert(!map.isBloodhoundActive());
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), "cot-alert-first");
    map.removeAllIncomingPoints();
    Test.assert(map.incomingDetails.hasKey("cot-alert-first"));
    Test.assert(!map.incomingDetails.hasKey("cot-alert-point"));
    map.toggleBloodhound("cot-alert-first");
    relay.forwardEntity({"uid" => "alert-first", "type" => "b-a-o-can"});
    Test.assert(!map.isBloodhoundActive());
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), :empty);
    map.updateIncomingCot("alert-first", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-1"});
    map.removeIncomingPoint("cot-alert-first", true);
    map.updateIncomingCot("alert-first", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-1"});
    Test.assert(!map.dismissedIncomingPoints.hasKey("cot-alert-first"));
    map.updateIncomingCot("alert-first", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-2"});
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), "cot-alert-first");
    map.toggleBloodhound("cot-alert-first");
    (map.incomingDetails.get("cot-alert-first") as Dictionary).put("staleDeadline", "2000-01-01T00:00:00Z");
    map.pruneIncomingEntities();
    Test.assert(map.isBloodhoundActive());
    Test.assert(map.incomingDetails.hasKey("cot-alert-first"));
    Test.assert(map.incomingDetails.get("cot-alert-first").get("stale") == true);
    map.updateIncomingCot("alert-user", 38.0, -77.0, "a-f-G-U-C", "User", null, null,
        {"isAlert" => true});
    map.toggleBloodhound("cot-alert-user");
    map.updateIncomingCot("alert-user", 38.0, -77.0, "a-f-G-U-C", "User", null, null, {});
    Test.assert(map.incomingDetails.hasKey("cot-alert-user"));
    Test.assert(!map.isBloodhoundActive());
    Test.assertEqual(menu.getItem(0).getId(), :removeAll);
    Test.assertEqual(menu.getItem(1).getId(), "cot-alert-first");
    map.removeIncomingPoint("cot-alert-user", false);
    menu.onHide();
    map.updateIncomingCot("alert-notify", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-1"});
    Test.assertEqual(map.pendingIncomingPoints.size(), 1);
    map.markIncomingPointsSeen();
    map.updateIncomingCot("alert-notify", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-1"});
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    relay.forwardEntity({"uid" => "alert-notify", "type" => "b-a-o-tbl", "state" => "CANCEL",
        "time" => "revision-1"});
    Test.assert(!map.incomingDetails.hasKey("cot-alert-notify"));
    return true;
}

(:test)
function incomingAlertLifecycleEdgeCases(logger) as Boolean {
    var map = new StandaloneMapView();
    map.setApplication(Application.getApp() as StandaloneApp);
    map.entityPruneTimer.stop();
    map.alertOrdering = {};
    map.alertSourceStates = {};
    map.dismissedIncomingPoints = {};
    map.updateIncomingCot("stale-alert", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-10", "stale" => "2000-01-01T00:00:00Z", "__source" => "source-a"});
    Test.assert(map.incomingDetails.hasKey("cot-stale-alert"));
    Test.assert(map.incomingDetails.get("cot-stale-alert").get("stale") == true);
    map.updateIncomingCot("stale-alert", 38.1, -77.1, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-11", "stale" => "2999-01-01T00:00:00Z", "__source" => "source-a"});
    Test.assert(map.incomingDetails.get("cot-stale-alert").get("stale") == false);

    map.updateIncomingCot("alert-locationless", null, null, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-20", "__source" => "source-a"});
    Test.assert(map.incomingDetails.hasKey("cot-alert-locationless"));
    Test.assert(!map.pointLocations.hasKey("cot-alert-locationless"));
    Test.assertEqual(buildIncomingPointActions(map, "cot-alert-locationless").getItem(0).getId(), :remove);
    map.updateIncomingCot("alert-locationless", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-21", "__source" => "source-a"});
    map.updateIncomingCot("alert-locationless", null, null, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-22", "__source" => "source-a"});
    Test.assert(map.pointLocations.hasKey("cot-alert-locationless"));

    map.updateIncomingCot("alert-order", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-30", "__source" => "source-a"});
    map.updateIncomingCot("alert-order", 39.0, -78.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-29", "__source" => "source-a"});
    var orderedLatitude = (map.pointLocations.get("cot-alert-order") as Position.Location).toDegrees()[0];
    Test.assert(orderedLatitude > 37.99 && orderedLatitude < 38.01);
    map.updateIncomingCot("alert-order", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-29", "__source" => "source-a"});
    Test.assert(map.incomingDetails.hasKey("cot-alert-order"));
    Test.assert(map.incomingDetails.get("cot-alert-order").get("isAlert") == true);
    map.updateIncomingCot("alert-order", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-31", "__source" => "source-a"});
    Test.assert(!map.incomingDetails.hasKey("cot-alert-order"));
    map.updateIncomingCot("alert-order", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-30", "__source" => "source-b"});
    Test.assert(!map.incomingDetails.hasKey("cot-alert-order"));
    map.updateIncomingCot("alert-order", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-32", "__source" => "source-b"});
    Test.assert(map.incomingDetails.hasKey("cot-alert-order"));

    map.updateIncomingCot("duplicate", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-40", "__source" => "source-a"});
    map.updateIncomingCot("duplicate", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-40", "__source" => "source-b"});
    Test.assertEqual((map.alertSourceStates.get("cot-duplicate") as Dictionary).size(), 2);
    map.removeIncomingAlertSource("source-a");
    Test.assert(map.incomingDetails.hasKey("cot-duplicate"));
    Test.assertEqual((map.alertSourceStates.get("cot-duplicate") as Dictionary).size(), 1);

    map.removeIncomingPoint("cot-duplicate", true);
    map.updateIncomingCot("duplicate", 38.1, -77.1, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-41", "__source" => "source-b"});
    Test.assert(!map.incomingDetails.hasKey("cot-duplicate"));
    Test.assert(map.dismissedIncomingPoints.hasKey("cot-duplicate"));
    map.updateIncomingCot("duplicate", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-40", "__source" => "source-b"});
    Test.assert(map.dismissedIncomingPoints.hasKey("cot-duplicate"));
    map.updateIncomingCot("duplicate", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-41", "__source" => "source-b"});
    Test.assert(!map.dismissedIncomingPoints.hasKey("cot-duplicate"));
    map.updateIncomingCot("duplicate", 38.2, -77.2, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-42", "__source" => "source-b"});
    Test.assert(map.incomingDetails.hasKey("cot-duplicate"));

    map.updateIncomingCot("persisted-alert", 38.0, -77.0, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-50", "__source" => "source-a"});
    map.removeIncomingPoint("cot-persisted-alert", true);
    var restored = new StandaloneMapView();
    restored.setApplication(Application.getApp() as StandaloneApp);
    restored.entityPruneTimer.stop();
    Test.assert(restored.dismissedIncomingPoints.hasKey("cot-persisted-alert"));
    restored.updateIncomingCot("persisted-alert", 38.1, -77.1, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-51", "__source" => "source-a"});
    Test.assert(!restored.incomingDetails.hasKey("cot-persisted-alert"));
    restored.updateIncomingCot("persisted-alert", null, null, "b-a-o-can", "Medic", null, null,
        {"time" => "revision-51", "__source" => "source-a"});
    Test.assert(!restored.dismissedIncomingPoints.hasKey("cot-persisted-alert"));
    restored.updateIncomingCot("persisted-alert", 38.2, -77.2, "b-a-o-tbl", "Medic", null, null,
        {"time" => "revision-52", "__source" => "source-a"});
    Test.assert(restored.incomingDetails.hasKey("cot-persisted-alert"));

    var deviceId = System.getDeviceSettings().uniqueIdentifier;
    if (deviceId != null) {
        map.updateIncomingCot(deviceId, 38.0, -77.0, "b-a-o-tbl", "Medic", null, null, {"senderUID" => deviceId, "time" => "revision-40"});
        Test.assert(!map.incomingDetails.hasKey("cot-" + deviceId));
    }
    Test.assertEqual(incomingPointSender({"link" => {"relation" => "p-p", "uid" => "sender-parent"}}), "sender-parent");
    Test.assertEqual(incomingPointCategory("b-a-o-tbl", {"emergency" => {"type" => "911 Alert"}}), "911 Alert");
    return true;
}

(:test)
function bulkIncomingPointRemoval(logger) as Boolean {
    var map = new StandaloneMapView();
    map.setApplication(Application.getApp() as StandaloneApp);
    map.entityPruneTimer.stop();
    map.dismissedIncomingPoints = {};
    var localPointCount = map.pointOrder.size();
    map.updateIncomingCot("bulk-first", 38.0, -77.0, "a-n-G", "First", null, null,
        {"isPoint" => true, "time" => "revision-1"});
    map.updateIncomingCot("bulk-user", 38.0, -77.0, "a-f-G-U-C", "User", null, null, {});
    map.updateIncomingCot("bulk-last", 38.0, -77.0, "a-f-G", "Last", null, null,
        {"isPoint" => true, "time" => "revision-1"});
    map.bloodhoundPointId = "cot-bulk-first";
    map.bloodhoundProximityNotified = true;
    map.markersDirty = false;
    map.removeAllIncomingPoints();
    Test.assertEqual(map.incomingIds.size(), 1);
    Test.assertEqual(map.incomingIds[0], "cot-bulk-user");
    Test.assert(map.pointLocations.hasKey("cot-bulk-user"));
    Test.assert(!map.pointLocations.hasKey("cot-bulk-first"));
    Test.assert(!map.pointLocations.hasKey("cot-bulk-last"));
    Test.assert(!map.incomingDetails.hasKey("cot-bulk-first"));
    Test.assert(!map.incomingLastSeen.hasKey("cot-bulk-last"));
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    Test.assertEqual(map.pointOrder.size(), localPointCount);
    Test.assert(!map.isBloodhoundActive());
    Test.assert(!map.bloodhoundProximityNotified);
    Test.assert(map.markersDirty);
    Test.assertEqual(map.dismissedIncomingPoints.size(), 2);
    map.updateIncomingCot("bulk-first", 38.0, -77.0, "a-n-G", "First", null, null,
        {"isPoint" => true, "time" => "revision-1"});
    Test.assert(!map.pointLocations.hasKey("cot-bulk-first"));
    map.updateIncomingCot("bulk-first", 38.0, -77.0, "a-n-G", "First", null, null,
        {"isPoint" => true, "time" => "revision-2"});
    Test.assert(map.pointLocations.hasKey("cot-bulk-first"));
    map.removeAllIncomingPoints();
    map.removeAllIncomingPoints();
    Test.assertEqual(map.incomingIds.size(), 1);
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    return true;
}

(:test)
function incomingPointWorkflow(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    map.dismissedIncomingPoints = {};
    var originalClient = map.takClient;
    var relay = new TestPointRelay();
    map.setTakClient(relay);
    var localPointCount = map.pointOrder.size();
    var metadata = {"isPoint" => true, "senderUID" => "sender", "time" => "revision-1"};
    map.updateIncomingCot("test-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null, metadata);
    Test.assert(map.pointLocations.hasKey("cot-test-point"));
    Test.assertEqual(map.pendingIncomingPoints.size(), 1);
    Test.assertEqual(map.pointOrder.size(), localPointCount);
    Test.assert(map.acknowledgeIncomingPoint("cot-test-point"));
    Test.assert(map.isBloodhoundTarget("cot-test-point"));
    Test.assertEqual(map.getBloodhoundTitle(), "Checkpoint");
    Test.assertEqual(relay.lastRecipient, "sender");
    Test.assertEqual(relay.lastReply, "Roger, bloodhounding to Checkpoint");
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    map.updateIncomingCot("test-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null, metadata);
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    relay.accept = false;
    Test.assert(!map.markIncomingPointInPosition("cot-test-point"));
    Test.assert(map.isBloodhoundTarget("cot-test-point"));
    Test.assert(map.pointLocations.hasKey("cot-test-point"));
    relay.accept = true;
    Test.assert(map.markIncomingPointInPosition("cot-test-point"));
    Test.assertEqual(relay.lastReply, "In Position at Checkpoint");
    Test.assert(!map.isBloodhoundActive());
    Test.assert(!map.pointLocations.hasKey("cot-test-point"));
    map.updateIncomingCot("test-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null, metadata);
    Test.assert(!map.pointLocations.hasKey("cot-test-point"));
    metadata.put("time", "revision-2");
    map.updateIncomingCot("test-point", 38.0, -77.0, "a-n-G", "Checkpoint", null, null, metadata);
    Test.assertEqual(map.pendingIncomingPoints.size(), 1);
    map.incomingLastSeen.put("cot-test-point", Time.now().value() - 301);
    Test.assert(map.pruneIncomingEntities());
    Test.assertEqual(map.pendingIncomingPoints.size(), 0);
    Test.assert(!map.pointLocations.hasKey("cot-test-point"));
    map.updateIncomingCot("portal-point", 38.0, -77.0, "a-f-G-U-C", "Portal", "Red", "Team Member",
        {"takv" => {"device" => "Map Marker"}, "time" => "revision-1"});
    Test.assertEqual(map.incomingUserGroups(true).size(), 0);
    Test.assert(map.isIncomingUserVisible("cot-portal-point"));
    map.removeIncomingPoint("cot-portal-point", false);
    map.takClient = originalClient;
    return true;
}

class BloodhoundSyncHarness {
    var sync as BloodhoundSync;
    var target as Dictionary? = null;
    var sent as Array = [];
    var errors as Array = [];
    var startResult as Boolean = true;
    var stopResult as Boolean = true;
    var updateResult as Boolean = true;
    var sendResult as Boolean = true;
    var nextIds as Array = [];
    var clockValue as Number = 1000;

    function initialize() {
        sync = new BloodhoundSync();
        sync.relaySession = "fixture-link-1";
        sync.activeTargetCallback = method(:activeTarget);
        sync.startTrackingCallback = method(:startTracking);
        sync.stopTrackingCallback = method(:stopTracking);
        sync.updateTrackingCallback = method(:updateTracking);
        sync.sendCallback = method(:send);
        sync.reportErrorCallback = method(:reportError);
        sync.sessionIdCallback = method(:nextSessionId);
        sync.clockCallback = method(:clock);
    }

    function activeTarget() as Dictionary? { return target; }

    function startTracking(value as Dictionary) as Boolean {
        if (startResult) { target = value; }
        return startResult;
    }

    function stopTracking(uid as String) as Boolean {
        if (stopResult) { target = null; }
        return stopResult;
    }

    function updateTracking(value as Dictionary) as Boolean { return updateResult; }

    function send(msgType as String, payload as Dictionary) as Boolean {
        if (sendResult) { sent.add({"msgType" => msgType, "payload" => payload}); }
        return sendResult;
    }

    function reportError(message as String) as Void { errors.add(message); }

    function nextSessionId() as String {
        if (nextIds.size() == 0) { return sync.randomHex(8) + "-2222-4222-8222-222222222222"; }
        var id = nextIds[0] as String;
        nextIds.remove(id);
        return id;
    }

    function clock() as Number { return clockValue; }

    function lastType() as String { return (sent[sent.size() - 1] as Dictionary).get("msgType") as String; }

    function lastPayload() as Dictionary { return (sent[sent.size() - 1] as Dictionary).get("payload") as Dictionary; }
}

function bloodhoundTestTarget(uid as String, latitude as Double) as Dictionary {
    return {"uid" => uid, "callsign" => uid, "lat" => latitude, "lon" => 20.0d, "hae" => 0.0d};
}

function bloodhoundFixture(action as String) as Dictionary {
    return {"relaySession" => "fixture-link-1", "bloodhoundVersion" => 1,
        "command_id" => "22222222-2222-4222-8222-222222222222",
        "session_id" => "11111111-1111-4111-8111-111111111111", "action" => action,
        "target_uid" => "remote-1", "target_callsign" => "Alpha",
        "lat" => 38.5d, "lon" => -77.2d, "hae" => 100};
}

function bloodhoundAck(command as Dictionary, ok as Boolean) as Dictionary {
    var result = {};
    var keys = ["relaySession", "bloodhoundVersion", "command_id", "session_id", "action", "target_uid"];
    for (var index = 0; index < keys.size(); index++) { result.put(keys[index], command.get(keys[index])); }
    result.put("ok", ok);
    if (!ok) { result.put("error", "Rejected"); }
    return result;
}

(:test)
function bloodhoundLocalTargetSync(logger) as Boolean {
    var harness = new BloodhoundSyncHarness();
    harness.nextIds = ["11111111-1111-4111-8111-111111111111"];
    harness.sync.connectionChanged(true);
    harness.target = bloodhoundTestTarget("uid-1", 10.0d);
    harness.sync.localTargetChanged();
    Test.assertEqual(harness.lastType(), "bloodhound_control");
    Test.assertEqual(harness.lastPayload().get("action"), "start");
    Test.assertEqual(harness.lastPayload().get("session_id"), "11111111-1111-4111-8111-111111111111");
    Test.assertEqual(harness.lastPayload().get("target_uid"), "uid-1");
    Test.assertEqual(harness.lastPayload().get("lat"), 10.0d);

    harness.sync.receiveResult(bloodhoundAck(harness.lastPayload(), true));
    Test.assertEqual(harness.sync.pending.size(), 0);

    // Moving the same target updates rather than restarting the session.
    harness.target = bloodhoundTestTarget("uid-1", 11.0d);
    harness.sync.localTargetChanged();
    Test.assertEqual(harness.lastPayload().get("action"), "update");
    Test.assertEqual(harness.lastPayload().get("session_id"), "11111111-1111-4111-8111-111111111111");
    Test.assertEqual(harness.sync.pending.size(), 1);
    harness.sync.receiveResult(bloodhoundAck(harness.lastPayload(), true));
    Test.assertEqual(harness.sync.pending.size(), 0);

    harness.target = null;
    harness.sync.localTargetChanged();
    Test.assertEqual(harness.lastPayload().get("action"), "stop");
    Test.assertEqual(harness.lastPayload().get("session_id"), "11111111-1111-4111-8111-111111111111");
    Test.assert(harness.lastPayload().get("lat") == null);
    Test.assert(harness.sync.sessionId == null);
    Test.assertEqual(harness.errors.size(), 0);
    return true;
}

(:test)
function bloodhoundPhoneControl(logger) as Boolean {
    var harness = new BloodhoundSyncHarness();
    harness.sync.connectionChanged(true);
    var command = bloodhoundFixture("start");
    harness.sync.receiveControl(command);
    Test.assertEqual(harness.lastType(), "bloodhound_control_result");
    Test.assertEqual(harness.lastPayload().get("ok"), true);
    Test.assertEqual(harness.lastPayload().get("session_id"), command.get("session_id"));
    Test.assertEqual(harness.lastPayload().get("command_id"), command.get("command_id"));
    Test.assertEqual(harness.lastPayload().get("relaySession"), "fixture-link-1");
    Test.assertEqual(harness.lastPayload().get("bloodhoundVersion"), 1);
    Test.assertEqual(harness.lastPayload().get("target_uid"), "remote-1");
    Test.assertEqual(harness.target.get("callsign"), "Alpha");

    harness.sync.receiveControl(bloodhoundFixture("update"));
    Test.assertEqual(harness.lastPayload().get("ok"), true);
    harness.updateResult = false;
    harness.sync.receiveControl(bloodhoundFixture("update"));
    Test.assertEqual(harness.lastPayload().get("ok"), false);
    harness.sync.receiveControl(bloodhoundFixture("stop"));
    Test.assertEqual(harness.lastPayload().get("ok"), true);
    Test.assert(harness.target == null);

    harness.sync.receiveControl(bloodhoundFixture("update"));
    Test.assertEqual(harness.lastPayload().get("ok"), false);

    command = bloodhoundFixture("start");
    command.put("session_id", "33333333-3333-4333-8333-333333333333");
    command.put("lat", "38.5");
    harness.sync.receiveControl(command);
    Test.assertEqual(harness.lastPayload().get("ok"), false);
    Test.assertEqual(harness.lastPayload().get("error"), "Tracking target has no valid location");

    var before = harness.sent.size();
    harness.sync.receiveControl(bloodhoundFixture("launch"));
    Test.assertEqual(harness.sent.size(), before);
    return true;
}

(:test)
function bloodhoundConflictAndTimeout(logger) as Boolean {
    var harness = new BloodhoundSyncHarness();
    harness.nextIds = ["00000000-1111-4111-8111-111111111111"];
    harness.sync.connectionChanged(true);
    harness.target = bloodhoundTestTarget("uid-1", 10.0d);
    harness.sync.localTargetChanged();
    Test.assertEqual(harness.sync.sessionId, "00000000-1111-4111-8111-111111111111");

    // The lower session id wins when both sides start at once.
    harness.sync.receiveControl(bloodhoundFixture("start"));
    Test.assertEqual(harness.lastPayload().get("ok"), false);
    Test.assertEqual(harness.lastPayload().get("error"), "Superseded by simultaneous tracking start");
    Test.assertEqual(harness.sync.sessionId, "00000000-1111-4111-8111-111111111111");

    harness.clockValue += BLOODHOUND_ACK_TIMEOUT_SECONDS + 1;
    harness.sync.checkTimeouts();
    Test.assert(harness.sync.sessionId == null);
    Test.assertEqual(harness.sync.pending.size(), 0);
    Test.assertEqual(harness.errors.size(), 1);

    // Dropping the relay retires the session and stops further commands.
    harness.sync.connectionChanged(false);
    var before = harness.sent.size();
    harness.target = bloodhoundTestTarget("uid-4", 10.0d);
    harness.sync.localTargetChanged();
    Test.assertEqual(harness.sent.size(), before);
    return true;
}

(:test)
function bloodhoundMapTargetResolution(logger) as Boolean {
    var map = new TestMapSelectionView();
    var center = new Position.Location({:latitude => 1.0, :longitude => 2.0, :format => :degrees});
    map.pointLocations.put("local", center);
    map.pointDetails.put("local", {"title" => "Local marker", "type" => :friendly});
    Test.assertEqual(map.bloodhoundTargetUid("local"), "garmin-marker-local");
    Test.assertEqual(map.bloodhoundPointIdForUid("garmin-marker-local"), "local");
    Test.assertEqual(map.bloodhoundTargetFor("local").get("callsign"), "Local marker");
    var latitude = map.bloodhoundTargetFor("local").get("lat") as Double;
    Test.assert(latitude > 0.999d && latitude < 1.001d);

    map.updateIncomingCot("remote-1", 3.0, 4.0, "a-f-G-U-C", "Alpha", "Blue", null, {});
    Test.assertEqual(map.bloodhoundTargetUid("cot-remote-1"), "remote-1");
    Test.assertEqual(map.bloodhoundPointIdForUid("remote-1"), "cot-remote-1");
    Test.assertEqual(map.bloodhoundTargetFor("cot-remote-1").get("callsign"), "Alpha");
    Test.assert(map.bloodhoundPointIdForUid("missing-uid") == null);

    Test.assert(map.bloodhoundTarget() == null);
    Test.assert(map.startBloodhoundFromPhone({"uid" => "remote-1"}));
    Test.assertEqual(map.bloodhoundPointId, "cot-remote-1");
    Test.assertEqual(map.bloodhoundTarget().get("uid"), "remote-1");
    Test.assert(!map.startBloodhoundFromPhone({"uid" => "missing-uid"}));
    Test.assert(map.updateBloodhoundFromPhone({"uid" => "remote-1"}));
    Test.assert(!map.stopBloodhoundFromPhone("other-uid"));
    Test.assert(map.stopBloodhoundFromPhone("remote-1"));
    Test.assert(map.bloodhoundPointId == null);
    map.removeIncomingPoint("cot-remote-1", false);
    return true;
}

(:test)
function phoneManagedSettingsLock(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var callsign = app.getCallsign();
    var team = app.getMyTeamColor();
    var roleCategory = app.getMyRoleCategory();
    var role = app.getMyRole();
    var interval = app.getReportingInterval(:constant);
    var dynamic = app.isDynamicReportingEnabled();

    Test.assert(app.applyPhoneSettings({"team" => "Chartreuse"}) != null);
    Test.assert(app.applyPhoneSettings({"role" => "Barista"}) != null);
    Test.assert(app.applyPhoneSettings({"reportIntSecs" => 0}) != null);
    Test.assert(!app.isPhoneManagedSettings());

    Test.assert(app.applyPhoneSettings({"callsign" => "Ghost", "team" => "Red", "role" => "Medic",
        "reportIntSecs" => 45, "phoneManagedSettings" => true}) == null);
    Test.assertEqual(app.getCallsign(), "Ghost");
    Test.assertEqual(app.getMyTeamColor(), "Red");
    Test.assertEqual(app.getMyRole(), "Medic");
    Test.assertEqual(app.getMyRoleCategory(), "MIL");
    Test.assertEqual(app.getReportingInterval(:constant), 45);
    Test.assert(!app.isDynamicReportingEnabled());
    Test.assert(app.isPhoneManagedSettings());
    Test.assertEqual(app.buildWatchSettings().get("callsign"), "Ghost");
    Test.assertEqual(app.buildWatchSettings().get("phoneManagedSettings"), true);

    var menu = buildDevicePreferencesMenu(app);
    Test.assertEqual(menu.getItem(0).getSubLabel(), "Ghost (Phone)");
    Test.assertEqual(menu.getItem(5).getSubLabel(), "Phone Managed");
    var delegate = new DevicePreferencesDelegate(app, menu);
    delegate.onSelect(menu.getItem(0));
    delegate.onSelect(menu.getItem(5));
    var settingsMenu = buildSettingsMenu(app);
    Test.assertEqual(settingsMenu.getItem(settingsMenu.findItemById(:networkPreferences)).getSubLabel(), "Locked");

    // Losing the relay returns the settings to the watch.
    Test.assert(app.applyPhoneSettings(null) == null);
    Test.assert(!app.isPhoneManagedSettings());
    Test.assert(buildDevicePreferencesMenu(app).getItem(0).getSubLabel() == null);

    app.setCallsign(callsign);
    app.setMyTeamColor(team);
    app.setMyRole(roleCategory, role);
    app.setReportingInterval(:constant, interval);
    app.setDynamicReportingEnabled(dynamic);
    return true;
}

(:test)
function selectedMapUserMenuOffersChatAboveBloodhound(logger) as Boolean {
    var map = new TestMapSelectionView();
    var app = map.application;
    var previousChats = app.chats;
    app.chats = new ChatConversations();
    map.updateIncomingCot("remote", 0.0, 0.1, "a-f-G-U-C", "Alpha", "Blue", null, {});
    var menu = buildIncomingPointActions(map, "cot-remote");
    Test.assertEqual(menu.getItem(0).getId(), :range);
    Test.assertEqual(menu.getItem(1).getId(), :chat);
    Test.assertEqual(menu.getItem(1).getLabel(), Toybox.WatchUi.loadResource(Rez.Strings.MenuTitleChat));
    Test.assertEqual(menu.getItem(2).getId(), :track);
    Test.assertEqual(menu.getItem(2).getLabel(), app.text(Rez.Strings.TextBloodhound));
    Test.assertEqual(menu.getItem(3).getId(), :remove);
    Test.assertEqual(menu.getItem(4).getId(), :cancel);
    Test.assert(menu.getItem(5) == null);

    var room = incomingUserChatRoom(map, "cot-remote") as Dictionary;
    Test.assertEqual(room.get("uid"), "remote");
    Test.assertEqual(room.get("title"), "Alpha");
    Test.assertEqual(room.get("isGroup"), false);

    map.toggleBloodhound("cot-remote");
    Test.assert(map.isBloodhoundTarget("cot-remote"));
    Test.assertEqual(map.bloodhoundTarget().get("uid"), "remote");
    menu = buildIncomingPointActions(map, "cot-remote");
    Test.assertEqual(menu.getItem(1).getId(), :chat);
    Test.assertEqual(menu.getItem(2).getLabel(), app.text(Rez.Strings.TextStopBloodhound));
    map.toggleBloodhound("cot-remote");

    map.updateIncomingCot("marker", 0.0, 0.1, "a-n-G", "Marker", null, null, {"isPoint" => true});
    map.updateIncomingCot("alert", 0.0, 0.1, "b-a-o-tbl", "Medic", null, null, {});
    map.updateIncomingCot("broadcast", 0.0, 0.1, "a-f-G-U-C", "All", null, null, {});
    (map.incomingDetails.get("cot-broadcast") as Dictionary).put("uid", "All Chat Rooms");
    var ids = ["cot-marker", "cot-alert", "cot-broadcast"];
    for (var i = 0; i < ids.size(); i++) {
        Test.assert(incomingUserChatUid(map, ids[i] as String) == null);
        var other = buildIncomingPointActions(map, ids[i] as String);
        for (var j = 0; other.getItem(j) != null; j++) { Test.assert(other.getItem(j).getId() != :chat); }
    }
    var deviceId = System.getDeviceSettings().uniqueIdentifier;
    if (deviceId != null) {
        map.updateIncomingCot(deviceId, 0.0, 0.1, "a-f-G-U-C", "Me", null, null, {});
        var selfId = "cot-" + deviceId;
        if (map.incomingDetails.hasKey(selfId)) { Test.assert(incomingUserChatUid(map, selfId) == null); }
    }
    app.chats = previousChats;
    return true;
}