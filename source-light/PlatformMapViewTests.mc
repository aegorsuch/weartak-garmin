import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

(:test)
class LightMapDrawingCapture {
    var bitmaps as Array = [];
    var labels as Array = [];
    function setColor(foreground, background) {}
    function clear() {}
    function fillRectangle(x, y, width, height) {}
    function drawBitmap(x, y, image) { bitmaps.add([x, y, image]); }
    function drawText(x, y, font, text, justification) { labels.add([x, y, text]); }
}

(:test)
function lightMapPlotsAndClipsAcrossDateline(logger) as Boolean {
    var map = new RouteNavigation.PlatformMapView();
    map.setScreenVisibleArea(5, 10, 200, 200);
    map.setMapVisibleArea(new Position.Location({:latitude => 10.0, :longitude => 170.0, :format => :degrees}),
        new Position.Location({:latitude => 0.0, :longitude => -170.0, :format => :degrees}));
    var marker = map.newPlatformMarker(new Position.Location({:latitude => 5.0, :longitude => -175.0, :format => :degrees}));
    marker.setIcon("icon", 2, 3);
    marker.setLabel("point");
    var outside = map.newPlatformMarker(new Position.Location({:latitude => 5.0, :longitude => 0.0, :format => :degrees}));
    outside.setLabel("outside");
    map.setMapMarker([marker, outside]);
    var capture = new LightMapDrawingCapture();
    map.drawMarkers(capture);
    Test.assertEqual(capture.bitmaps.size(), 1);
    Test.assertEqual(capture.labels.size(), 1);
    Test.assertEqual(capture.bitmaps[0][0], 153);
    Test.assertEqual(capture.bitmaps[0][1], 107);
    Test.assertEqual(capture.labels[0][2], "point");
    map.clear();
    map.drawMarkers(capture);
    Test.assertEqual(capture.labels.size(), 1);
    return true;
}

(:test)
class LightMapKey {
    var key;
    function initialize(value) { key = value; }
    function getKey() { return key; }
}

(:test)
class LightMapZoomCapture {
    var scales as Array = [];
    var panDirection;
    var selected;
    var dropped;
    var previewSet = false;
    var screenWidth = 176;
    var screenHeight = 176;
    function zoom(scale) { scales.add(scale); }
    function pan(direction) { panDirection = direction; }
    function showMapItemsAtScreen(x, y) { selected = [x, y]; }
    function dropAtScreen(x, y) { dropped = [x, y]; }
    function setPreviewMode() { previewSet = true; }
    function snapToSelf() {}
    function showLayersMenu() {}
}

(:test)
class LightMapRelay extends TakClient {
    var syncRequests = 0;
    function isConnected() as Boolean { return true; }
    function transmit(msgType as String, payload as Dictionary) as Void {
        if (msgType.equals("entity_sync_request")) { syncRequests++; }
    }
}

(:test)
function lightMapButtonsProvideZoomAndActions(logger) as Boolean {
    var view = new LightMapZoomCapture();
    var delegate = new RouteNavigation.ButtonMapDelegate(view, false, Application.getApp() as StandaloneApp);
    Test.assert(delegate.onKey(new LightMapKey(WatchUi.KEY_UP)));
    Test.assert(delegate.onKey(new LightMapKey(WatchUi.KEY_DOWN)));
    Test.assertEqual(view.scales.size(), 2);
    Test.assertEqual(view.scales[0], 0.5);
    Test.assertEqual(view.scales[1], 2.0);
    var menu = RouteNavigation.buildButtonMapMenu();
    Test.assert(menu.findItemById(:panUp) >= 0);
    Test.assert(menu.findItemById(:selectCenter) >= 0);
    Test.assert(menu.findItemById(:dropCenter) >= 0);
    Test.assert(menu.findItemById(:layers) >= 0);
    var actions = new RouteNavigation.ButtonMapMenuDelegate(view, Application.getApp() as StandaloneApp);
    actions.perform(:panLeft);
    Test.assertEqual(view.panDirection, WatchUi.SWIPE_LEFT);
    actions.perform(:selectCenter);
    Test.assertEqual(view.selected[0], 88);
    Test.assertEqual(view.selected[1], 88);
    actions.perform(:dropCenter);
    Test.assertEqual(view.dropped[0], 88);
    Test.assertEqual(view.dropped[1], 88);
    Test.assert(view.previewSet);
    return true;
}

(:test)
function lightAppHidesMapAndLoadsStatusEditor(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    Test.assert(!RouteNavigation.platformMapAvailable());
    Test.assert(buildMainMenu(app).findItemById(:map) < 0);
    map.pointLocations.put("light-test-marker", RouteNavigation.location({"lat" => 38.0, "lon" => -77.0}));
    map.pointDetails.put("light-test-marker", {"title" => "Test marker", "type" => :friendly});
    var actions = buildPickerTargetActions(map, "light-test-marker");
    Test.assert(actions.findItemById(:showOnMap) < 0);
    Test.assert(actions.findItemById(:track) >= 0);
    Test.assert(!applyPickerTargetAction(map, "light-test-marker", :showOnMap));
    var statusMenu = UserStatus.buildUserStatusMenu(app, :lace);
    var editor = new UserStatus.UserStatusEditorDelegate(app, :lace, statusMenu.getItem(0));
    var editorMenu = editor.build();
    var groups = createMenu("Urgent WIA");
    UserStatus.addUserStatusCountGroups(groups);
    var counts = createMenu("Urgent WIA");
    addProfileNumberValues(counts, 90, 99, 1);
    Test.assertEqual(editorMenu.getItem(0).getId(), "liquid");
    Test.assertEqual(groups.getItem(9).getId(), 90);
    Test.assertEqual(counts.getItem(9).getId(), 99);
    var stats = System.getSystemStats();
    System.println("TAK light app simulator used memory: " + stats.usedMemory.toString());
    return true;
}

(:test)
function lightPhoneRelayStaysUnavailable(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var relay = app.getTakClient();
    Test.assert(!relay.phoneRelayAvailable());
    relay.connect();
    Test.assertEqual(relay.status, :idle);
    var menu = buildTakRelayMenu(app);
    Test.assertEqual(menu.getItem(menu.findItemById(:atakRelayToggle)).getSubLabel(), "Unavailable");
    Test.assertEqual(menu.getItem(menu.findItemById(:wearTakCompanionRelay)).getSubLabel(), "Unavailable");
    var statusMenu = UserStatus.buildUserStatusMenu(app, :lace);
    Test.assertEqual(statusMenu.getItem(statusMenu.findItemById(:statusInfo)).getSubLabel(), "Unavailable");
    return true;
}

(:test)
function lightAppReceivesUserPositions(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var map = app.getMapView();
    var previousRelay = map.takClient;
    var relay = new LightMapRelay();
    map.takClient = relay;
    map.phoneUserIdentityReady = true;
    for (var i = 0; i < 20; i++) {
        map.updateIncomingCot("light-test-" + i.toString(), 38.0, -77.0,
            "a-f-G-U-C", "User " + i.toString(), "Blue", null, {"isUser" => true});
    }
    Test.assertEqual(map.phoneRelayUserCount(), RouteNavigation.phoneUserLimit());
    Test.assert(map.phoneUserMapIncomplete);
    Test.assertEqual(relay.syncRequests, 0);
    map.updateIncomingCot("light-legacy", 38.0, -77.0,
        "a-f-G-U-C", "Legacy", "Blue", null, {});
    Test.assert(!map.incomingDetails.hasKey("cot-light-legacy"));
    map.updateIncomingCot("light-test-0", 39.0, -77.0,
        "a-f-G-U-C", "Updated", "Blue", null, {"isUser" => true});
    var sources = map.userSourceStates.get("light-test-0") as Dictionary;
    Test.assertEqual((sources.get("phone-relay") as RouteNavigation.IncomingUserSource).latitude, 39.0);
    map.updateIncomingCot("light-direct", 38.0, -77.0,
        "a-f-G-U-C", "Direct", "Blue", null, {"isUser" => true, "__source" => "sitx"});
    Test.assert(map.incomingDetails.hasKey("cot-light-direct"));
    var capture = new LightMapDrawingCapture();
    RouteNavigation.drawPhoneUserLimitWarning(capture, 176, 176, map.phoneUserMapIncomplete);
    Test.assertEqual(capture.labels[0][2], "MAP INCOMPLETE");
    System.println("TAK light app simulator memory after 20 user updates: " + System.getSystemStats().usedMemory.toString());
    map.applyPhoneUserLifecycle("snapshot", {"entities" => [], "excludedUids" =>
        ["phone", System.getDeviceSettings().uniqueIdentifier], "truncated" => false});
    Test.assert(!map.phoneUserMapIncomplete);
    Test.assertEqual(map.phoneRelayUserCount(), 0);
    Test.assert(map.incomingDetails.hasKey("cot-light-direct"));
    map.applyPhoneUserLifecycle("snapshot", {"entities" => [], "excludedUids" =>
        ["phone", System.getDeviceSettings().uniqueIdentifier], "truncated" => true});
    Test.assert(map.phoneUserMapIncomplete);
    map.applyPhoneUserLifecycle("reset", {});
    Test.assert(!map.phoneUserMapIncomplete);
    map.removeIncomingUserSource("light-direct", "sitx");
    map.takClient = previousRelay;
    return true;
}

(:test)
function lightRouteCapacityWarnsAndPreservesPreviousRoute(logger) as Boolean {
    var map = (Application.getApp() as StandaloneApp).getMapView();
    map.receiveRoute("routes_reset", {"routeVersion" => 1});
    map.routeDataIncomplete = false;
    map.receiveRoute("route", RouteFixtures.payload("light", "one", 16));
    Test.assertEqual(map.routeStore.routes.size(), 1);
    var previous = map.routeStore.find("light", "one");
    map.followingRouteId = map.routeStore.routeId(previous);
    map.bloodhoundPointId = map.routeStore.pointId(previous, 0);
    map.receiveRoute("route", RouteFixtures.payload("light", "one", 17));
    Test.assertEqual((map.routeStore.find("light", "one").get("points") as Array).size(), 16);
    Test.assert(map.routeDataIncomplete);
    Test.assert(map.followingRouteId == null && map.bloodhoundPointId == null);
    map.receiveRoute("routes_reset", {"routeVersion" => 1});
    Test.assert(map.routeDataIncomplete);
    map.applyPhoneUserLifecycle("reset", {});
    Test.assert(map.routeDataIncomplete);
    map.receiveRoute("route", RouteFixtures.payload("light", "one", 15));
    map.receiveRoute("route", RouteFixtures.payload("light", "two", 2));
    Test.assertEqual(map.routeStore.routes.size(), 1);
    map.receiveRoute("routes_reset", {"routeVersion" => 1});
    map.routeDataIncomplete = false;
    map.receiveRoute("routes_error", {"routeVersion" => 1, "error" => "Transfer failed"});
    Test.assert(map.routeDataIncomplete);
    map.routeDataIncomplete = false;
    return true;
}
