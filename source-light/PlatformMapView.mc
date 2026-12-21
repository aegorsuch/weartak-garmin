import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

module RouteNavigation {

function newPlatformMapDelegate(map, showMainMenuOnBack as Boolean, app as StandaloneApp) {
    return new ButtonMapDelegate(map, showMainMenuOnBack, app);
}

function platformMapAvailable() as Boolean { return false; }

function phoneUserLimit() as Number { return 3; }

function platformPhoneRelayAvailable() as Boolean { return false; }

function routePointLimit() as Number { return 16; }
function routeTotalPointLimit() as Number { return 16; }

function drawPhoneUserLimitWarning(dc, width as Number, height as Number, incomplete as Boolean) as Void {
    if (!incomplete) { return; }
    dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
    dc.fillRectangle(0, height - 20, width, 20);
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    dc.drawText(width / 2, height - 18, Graphics.FONT_XTINY, "MAP INCOMPLETE", Graphics.TEXT_JUSTIFY_CENTER);
}

class PlatformMapView extends WatchUi.View {
    var upper;
    var lower;
    var mapX = 0;
    var mapY = 0;
    var mapWidth = 0;
    var mapHeight = 0;
    var platformMarkers as Array = [];

    function initialize() { WatchUi.View.initialize(); }
    function setPreviewMode() as Void {}
    function setScreenVisibleArea(x, y, width, height) as Void {
        mapX = x;
        mapY = y;
        mapWidth = width;
        mapHeight = height;
    }
    function setMapVisibleArea(topLeft, bottomRight) as Void {
        upper = topLeft;
        lower = bottomRight;
    }
    function clear() as Void { platformMarkers = []; }
    function setMapMarker(markers as Array) as Void { platformMarkers = markers; }
    function newPlatformMarker(location) { return new PlatformMarker(location); }
    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        drawMarkers(dc);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var centerX = mapX + mapWidth / 2;
        var centerY = mapY + mapHeight / 2;
        dc.drawLine(centerX - 5, centerY, centerX + 5, centerY);
        dc.drawLine(centerX, centerY - 5, centerX, centerY + 5);
    }
    function drawMarkers(dc) as Void {
        for (var i = 0; i < platformMarkers.size(); i++) {
            var marker = platformMarkers[i];
            var degrees = marker.location.toDegrees();
            var point = RouteNavigation.screenPoint(upper, lower, mapWidth, mapHeight, degrees[0], degrees[1]);
            if (point == null || point[0] < 0 || point[0] >= mapWidth || point[1] < 0 || point[1] >= mapHeight) {
                continue;
            }
            var x = mapX + point[0].toNumber();
            var y = mapY + point[1].toNumber();
            if (marker.icon != null) { dc.drawBitmap(x - marker.anchorX, y - marker.anchorY, marker.icon); }
            if (marker.label != null) { dc.drawText(x, y, Graphics.FONT_XTINY, marker.label, Graphics.TEXT_JUSTIFY_CENTER); }
        }
    }
}

class PlatformMarker {
    var location;
    var icon;
    var label;
    var anchorX = 0;
    var anchorY = 0;
    function initialize(point) { location = point; }
    function setIcon(image, x, y) as Void { icon = image; anchorX = x; anchorY = y; }
    function setLabel(text) as Void { label = text; }
}

function buildButtonMapMenu() as WatchUi.Menu2 {
    var menu = createMenu("Map actions");
    addMenuEntry(menu, "Pan up", null, :panUp);
    addMenuEntry(menu, "Pan down", null, :panDown);
    addMenuEntry(menu, "Pan left", null, :panLeft);
    addMenuEntry(menu, "Pan right", null, :panRight);
    addMenuEntry(menu, "Zoom in", null, :zoomIn);
    addMenuEntry(menu, "Zoom out", null, :zoomOut);
    addMenuEntry(menu, "Center on self", null, :center);
    addMenuEntry(menu, "Select center", null, :selectCenter);
    addMenuEntry(menu, "Drop marker at center", null, :dropCenter);
    addMenuEntry(menu, "Layers", null, :layers);
    addMenuEntry(menu, "Channels", null, :channels);
    return menu;
}

class ButtonMapDelegate extends StandaloneMapDelegate {
    function initialize(map, showMainMenuOnBack as Boolean, app as StandaloneApp) {
        StandaloneMapDelegate.initialize(map, showMainMenuOnBack, app);
    }
    function onKey(evt) {
        var key = evt.getKey();
        if (key == WatchUi.KEY_ENTER) {
            WatchUi.pushView(buildButtonMapMenu(), new ButtonMapMenuDelegate(view, app), WatchUi.SLIDE_UP);
        } else if (key == WatchUi.KEY_UP) {
            view.zoom(0.5);
        } else if (key == WatchUi.KEY_DOWN) {
            view.zoom(2.0);
        } else {
            return StandaloneMapDelegate.onKey(evt);
        }
        return true;
    }
}

class ButtonMapMenuDelegate extends WatchUi.Menu2InputDelegate {
    var view;
    var app as StandaloneApp;
    function initialize(map, application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        view = map;
        app = application;
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        perform(item.getId());
    }
    function onBack() as Void { WatchUi.popView(WatchUi.SLIDE_DOWN); }
    function perform(id) as Void {
        if (id == :panUp) { view.pan(WatchUi.SWIPE_UP); }
        else if (id == :panDown) { view.pan(WatchUi.SWIPE_DOWN); }
        else if (id == :panLeft) { view.pan(WatchUi.SWIPE_LEFT); }
        else if (id == :panRight) { view.pan(WatchUi.SWIPE_RIGHT); }
        else if (id == :zoomIn) { view.zoom(0.5); }
        else if (id == :zoomOut) { view.zoom(2.0); }
        else if (id == :center) { view.snapToSelf(); }
        else if (id == :selectCenter) { view.showMapItemsAtScreen(view.screenWidth / 2, view.screenHeight / 2); }
        else if (id == :dropCenter) {
            view.dropAtScreen(view.screenWidth / 2, view.screenHeight / 2);
            view.setPreviewMode();
        } else if (id == :layers) { view.showLayersMenu(); }
        else if (id == :channels) { openTakChannels(app); }
    }
}

}
