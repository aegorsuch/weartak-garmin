import Toybox.Lang;
import Toybox.Communications;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Timer;
import Toybox.Time;
import Toybox.Graphics;
import Toybox.Math;

class MainMenuReturn {
    var timer as Timer.Timer;
    var remaining as Number = 16;

    function initialize() { timer = new Timer.Timer(); }
    function start() as Void {
        remaining = 16;
        timer.start(method(:step), 100, true);
    }
    function isMainVisible() as Boolean { return WatchUi.getCurrentView()[1] instanceof MainMenuDelegate; }
    function hasCurrentView() as Boolean { return WatchUi.getCurrentView()[0] != null; }
    function popCurrentView() as Void { WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); }
    function stop() as Void { timer.stop(); }
    function step() as Void {
        if (isMainVisible()) { stop(); return; }
        if (!hasCurrentView() || remaining == 0) {
            stop();
            System.println("Unable to return to the main menu: main view missing");
            return;
        }
        remaining--;
        // Garmin applies view-stack changes after the current UI callback returns.
        popCurrentView();
    }
}

(:extendedCode)
function createMenu(title as String) as WatchUi.Menu2 {
    return new WatchUi.Menu2({:title => title});
}

(:extendedCode)
function addMenuEntry(menu as WatchUi.Menu2, label as String, subLabel, id) as Void {
    menu.addItem(new WatchUi.MenuItem(label, subLabel, id, null));
}

function alphabetizeMenu(menu as WatchUi.Menu2) as Void {
    var entries = [];
    while (menu.getItem(0) != null) {
        var item = menu.getItem(0);
        entries.add({"label" => item.getLabel(), "item" => item});
        menu.deleteItem(0);
    }
    sortMenuEntriesByLabel(entries);
    for (var i = 0; i < entries.size(); i++) { menu.addItem(entries[i].get("item")); }
}

function sortMenuEntriesByLabel(entries as Array) as Void {
    for (var index = 1; index < entries.size(); index++) {
        var candidate = entries[index] as Dictionary;
        var label = (candidate.get("label") as String).toLower();
        var insertion = index;
        while (insertion > 0
                && compareMenuLabels((entries[insertion - 1] as Dictionary).get("label") as String, label) > 0) {
            entries[insertion] = entries[insertion - 1];
            insertion--;
        }
        entries[insertion] = candidate;
    }
}

function compareMenuLabels(left as String, right as String) as Number {
    // String.compareTo is unavailable on the supported fenix 6 native runtime.
    var a = left.toLower().toCharArray();
    var b = right.toLower().toCharArray();
    var count = a.size() < b.size() ? a.size() : b.size();
    for (var i = 0; i < count; i++) {
        var difference = a[i].toNumber() - b[i].toNumber();
        if (difference != 0) { return difference; }
    }
    return a.size() - b.size();
}

function addSavedEntryDelete(menu as WatchUi.Menu2, label as String, id as Dictionary) as Void {
    // Menu2 has no independently selectable trailing control; keep delete beside its entry in the list.
    menu.addItem(new WatchUi.IconMenuItem(WatchUi.loadResource(Rez.Strings.TextDelete) + " " + label,
        null, id, new PickerDeleteGlyph(), null));
}

function addLabelValueEntry(menu as WatchUi.Menu2, label as String, value as String, id as Symbol) as Void {
    addMenuEntry(menu, label, value, id);
}

(:extendedCode)
function addToggleEntry(menu as WatchUi.Menu2, label as String, enabled as Boolean, id as Symbol) as Void {
    addMenuEntry(menu, label, toolToggleLabel(enabled), id);
}

(:extendedCode)
function buildMainMenu(app as StandaloneApp) as WatchUi.Menu2 {
    return new MainMenu(app);
}

class MainMenu extends WatchUi.Menu2 {
    var app as StandaloneApp;
    var targetActive as Boolean = false;
    function initialize(application as StandaloneApp) {
        Menu2.initialize({:title => "WearTAK"});
        app = application;
        setTitle(new TopMetricTitle(app));
        populate();
    }
    function onShow() as Void { app.visibleMainMenu = self; refresh(); }
    function onHide() as Void {
        if (app.visibleMainMenu == self) { app.visibleMainMenu = null; }
    }
    function refresh() as Void {
        if (targetActive == app.getMapView().isBloodhoundActive()) { return; }
        var focused = mFocus == null ? null : getItem(mFocus);
        var id = focused == null ? null : focused.getId();
        while (getItem(0) != null) { deleteItem(0); }
        populate();
        for (var i = 0; getItem(i) != null; i++) {
            if (getItem(i).getId() == id) { setFocus(i); break; }
        }
    }
    function populate() as Void {
        var menu = self;
        targetActive = app.getMapView().isBloodhoundActive();
        app.incomingPointMenuItem = null;
        if (!targetActive) {
            var item = new WatchUi.MenuItem(app.text(Rez.Strings.TextBloodhound), null, :incomingPoints, null);
            menu.addItem(item);
            app.incomingPointMenuItem = item;
            var count = app.getMapView().pendingIncomingPoints.size();
            item.setSubLabel(count > 0 ? count.toString() + " " + WatchUi.loadResource(Rez.Strings.IncomingPointNew) : null);
        }
        addMenuEntry(menu, "Chat", null, :chat);
        addMenuEntry(menu, "Clear 2525D", null, :managePoints);
        addMenuEntry(menu, "Drop 2525D", null, :dropPoint);
        addMenuEntry(menu, manualAlertMenuLabel(app), null, :sos);
        if (platformMapAvailable()) {
            addMenuEntry(menu, app.text(Rez.Strings.TextMap), null, :map);
        }
        addMenuEntry(menu, "Settings", null, :settings);
    }
}

(:extendedCode)
function buildPointDropTypeMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Drop 2525D");
    var defaultType = app.getMapView().getDefaultPointType();
    var hostileLabel = defaultType == :hostile ? "Selected default" : null;
    var neutralLabel = defaultType == :neutral ? "Selected default" : null;
    var friendlyLabel = defaultType == :friendly ? "Selected default" : null;
    var unknownLabel = defaultType == :unknown ? "Selected default" : null;
    addMenuEntry(menu, "Hostile", hostileLabel, :dropHostile);
    addMenuEntry(menu, "Neutral", neutralLabel, :dropNeutral);
    addMenuEntry(menu, "Friendly", friendlyLabel, :dropFriendly);
    addMenuEntry(menu, "Unknown", unknownLabel, :dropUnknown);
    addMenuEntry(menu, "Cancel", null, :cancelPointDrop);
    return menu;
}

(:extendedCode)
function buildPointManagementMenu() as WatchUi.Menu2 {
    var menu = createMenu("Clear 2525D");
    addMenuEntry(menu, "Dropped Markers", null, :droppedMarkers);
    addMenuEntry(menu, "Clear Last Marker", null, :clearLastMarker);
    return menu;
}

(:extendedCode)
function buildSettingsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = new WatchUi.Menu2(null);
    addMenuEntry(menu, "Callsign and Device Preferences", app.isPhoneManagedSettings() ? "Phone Managed" : null, :devicePreferences);
    addMenuEntry(menu, "Display Preferences", null, :displayPreferences);
    addMenuEntry(menu, app.text(Rez.Strings.TextNetworkPreferences),
        app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings() ? "Locked" : null, :networkPreferences);
    addMenuEntry(menu, app.text(Rez.Strings.TextAlertingPreferences), null, :alertingPreferences);
    addMenuEntry(menu, app.text(Rez.Strings.TextToolPreferences), null, :toolPreferences);
    addMenuEntry(menu, "Admin Preferences", null, :adminPreferences);
    addMenuEntry(menu, "Developer Preferences", null, :developerPreferences);
    addMenuEntry(menu, "Version " + app.getAppVersion(), null, :appVersion);
    return menu;
}

function buildDisplayPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Display Preferences");
    addMenuEntry(menu, app.text(Rez.Strings.TopMetricTitle),
        app.dashboardMetricLabel(app.getDashboardMetric()), :topMetric);
    addMenuEntry(menu, "Units", app.distanceUnitsSummary(), :distanceUnits);
    return menu;
}

class HeartRateGlyph extends WatchUi.Drawable {
    function initialize() {
        Drawable.initialize({:locX => 0, :locY => 0, :width => 24, :height => 24});
    }
    function draw(dc as Graphics.Dc) as Void {
        if (!isVisible) { return; }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[locX + 12, locY + 21], [locX + 3, locY + 12],
            [locX + 2, locY + 8], [locX + 3, locY + 5], [locX + 6, locY + 3],
            [locX + 9, locY + 3], [locX + 12, locY + 6], [locX + 15, locY + 3],
            [locX + 18, locY + 3], [locX + 21, locY + 5], [locX + 22, locY + 8],
            [locX + 21, locY + 12]]);
    }
}

class TopMetricTitle extends WatchUi.Drawable {
    var app as StandaloneApp;
    var readingOffset as Number;
    var readingPitch as Number;
    function initialize(application as StandaloneApp) {
        var fontHeight = Graphics.getFontHeight(Graphics.FONT_XTINY);
        readingOffset = fontHeight + 8 > 28 ? fontHeight + 8 : 28;
        readingPitch = fontHeight + 2 > 22 ? fontHeight + 2 : 22;
        var titleHeight = readingOffset + readingPitch + fontHeight + 4;
        Drawable.initialize({:locX => 0, :locY => 0, :width => System.getDeviceSettings().screenWidth,
            :height => titleHeight > 76 ? titleHeight : 76});
        app = application;
    }
    function readingLines() as Array<String> {
        var lines = app.dashboardMetricLines();
        if (app.getDashboardMetric().equals("MGRS") && lines.size() == 2) {
            return [lines[0] + " " + lines[1]];
        }
        return lines;
    }
    function readingTop(dc as Graphics.Dc, text as String) as Number {
        var halfText = (dc.getTextWidthInPixels(text, Graphics.FONT_XTINY) + 8) / 2.0;
        var radius = width / 2.0;
        // Keep the whole line inside the round title's usable chord.
        var inset = halfText < radius ? Math.ceil(radius - Math.sqrt(radius * radius - halfText * halfText)) : 0;
        return inset > readingOffset ? inset.toNumber() : readingOffset;
    }
    function draw(dc as Graphics.Dc) as Void {
        if (!isVisible) { return; }
        var center = locX + width / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var label = app.dashboardMetricLabel(app.getDashboardMetric());
        var heartRate = app.getDashboardMetric().equals("Heart Rate");
        if (heartRate) {
            var glyph = new HeartRateGlyph();
            glyph.locX = center - (dc.getTextWidthInPixels(label, Graphics.FONT_XTINY) + 28) / 2;
            glyph.locY = locY + 4;
            glyph.draw(dc);
        }
        dc.drawText(center + (heartRate ? 14 : 0), locY + 4, Graphics.FONT_XTINY,
            label, Graphics.TEXT_JUSTIFY_CENTER);
        var lines = readingLines();
        for (var i = 0; i < lines.size(); i++) {
            var top = readingTop(dc, lines[i]);
            dc.drawText(center, locY + top + i * readingPitch, Graphics.FONT_XTINY,
                lines[i], Graphics.TEXT_JUSTIFY_CENTER);
        }
    }
}

function buildTopMetricMenu(app as StandaloneApp) as WatchUi.Menu2 {
    return new TopMetricMenu(app);
}

class TopMetricMenu extends WatchUi.Menu2 {
    var app as StandaloneApp;
    function initialize(application as StandaloneApp) {
        Menu2.initialize({:title => application.text(Rez.Strings.TopMetricTitle)});
        app = application;
        populateTopMetricMenu(self, app);
    }
    function onShow() as Void {
        var focus = mFocus;
        while (getItem(0) != null) { deleteItem(0); }
        populateTopMetricMenu(self, app);
        if (focus != null && getItem(focus) != null) { setFocus(focus); }
    }
    function refreshMetricReadings() as Void {
        for (var i = 4; i < 10; i++) {
            var item = getItem(i);
            var status = topMetricChoiceStatus(app, item.getId() as String);
            if (!(item.getSubLabel() as String).equals(status)) { item.setSubLabel(status); }
        }
    }
    function onUpdate(dc as Graphics.Dc) as Void {
        refreshMetricReadings();
        Menu2.onUpdate(dc);
    }
}

function topMetricChoiceStatus(app as StandaloneApp, id as String) as String {
    var lines = app.dashboardMetricLinesFor(id);
    var status = lines[0];
    for (var i = 1; i < lines.size(); i++) { status += " " + lines[i]; }
    return app.getDashboardMetric().equals(id) ? app.text(Rez.Strings.TextSelected) + " - " + status : status;
}

function populateTopMetricMenu(menu as WatchUi.Menu2, app as StandaloneApp) as Void {
    addMenuEntry(menu, app.text(Rez.Strings.TextEnvironmentalAlerts), ">", :topEnvironmentalAlerts);
    addMenuEntry(menu, app.text(Rez.Strings.TextPhysiologicalAlerts),
        app.text(app.isPhysiologicalAlertsEnabled() ? Rez.Strings.TextOn : Rez.Strings.TextOff), :topAlerts);
    addMenuEntry(menu, app.text(Rez.Strings.TopMetricPhysioMonitors),
        app.text(app.isPhysiologicalMonitoringEnabled() ? Rez.Strings.TextOn : Rez.Strings.TextOff), :topMonitors);
    addMenuEntry(menu, app.text(Rez.Strings.TopMetricAlertThresholds), ">", :topAlertThresholds);
    var values = ["Exertion", "Heart Rate", "Lat/Long", "MGRS", "Skin Temp", "Steps"];
    var entries = [];
    for (var i = 0; i < values.size(); i++) {
        entries.add({"id" => values[i], "label" => app.dashboardMetricLabel(values[i])});
    }
    sortMenuEntriesByLabel(entries);
    for (var i = 0; i < entries.size(); i++) {
        var entry = entries[i] as Dictionary;
        var id = entry.get("id") as String;
        if (id.equals("Heart Rate")) {
            menu.addItem(new WatchUi.IconMenuItem(entry.get("label") as String,
                topMetricChoiceStatus(app, id), id, new HeartRateGlyph(), null));
        } else { addMenuEntry(menu, entry.get("label") as String, topMetricChoiceStatus(app, id), id); }
    }
}

class TopMetricDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var parentItem as WatchUi.MenuItem?;
    function initialize(application as StandaloneApp, choices as WatchUi.Menu2, parent as WatchUi.MenuItem?) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = choices;
        parentItem = parent;
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :topEnvironmentalAlerts) {
            WatchUi.pushView(buildEnvironmentalAlertsMenu(app), new EnvironmentalAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :topAlerts) {
            app.setPhysiologicalAlertsEnabled(!app.isPhysiologicalAlertsEnabled());
            item.setSubLabel(app.text(app.isPhysiologicalAlertsEnabled() ? Rez.Strings.TextOn : Rez.Strings.TextOff));
        } else if (id == :topMonitors) {
            app.setPhysiologicalMonitoringEnabled(!app.isPhysiologicalMonitoringEnabled());
            item.setSubLabel(app.text(app.isPhysiologicalMonitoringEnabled() ? Rez.Strings.TextOn : Rez.Strings.TextOff));
        } else if (id == :topAlertThresholds) {
            WatchUi.pushView(buildPhysiologicalAlertsMenu(app), new PhysiologicalAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (app.isDashboardMetric(id)) {
            app.setDashboardMetric(id as String);
            for (var i = 4; i < 10; i++) {
                var row = menu.getItem(i);
                var key = row.getId() as String;
                row.setSubLabel(topMetricChoiceStatus(app, key));
            }
            if (parentItem != null) { parentItem.setSubLabel(app.dashboardMetricLabel(app.getDashboardMetric())); }
        }
        WatchUi.requestUpdate();
    }
}

function buildDistanceUnitsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Units");
    addMenuEntry(menu, "Metric",
        app.getDistanceUnitPreference().equals("Metric") ? "Selected" : null, :metric);
    addMenuEntry(menu, "Imperial",
        app.getDistanceUnitPreference().equals("Imperial") ? "Selected" : null, :imperial);
    return menu;
}

function buildAdminPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Admin Preferences");
    addToggleEntry(menu, "Network Preferences Lock", app.isNetworkPreferencesLocked(), :networkPreferencesLockToggle);
    return menu;
}

(:extendedCode)
function buildDeveloperPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Developer Preferences");
    addMenuEntry(menu, "Logging", toolToggleLabel(Diagnostics.journal.enabled), :diagnosticsToggle);
    addMenuEntry(menu, "Log Events", null, :diagnosticEvents);
    addMenuEntry(menu, "Device Status", null, :diagnostics);
    alphabetizeMenu(menu);
    return menu;
}

(:extendedCode)
function buildDevicePreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Callsign and Device Preferences");
    var managed = app.isPhoneManagedSettings();
    addMenuEntry(menu, "My Callsign", managed ? app.getCallsign() + " (Phone)" : null, :callsign);
    addMenuEntry(menu, "My Team", managed ? app.getMyTeamColor() + " (Phone)" : app.getMyTeamColor(), :myTeam);
    addMenuEntry(menu, "My Role", managed ? app.getMyRoleLabel() + " (Phone)" : app.getMyRoleLabel(), :myRole);
    addMenuEntry(menu, app.text(Rez.Strings.TextUserMetrics), null, :userMetrics);
    addMenuEntry(menu, "----------------", null, :devicePreferencesSeparator);
    addMenuEntry(menu, "Reporting Strategy",
        managed ? "Phone Managed" : (app.isDynamicReportingEnabled() ? "Dynamic" : "Static"), :reportingStrategy);
    return menu;
}

(:extendedCode)
function buildReportingStrategyMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Reporting Strategy");
    addToggleEntry(menu, app.text(Rez.Strings.TopMetricPhysioMonitors), app.isPhysiologicalMonitoringEnabled(), :physiologicalMonitoring);
    addMenuEntry(menu, "Dynamic Reporting", app.isDynamicReportingEnabled() ? "Selected" : null, :dynamicReporting);
    addMenuEntry(menu, "Constant Reporting", !app.isDynamicReportingEnabled() ? "Selected" : null, :constantReporting);
    addMenuEntry(menu, "Save Battery on WiFi", app.getSaveBatteryOnWifiMode(), :saveBatteryOnWifi);
    addToggleEntry(menu, "BATDOK", app.isBatdokCotEnabled(), :batdokCot);
    return menu;
}

(:extendedCode)
function buildDynamicReportingMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Dynamic Reporting");
    addLabelValueEntry(menu, "Stationary Reporting Interval", app.getReportingInterval(:stationary).toString() + " seconds", :intervalStationary);
    addLabelValueEntry(menu, "On Foot Reporting Interval", app.getReportingInterval(:onFoot).toString() + " seconds", :intervalOnFoot);
    addLabelValueEntry(menu, "Vehicle Reporting Interval", app.getReportingInterval(:vehicle).toString() + " seconds", :intervalVehicle);
    addLabelValueEntry(menu, "While Alerting Reporting Interval", app.getReportingInterval(:whileAlerting).toString() + " seconds", :intervalWhileAlerting);
    return menu;
}

(:extendedCode)
function buildConstantReportingMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Constant Reporting");
    addLabelValueEntry(menu, "Constant Reporting Interval", app.getReportingInterval(:constant).toString() + " seconds", :intervalConstant);
    return menu;
}

(:extendedCode)
function reportingIntervalSetting(id as Symbol) as Symbol {
    if (id == :intervalStationary) { return :stationary; }
    else if (id == :intervalOnFoot) { return :onFoot; }
    else if (id == :intervalVehicle) { return :vehicle; }
    else if (id == :intervalWhileAlerting) { return :whileAlerting; }
    return :constant;
}

(:extendedCode)
function buildReportingIntervalValuesMenu(app as StandaloneApp, setting as Symbol) as WatchUi.Menu2 {
    var title = setting == :stationary ? "Stationary Interval" : setting == :onFoot ? "On Foot Interval" : setting == :vehicle ? "Vehicle Interval" : setting == :whileAlerting ? "While Alerting Interval" : "Constant Interval";
    var menu = createMenu(title);
    var values = [5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600];
    var current = app.getReportingInterval(setting);
    for (var index = 0; index < values.size(); index++) {
        var value = values[index] as Number;
        addMenuEntry(menu, value.toString() + " seconds", value == current ? "Selected" : null, value);
    }
    return menu;
}

(:extendedCode)
function buildSaveBatteryOnWifiMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Save Battery on WiFi");
    var mode = app.getSaveBatteryOnWifiMode();
    addMenuEntry(menu, "All WiFi Connections", mode.equals("All WiFi Connections") ? "Selected" : null, :wifiAll);
    addMenuEntry(menu, "No WiFi Connections", mode.equals("No WiFi Connections") ? "Selected" : null, :wifiNone);
    addMenuEntry(menu, "Some WiFi Connections", mode.equals("Some WiFi Connections") ? "Selected" : null, :wifiSome);
    return menu;
}

(:extendedCode)
function buildWifiNetworkMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("Selected WiFi Networks");
    addMenuEntry(menu, "Add WiFi Network (enter name)", null, :addWifiNetwork);
    var networks = app.getKnownWifiNetworks();
    for (var index = 0; index < networks.size(); index++) {
        var ssid = networks[index] as String;
        addMenuEntry(menu, ssid, app.isWifiNetworkSelected(ssid) ? "Selected" : "Not selected", ssid);
    }
    return menu;
}

(:extendedCode)
function teamColorForMenuId(id as Symbol) as String {
    if (id == :teamWhite) { return "White"; }
    else if (id == :teamYellow) { return "Yellow"; }
    else if (id == :teamOrange) { return "Orange"; }
    else if (id == :teamMagenta) { return "Magenta"; }
    else if (id == :teamRed) { return "Red"; }
    else if (id == :teamMaroon) { return "Maroon"; }
    else if (id == :teamPurple) { return "Purple"; }
    else if (id == :teamDarkBlue) { return "Dark Blue"; }
    else if (id == :teamCyan) { return "Cyan"; }
    else if (id == :teamTeal) { return "Teal"; }
    else if (id == :teamGreen) { return "Green"; }
    else if (id == :teamDarkGreen) { return "Dark Green"; }
    else if (id == :teamBrown) { return "Brown"; }
    return "Blue";
}

(:extendedCode)
function teamMenuIdForColor(color as String) as Symbol {
    if (color.equals("White")) { return :teamWhite; }
    else if (color.equals("Yellow")) { return :teamYellow; }
    else if (color.equals("Orange")) { return :teamOrange; }
    else if (color.equals("Magenta")) { return :teamMagenta; }
    else if (color.equals("Red")) { return :teamRed; }
    else if (color.equals("Maroon")) { return :teamMaroon; }
    else if (color.equals("Purple")) { return :teamPurple; }
    else if (color.equals("Dark Blue")) { return :teamDarkBlue; }
    else if (color.equals("Cyan")) { return :teamCyan; }
    else if (color.equals("Teal")) { return :teamTeal; }
    else if (color.equals("Green")) { return :teamGreen; }
    else if (color.equals("Dark Green")) { return :teamDarkGreen; }
    else if (color.equals("Brown")) { return :teamBrown; }
    return :teamBlue;
}

(:extendedCode)
function buildMyTeamMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("My Team");
    var colors = ["White", "Yellow", "Orange", "Magenta", "Red", "Maroon", "Purple", "Dark Blue", "Blue", "Cyan", "Teal", "Green", "Dark Green", "Brown"];
    for (var index = 0; index < colors.size(); index++) {
        var color = colors[index] as String;
        var subLabel = color.equals(app.getMyTeamColor()) ? "Selected" : null;
        addMenuEntry(menu, color, subLabel, teamMenuIdForColor(color));
    }
    return menu;
}

(:extendedCode)
function buildMyRoleCategoryMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu("My Role");
    addMenuEntry(menu, "MIL", app.getMyRoleCategory().equals("MIL") ? "Selected" : null, :myRoleMil);
    addMenuEntry(menu, "LEO", app.getMyRoleCategory().equals("LEO") ? "Selected" : null, :myRoleLeo);
    return menu;
}

(:extendedCode)
function myRoleOptions(category as String) as Array<String> {
    if (category.equals("LEO")) {
        return ["Armed Surveillance", "Assistant Team Leader", "Aviation", "Bomb Tech", "Command Post", "Critical Response", "Hazards", "Negotiator", "Surveillance", "Tactical Communicator", "TOC"];
    }
    return ["Forward Observer", "HQ", "K9", "Medic", "RTO", "Sniper", "Team Lead", "Team Member"];
}

(:extendedCode)
function buildMyRoleOptionsMenu(app as StandaloneApp, category as String) as WatchUi.Menu2 {
    var menu = createMenu(category + " Roles");
    var roles = myRoleOptions(category);
    for (var index = 0; index < roles.size(); index++) {
        var role = roles[index] as String;
        var subLabel = app.getMyRoleCategory().equals(category) && app.getMyRole().equals(role) ? "Selected" : null;
        addMenuEntry(menu, role, subLabel, index);
    }
    return menu;
}

(:extendedCode)
function buildNetworkPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextNetworkPreferences));
    menu.addItem(new WatchUi.ToggleMenuItem(app.getTakClient().relayLabel("title"), null,
        :wearTakCompanionRelay, app.getTakClient().relayEnabled, null));
    var entries = [
        {"label" => app.getTakClient().relayLabel("configuration"), "id" => :takRelayMenu, "sub" => null},
        {"label" => app.getTakClient().relayLabel("sitxConfiguration"), "id" => :sitxDeviceApi,
            "sub" => app.getSitxClient().networkStatusLabel()}
    ];
    sortMenuEntriesByLabel(entries);
    for (var i = 0; i < entries.size(); i++) {
        addMenuEntry(menu, entries[i].get("label"), entries[i].get("sub"), entries[i].get("id"));
    }
    return menu;
}

(:extendedCode)
function buildTakRelayMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.getTakClient().relayLabel("configuration"));
    var client = app.getTakClient();
    addMenuEntry(menu, client.relayLabel("state"), client.relayStateLabel(), :relayState);
    addMenuEntry(menu, "iTAK", "Teaming", :itakRelay);
    addMenuEntry(menu, "TAK Aware", "Teaming", :takAwareRelay);
    addMenuEntry(menu, "Companion Setup", "iPhone", :wearTakCompanionSetup);
    return menu;
}

(:extendedCode)
function openTakChannels(app as StandaloneApp) as Void {
    var client = app.getTakClient();
    var emptyLabel = client.isConnected() ? "Loading servers..." : "TAK Relay Off";
    var channelsMenu = buildChannelServersMenu([], emptyLabel);
    WatchUi.pushView(channelsMenu, new TakChannelsMenuDelegate(app, [], []), WatchUi.SLIDE_LEFT);
    if (client.isConnected()) { client.requestChannelServers(); }
}

(:extendedCode)
function buildChannelServersMenu(servers as Array, emptyLabel as String) as WatchUi.Menu2 {
    var menu = createMenu("TAK Channels");
    if (servers.size() == 0) {
        var statusId = emptyLabel.equals("TAK Relay Off") ? :channelRelayOff : :channelStatus;
        addMenuEntry(menu, emptyLabel, null, statusId);
    }
    for (var index = 0; index < servers.size(); index++) {
        var server = servers[index] as Dictionary;
        var label = server.get("name") == null ? "TAK Server" : server.get("name").toString();
        addMenuEntry(menu, label, null, server.get("serverIndex"));
    }
    addMenuEntry(menu, "Back", null, :backChannels);
    return menu;
}

(:extendedCode)
function buildChannelsMenu(serverName as String, channels as Array) as WatchUi.Menu2 {
    var menu = createMenu(serverName);
    for (var index = 0; index < channels.size(); index++) {
        var channel = channels[index] as Dictionary;
        var subLabel = channel.get("direction").toString() + " | " + (channel.get("active") == true ? "Active" : "Inactive");
        addMenuEntry(menu, channel.get("name").toString(), subLabel, channel.get("bitpos"));
    }
    addMenuEntry(menu, "Back", null, :backChannels);
    return menu;
}

(:extendedCode)
function buildSitxDeviceApiMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var client = app.getSitxClient();
    var menu = createMenu("Sit(x) TAK");
    addToggleEntry(menu, "TAK", client.isTakEnabled(), :sitxEnabledToggle);
    var organization = client.getOrganizationAddress();
    addMenuEntry(menu, "Address", organization.length() == 0 ? "Not set" : organization, :sitxApiHost);
    addMenuEntry(menu, "Group", client.getSelectedGroupName(), :sitxGroup);
    addMenuEntry(menu, "Sit(x) State", client.statusText(), :sitxStatus);
    addMenuEntry(menu, "Re-auth", null, :sitxReauth);
    addMenuEntry(menu, "Remove Sit(x) Connection", null, :sitxRemove);
    addMenuEntry(menu, "Back", null, :sitxBack);
    return menu;
}

(:extendedCode)
function buildSitxGroupsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var client = app.getSitxClient();
    var menu = createMenu("Select TAK Group");
    var groups = client.getGroups();
    if (groups.size() == 0) {
        addMenuEntry(menu, "No permitted TAK groups", null, :sitxNoGroups);
    } else {
        for (var index = 0; index < groups.size(); index++) {
            var group = groups[index] as SitxGroup;
            var label = group.flowTag.equals(client.getSelectedGroupFlowTag()) ? "Selected" : null;
            addMenuEntry(menu, group.name, label, index);
        }
    }
    addMenuEntry(menu, "Back", null, :sitxGroupBack);
    return menu;
}

(:extendedCode)
function buildAlertingPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextAlertingPreferences));
    addMenuEntry(menu, app.text(Rez.Strings.TextPhysiologicalAlerts), null, :physiologicalAlerts);
    addMenuEntry(menu, app.text(Rez.Strings.TextEnvironmentalAlerts), null, :environmentalAlerts);
    addMenuEntry(menu, app.text(Rez.Strings.TextBatteryAlerts), batteryAlertsLabel(app), :batteryAlertsToggle);
    alphabetizeMenu(menu);
    return menu;
}

(:extendedCode)
function buildEnvironmentalAlertsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextEnvironmentalAlerts));
    addMenuEntry(menu, app.text(Rez.Strings.TextImmersionAlerts), immersionAlertsLabel(app), :immersionAlertsToggle);
    addMenuEntry(menu, app.text(Rez.Strings.TextAtmPressureAlerts), null, :atmPressureAlerts);
    alphabetizeMenu(menu);
    return menu;
}

(:extendedCode)
function buildAtmPressureAlertsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextAtmPressureAlerts));
    addMenuEntry(menu, app.text(Rez.Strings.TextLowPressureAlert), pressureAlertsLabel(app.isLowPressureAlertsEnabled()), :lowPressureAlertsToggle);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextPressureThreshold), app.getAlertSetting(:lowPressureThreshold).toString() + " hPa", :lowPressureThreshold);
    addMenuEntry(menu, app.text(Rez.Strings.TextHighPressureAlert), pressureAlertsLabel(app.isHighPressureAlertsEnabled()), :highPressureAlertsToggle);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextPressureThreshold), app.getAlertSetting(:highPressureThreshold).toString() + " hPa", :highPressureThreshold);
    return menu;
}

(:extendedCode)
function buildPhysiologicalAlertsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextPhysiologicalAlerts));
    addToggleEntry(menu, app.text(Rez.Strings.TopMetricPhysioMonitors), app.isPhysiologicalMonitoringEnabled(), :physiologicalMonitoring);
    addMenuEntry(menu, app.text(Rez.Strings.TextPhysiologicalAlerts), physiologicalAlertsLabel(app), :physiologicalAlertsToggle);
    addMenuEntry(menu, app.text(Rez.Strings.TextRestingHeartRateAlerts), null, :restingHeartRateAlerts);
    addMenuEntry(menu, app.text(Rez.Strings.TextExertionAlerts), null, :exertionAlerts);
    alphabetizeMenu(menu);
    return menu;
}

(:extendedCode)
function buildRestingHeartRateMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextRestingHeartRateAlerts));
    addMenuEntry(menu, app.text(Rez.Strings.TextHighRestingHeartRate), null, :highHeading);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextHighHrThreshold), app.getAlertSetting(:highThreshold).toString() + " bpm", :highThreshold);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextWarningLength), app.getAlertSetting(:highWarning).toString() + " minutes", :highWarning);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextAlertLength), app.getAlertSetting(:highAlert).toString() + " minutes", :highAlert);
    addMenuEntry(menu, app.text(Rez.Strings.TextLowRestingHeartRate), null, :lowHeading);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextLowHrThreshold), app.getAlertSetting(:lowThreshold).toString() + " bpm", :lowThreshold);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextWarningLength), app.getAlertSetting(:lowWarning).toString() + " minutes", :lowWarning);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextAlertLength), app.getAlertSetting(:lowAlert).toString() + " minutes", :lowAlert);
    return menu;
}

(:extendedCode)
function buildExertionAlertsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextExertionAlerts));
    addLabelValueEntry(menu, app.text(Rez.Strings.TextWarningThreshold), app.getAlertSetting(:exertionWarningThreshold).toString() + "%", :exertionWarningThreshold);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextWarningLength), app.getAlertSetting(:exertionWarningLength).toString() + " seconds", :exertionWarningLength);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextAlertThreshold), app.getAlertSetting(:exertionAlertThreshold).toString() + "%", :exertionAlertThreshold);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextAlertLength), app.getAlertSetting(:exertionAlertLength).toString() + " seconds", :exertionAlertLength);
    return menu;
}

(:extendedCode)
function buildUserMetricsMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextMyUserMetrics));
    addMenuEntry(menu, app.text(Rez.Strings.TextMedicalProfile), null, :medicalProfile);
    addMenuEntry(menu, app.text(Rez.Strings.TextGaitTracking), null, :gaitTracking);
    return menu;
}

(:extendedCode)
function buildMedicalProfileMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextMedicalProfile));
    addLabelValueEntry(menu, app.text(Rez.Strings.TextBirthYear), app.getUserMetric(:birthYear).toString(), :birthYear);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextHeight), formatHeightInFeetAndInches(app.getUserMetric(:height)), :height);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextWeight), app.getUserMetric(:weight).toString() + " lb", :weight);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextSex), app.getUserMetric(:sex), :sex);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextBloodType), app.getUserMetric(:bloodType), :bloodType);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextAllergies), app.allergiesLabel(), :allergies);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextUserType), app.getUserMetric(:userType), :userType);
    return menu;
}

(:extendedCode)
function allergyOptions() as Array {
    return ["N/A", "Antibiotics", "Anti-Inflammatory (Ibuprofen)", "Antiseizure", "Aspirin", "Insulin", "Muscle Relaxers", "Sulfa Drugs"];
}

(:extendedCode)
function buildGaitTrackingMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextGaitTracking));
    addLabelValueEntry(menu, app.text(Rez.Strings.TextUniformWaistSize), app.getUserMetric(:uniformWaistSize).toString() + " in", :uniformWaistSize);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextStrideLength), app.getUserMetric(:strideLength).toString() + " in", :strideLength);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextUniformPantsLength), app.getUserMetric(:uniformPantsLength).toString() + " in", :uniformPantsLength);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextLoadoutWeight), app.getUserMetric(:loadoutWeight).toString() + " lbs", :loadoutWeight);
    return menu;
}

(:extendedCode)
function buildAllergiesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextAllergies));
    var options = allergyOptions();
    for (var i = 0; i < options.size(); i++) {
        var allergy = options[i] as String;
        addMenuEntry(menu, allergy, app.isAllergySelected(allergy) ? app.text(Rez.Strings.TextAllergyEnabled) : app.text(Rez.Strings.TextAllergyDisabled), allergy);
    }
    return menu;
}

(:extendedCode)
function physiologicalAlertsLabel(app as StandaloneApp) as String {
    return app.isPhysiologicalAlertsEnabled() ? "On" : "Off";
}

(:extendedCode)
function batteryAlertsLabel(app as StandaloneApp) as String {
    return app.isBatteryAlertsEnabled() ? "On (50%, 25%)" : "Off";
}

(:extendedCode)
function immersionAlertsLabel(app as StandaloneApp) as String {
    return pressureAlertsLabel(app.isImmersionAlertsEnabled());
}

(:extendedCode)
function pressureAlertsLabel(enabled as Boolean) as String {
    return enabled ? "On" : "Off";
}

(:extendedCode)
function alertSettingLabel(setting as Symbol, value as Number) as String {
    if (setting == :lowPressureThreshold || setting == :highPressureThreshold) {
        return value.toString() + " hPa";
    } else if (setting == :highThreshold || setting == :lowThreshold) {
        return value.toString() + " bpm";
    } else if (setting == :exertionWarningThreshold || setting == :exertionAlertThreshold) {
        return value.toString() + "%";
    } else if (setting == :exertionWarningLength || setting == :exertionAlertLength) {
        return value.toString() + " seconds";
    }
    return value.toString() + " minutes";
}

(:extendedCode)
function buildAlertValueMenu(app as StandaloneApp, setting as Symbol, parentItem as WatchUi.MenuItem) as WatchUi.Menu2 {
    var title;
    if (setting == :highThreshold || setting == :lowThreshold) {
        title = app.text(Rez.Strings.TextHeartRateThreshold);
    } else if (setting == :exertionWarningThreshold) {
        title = app.text(Rez.Strings.TextWarningThreshold);
    } else if (setting == :exertionAlertThreshold) {
        title = app.text(Rez.Strings.TextAlertThreshold);
    } else {
        title = app.text(Rez.Strings.TextAlertDuration);
    }
    var menu = createMenu(title);
    if (setting == :highThreshold) {
        addAlertValues(menu, 80, 200, 5);
    } else if (setting == :lowThreshold) {
        addAlertValues(menu, 25, 100, 5);
    } else if (setting == :exertionWarningThreshold || setting == :exertionAlertThreshold) {
        addAlertValues(menu, 50, 100, 5);
    } else if (setting == :exertionWarningLength || setting == :exertionAlertLength) {
        addAlertValues(menu, 30, 600, 30);
    } else {
        addAlertValues(menu, 1, 60, 1);
    }
    return menu;
}

(:extendedCode)
function addAlertValues(menu as WatchUi.Menu2, first as Number, last as Number, step as Number) as Void {
    var value = first;
    while (value <= last) {
        addMenuEntry(menu, value.toString(), null, value);
        value += step;
    }
}

(:extendedCode)
function buildProfileValueMenu(app as StandaloneApp, setting as Symbol) as WatchUi.Menu2 {
    var title = setting == :birthYear ? "Birth Year" : setting == :height ? "Height" : setting == :weight ? "Weight" : setting == :sex ? "Sex" : setting == :bloodType ? "Blood Type" : setting == :uniformWaistSize ? "Uniform Waist Size" : setting == :strideLength ? "Stride Length" : setting == :uniformPantsLength ? "Uniform Pants Length" : setting == :loadoutWeight ? "Loadout Weight" : "User Type";
    var menu = createMenu(title);
    if (setting == :birthYear) {
        addProfileNumberValues(menu, 1920, 2026, 1);
    } else if (setting == :height) {
        addProfileNumberValues(menu, 48, 84, 1);
    } else if (setting == :weight) {
        addProfileNumberValues(menu, 80, 320, 5);
    } else if (setting == :sex) {
        addProfileStringValues(menu, ["Not Set", "Female", "Male"]);
    } else if (setting == :bloodType) {
        addProfileStringValues(menu, ["Unknown", "A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"]);
    } else if (setting == :uniformWaistSize || setting == :uniformPantsLength) {
        addProfileNumberValues(menu, 24, 60, 1);
    } else if (setting == :strideLength) {
        addProfileNumberValues(menu, 20, 45, 1);
    } else if (setting == :loadoutWeight) {
        addProfileNumberValues(menu, 10, 150, 5);
    } else {
        addProfileStringValues(menu, ["N/A", "Child", "Coalition Civilian", "Coalition Military", "Non-Coalition Civilian", "Non-Coalition Military", "Opposing Force Detainee"]);
    }
    return menu;
}

(:extendedCode)
function addProfileNumberValues(menu as WatchUi.Menu2, first as Number, last as Number, step as Number) as Void {
    var value = first;
    while (value <= last) {
        addMenuEntry(menu, value.toString(), null, value);
        value += step;
    }
}

(:extendedCode)
function addProfileStringValues(menu as WatchUi.Menu2, values as Array) as Void {
    for (var i = 0; i < values.size(); i++) {
        addMenuEntry(menu, values[i], null, values[i]);
    }
}

(:extendedCode)
function formatHeightInFeetAndInches(inches as Number) as String {
    var feet = inches / 12;
    var wholeFeet = feet.toNumber();
    var remainingInches = inches - (wholeFeet * 12);
    return wholeFeet.toString() + "' " + remainingInches.toString() + "\"";
}

(:extendedCode)
function profileSettingLabel(setting as Symbol, value) as String {
    if (setting == :height) {
        return formatHeightInFeetAndInches(value);
    } else if (setting == :weight) {
        return value.toString() + " lb";
    } else if (setting == :uniformWaistSize || setting == :strideLength || setting == :uniformPantsLength) {
        return value.toString() + " in";
    } else if (setting == :loadoutWeight) {
        return value.toString() + " lbs";
    }
    return value.toString();
}

(:extendedCode)
function buildToolPreferencesMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextToolPreferences));
    addMenuEntry(menu, app.text(Rez.Strings.TextBloodhoundCompass), null, :bloodhoundCompass);
    addMenuEntry(menu, WatchUi.loadResource(Rez.Strings.PluginsTitle), null, :plugins);
    return menu;
}

(:extendedCode)
function buildPluginsMenu() as WatchUi.Menu2 {
    return buildPluginsMenuWithItems([]);
}

(:extendedCode)
function unavailablePlugin(label as ResourceId, reason as ResourceId, id as Symbol) as WatchUi.ToggleMenuItem {
    return new WatchUi.ToggleMenuItem(WatchUi.loadResource(label),
        WatchUi.loadResource(reason), id, false, null);
}

(:extendedCode)
function buildPluginsMenuWithItems(additionalItems as Array<WatchUi.MenuItem>) as WatchUi.Menu2 {
    var menu = createMenu(WatchUi.loadResource(Rez.Strings.PluginsTitle));
    var items = [
        new WatchUi.ToggleMenuItem(WatchUi.loadResource(Rez.Strings.PluginCommands),
            WatchUi.loadResource(Rez.Strings.PluginUnavailable), :commands, false, {:icon => new PluginGlyph(:commands)}),
        new WatchUi.IconMenuItem(WatchUi.loadResource(Rez.Strings.DataSyncTitle), ">", :dataSync,
            new PluginGlyph(:dataSync), null),
        new WatchUi.ToggleMenuItem(WatchUi.loadResource(Rez.Strings.PluginDitto),
            WatchUi.loadResource(Rez.Strings.PluginUnavailable), :ditto, false, {:icon => new PluginGlyph(:ditto)}),
        new WatchUi.ToggleMenuItem(WatchUi.loadResource(Rez.Strings.PluginEverywhereComms),
            WatchUi.loadResource(Rez.Strings.PluginUnfundedRequest), :everywhereComms, false, {:icon => new PluginGlyph(:everywhereComms)}),
        new WatchUi.ToggleMenuItem(WatchUi.loadResource(Rez.Strings.PluginGoTenna),
            WatchUi.loadResource(Rez.Strings.PluginUnfundedRequest), :goTenna, false, {:icon => new PluginGlyph(:goTenna)}),
        new WatchUi.IconMenuItem("LACE", ">", :laceStatus, new PluginGlyph(:lace), null),
        new WatchUi.IconMenuItem("MOPP", ">", :mopp, new PluginGlyph(:mopp), null),
        new WatchUi.IconMenuItem(WatchUi.loadResource(Rez.Strings.PluginSensorManager),
            WatchUi.loadResource(Rez.Strings.PluginUnfundedRequest), :sensorManager, new PluginGlyph(:sensorManager), null),
        new WatchUi.ToggleMenuItem(WatchUi.loadResource(Rez.Strings.PluginSomewearLabs),
            WatchUi.loadResource(Rez.Strings.PluginUnfundedRequest), :somewearLabs, false, {:icon => new PluginGlyph(:somewearLabs)})
    ];
    items.addAll(additionalItems);
    for (var i = 1; i < items.size(); i++) {
        var item = items[i];
        var label = (item.getLabel() as String).toLower();
        var j = i;
        while (j > 0 && (items[j - 1].getLabel() as String).toLower().compareTo(label) > 0) {
            items[j] = items[j - 1];
            j--;
        }
        items[j] = item;
    }
    for (var index = 0; index < items.size(); index++) {
        menu.addItem(items[index]);
    }
    return menu;
}

(:extendedCode)
function buildSensorManagerMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(WatchUi.loadResource(Rez.Strings.PluginSensorManager));
    addToggleEntry(menu, WatchUi.loadResource(Rez.Strings.LabelEnabled), app.isSensorManagerEnabled(), :sensorManagerEnabledToggle);
    addMenuEntry(menu, WatchUi.loadResource(Rez.Strings.PluginUnfundedRequest), null, :sensorManagerUnfundedRequest);
    addMenuEntry(menu, WatchUi.loadResource(Rez.Strings.PluginButtonIsPlaceholder), null, :sensorManagerPlaceholder);
    addMenuEntry(menu, WatchUi.loadResource(Rez.Strings.PluginScan), null, :sensorManagerScan);
    return menu;
}

(:extendedCode)
function buildBloodhoundMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextBloodhoundCompass));
    addToggleEntry(menu, app.text(Rez.Strings.TextProximityVibration), app.isBloodhoundProximityVibrationEnabled(), :bloodhoundProximityVibrationToggle);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextProximityRadius),
        app.formatDistance(app.getBloodhoundProximityRadius(), 0), :bloodhoundProximityRadius);
    addLabelValueEntry(menu, app.text(Rez.Strings.TextProximityIntensity), app.getBloodhoundProximityIntensity(), :bloodhoundProximityIntensity);
    return menu;
}

(:extendedCode)
function buildBloodhoundRadiusMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextProximityRadius));
    var value = 10;
    while (value <= 200) {
        addMenuEntry(menu, app.formatDistance(value, 0), null, value);
        value += 10;
    }
    return menu;
}

(:extendedCode)
function buildBloodhoundIntensityMenu(app as StandaloneApp) as WatchUi.Menu2 {
    var menu = createMenu(app.text(Rez.Strings.TextProximityIntensity));
    addProfileStringValues(menu, ["Single Burst", "Triple Burst", "Until In Position"]);
    return menu;
}

(:extendedCode)
function toolToggleLabel(enabled as Boolean) as String {
    return enabled ? "On" : "Off";
}

(:extendedCode)
function locationServicesLabel(app as StandaloneApp) as String {
    return app.isLocationServicesEnabled() ? app.text(Rez.Strings.TextOn) : app.text(Rez.Strings.TextOff);
}

(:extendedCode)
function manualAlertMenuLabel(app as StandaloneApp) as String {
    var client = app.getTakClient();
    return client.isAlerting() ? app.text(Rez.Strings.TextManualAlert) + " (" + app.text(Rez.Strings.TextActive) + ")" : app.text(Rez.Strings.TextManualAlert);
}

(:extendedCode)
class MainMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onTitle() as Void {
        var menu = buildTopMetricMenu(app);
        WatchUi.pushView(menu, new TopMetricDelegate(app, menu, null), WatchUi.SLIDE_LEFT);
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :map) {
            if (!platformMapAvailable()) { return; }
            app.refreshPliForUserAction();
            var mapView = app.getMapView();
            mapView.setTakClient(app.getTakClient());
            WatchUi.pushView(mapView, newPlatformMapDelegate(mapView, false, app), WatchUi.SLIDE_LEFT);
        } else if (id == :chat) {
            var chatMenu = buildChatMenu(app);
            WatchUi.pushView(chatMenu, new ChatMenuDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :incomingPoints) {
            WatchUi.pushView(buildIncomingPointsMenu(app), new IncomingPointsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :sos) {
            var alertClient = app.getTakClient();
            if (alertClient.isAlerting()) {
                alertClient.setAlerting(false);
                WatchUi.switchToView(buildMainMenu(app), new MainMenuDelegate(app), WatchUi.SLIDE_RIGHT);
            } else {
                var sosMenu = buildSosMenu(app);
                WatchUi.pushView(sosMenu, new SosMenuDelegate(app, true), WatchUi.SLIDE_LEFT);
            }
        } else if (id == :settings) {
            WatchUi.pushView(buildSettingsMenu(app), new SettingsMenuDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :dropPoint) {
            var pointTypeMenu = buildPointDropTypeMenu(app);
            WatchUi.pushView(pointTypeMenu, new PointDropTypeMenuDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :managePoints) {
            var pointManagementMenu = buildPointManagementMenu();
            WatchUi.pushView(pointManagementMenu, new PointManagementMenuDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class PointDropTypeMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var mapView = app.getMapView();
        if (id == :cancelPointDrop) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        }
        var type = id == :dropHostile ? :hostile : id == :dropNeutral ? :neutral : id == :dropFriendly ? :friendly : :unknown;
        mapView.setTakClient(app.getTakClient());
        if (mapView.dropAtCurrentLocationAs(type)) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

(:extendedCode)
class PointManagementMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var mapView = app.getMapView();
        if (item.getId() == :droppedMarkers) {
            var markersMenu = buildDroppedMarkersMenu(mapView);
            WatchUi.pushView(markersMenu, new DroppedMarkersMenuDelegate(mapView, markersMenu), WatchUi.SLIDE_LEFT);
        } else if (item.getId() == :clearLastMarker) {
            if (!mapView.hasPoints()) {
                WatchUi.showToast("No markers to clear", null);
                return;
            }
            var confirmation = createMenu("Clear Last Marker?");
            addMenuEntry(confirmation, "Clear Last Marker", null, :confirmClearLast);
            addMenuEntry(confirmation, "Cancel", null, :cancelClearLast);
            WatchUi.pushView(confirmation, new PointDeletionConfirmationDelegate(mapView, :last), WatchUi.SLIDE_UP);
        }
    }
}

(:extendedCode)
class SettingsMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id != :appVersion) {
            app.resetVersionTapCount();
        }
        if (id == :devicePreferences) {
            var deviceMenu = buildDevicePreferencesMenu(app);
            WatchUi.pushView(deviceMenu, new DevicePreferencesDelegate(app, deviceMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :displayPreferences) {
            var displayMenu = buildDisplayPreferencesMenu(app);
            WatchUi.pushView(displayMenu, new DisplayPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :networkPreferences) {
            if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
                WatchUi.showToast("Network settings are locked", null);
                return;
            }
            var networkMenu = buildNetworkPreferencesMenu(app);
            WatchUi.pushView(networkMenu, new NetworkPreferencesDelegate(app, networkMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :environment) {
            WatchUi.pushView(new EnvironmentalSensorsView(app), new SensorViewDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :alertingPreferences) {
            var alertingMenu = buildAlertingPreferencesMenu(app);
            WatchUi.pushView(alertingMenu, new AlertingPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :toolPreferences) {
            WatchUi.pushView(buildToolPreferencesMenu(app), new ToolPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :adminPreferences) {
            // Menu2 has no disabled item state; admin/developer entries stay visible but inert until dev mode.
            if (!app.isDevModeEnabled()) {
                return;
            }
            WatchUi.pushView(buildAdminPreferencesMenu(app), new DeveloperOptionsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :developerPreferences) {
            if (!app.isDevModeEnabled()) {
                return;
            }
            WatchUi.pushView(buildDeveloperPreferencesMenu(app), new DeveloperOptionsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :appVersion) {
            if (app.registerVersionTap()) {
                WatchUi.showToast("Developer mode " + (app.isDevModeEnabled() ? "enabled" : "disabled"), null);
                WatchUi.switchToView(buildSettingsMenu(app), new SettingsMenuDelegate(app), WatchUi.SLIDE_LEFT);
            }
        }
    }
}

class DisplayPreferencesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :distanceUnits) {
            var unitsMenu = buildDistanceUnitsMenu(app);
            WatchUi.pushView(unitsMenu, new DistanceUnitsDelegate(app, unitsMenu, item), WatchUi.SLIDE_LEFT);
        } else if (item.getId() == :topMetric) {
            var menu = buildTopMetricMenu(app);
            WatchUi.pushView(menu, new TopMetricDelegate(app, menu, item), WatchUi.SLIDE_LEFT);
        }
    }
}

class DistanceUnitsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var parentItem as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, unitsMenu as WatchUi.Menu2, displayItem as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = unitsMenu;
        parentItem = displayItem;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var selected = item.getId();
        var units = selected == :metric ? "Metric" : selected == :imperial ? "Imperial" : null;
        if (units == null || !app.setDistanceUnitPreference(units as String)) { return; }
        var metricItem = menu.getItem(menu.findItemById(:metric));
        var imperialItem = menu.getItem(menu.findItemById(:imperial));
        metricItem.setSubLabel(units.equals("Metric") ? "Selected" : null);
        imperialItem.setSubLabel(units.equals("Imperial") ? "Selected" : null);
        parentItem.setSubLabel(app.distanceUnitsSummary());
        WatchUi.requestUpdate();
    }
}

class DeveloperOptionsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (!app.isDevModeEnabled()) { return; }
        if (id == :networkPreferencesLockToggle) {
            var locked = !app.isNetworkPreferencesLocked();
            app.setNetworkPreferencesLocked(locked);
            item.setSubLabel(toolToggleLabel(locked));
            WatchUi.switchToView(buildSettingsMenu(app), new SettingsMenuDelegate(app), WatchUi.SLIDE_RIGHT);
        } else if (id == :diagnosticsToggle) {
            if (!Diagnostics.journal.setEnabled(!Diagnostics.journal.enabled, Time.now().value())) {
                WatchUi.showToast("Logging setting not saved; retry before restart", null);
            }
            item.setSubLabel(toolToggleLabel(Diagnostics.journal.enabled));
            WatchUi.requestUpdate();
        } else if (id == :diagnosticEvents) {
            WatchUi.pushView(Diagnostics.buildEventsMenu(Diagnostics.journal), new WatchUi.Menu2InputDelegate(), WatchUi.SLIDE_LEFT);
        } else if (id == :diagnostics) {
            WatchUi.pushView(new DiagnosticsView(app), new SensorViewDelegate(), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class DevicePreferencesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, preferencesMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = preferencesMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (app.isPhoneManagedSettings()
                && (id == :callsign || id == :myTeam || id == :myRole || id == :reportingStrategy)) {
            WatchUi.showToast("Managed by the paired phone", null);
            return;
        }
        if (id == :callsign) {
            var initialCallsign = app.getCallsign().length() == 0 ? " " : app.getCallsign();
            WatchUi.pushView(new WatchUi.TextPicker(initialCallsign), new CallsignTextPickerDelegate(app, menu), WatchUi.SLIDE_UP);
        } else if (id == :myTeam) {
            WatchUi.pushView(buildMyTeamMenu(app), new MyTeamDelegate(app, menu), WatchUi.SLIDE_LEFT);
        } else if (id == :myRole) {
            var roleMenu = buildMyRoleCategoryMenu(app);
            WatchUi.pushView(roleMenu, new MyRoleCategoryDelegate(app, menu), WatchUi.SLIDE_LEFT);
        } else if (id == :reportingStrategy) {
            var reportingMenu = buildReportingStrategyMenu(app);
            WatchUi.pushView(reportingMenu, new ReportingStrategyDelegate(app, reportingMenu, menu), WatchUi.SLIDE_LEFT);
        } else if (id == :userMetrics) {
            WatchUi.pushView(buildUserMetricsMenu(app), new UserMetricsDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class ReportingStrategyDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var preferencesMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, reportingMenu as WatchUi.Menu2, parentMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = reportingMenu;
        preferencesMenu = parentMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :dynamicReporting) {
            app.setDynamicReportingEnabled(true);
            updatePreferenceLabel("Dynamic");
            item.setSubLabel("Selected");
            menu.getItem(menu.findItemById(:constantReporting)).setSubLabel(null);
            var dynamicMenu = buildDynamicReportingMenu(app);
            WatchUi.pushView(dynamicMenu, new ReportingIntervalsDelegate(app, dynamicMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :constantReporting) {
            app.setDynamicReportingEnabled(false);
            updatePreferenceLabel("Static");
            item.setSubLabel("Selected");
            menu.getItem(menu.findItemById(:dynamicReporting)).setSubLabel(null);
            var constantMenu = buildConstantReportingMenu(app);
            WatchUi.pushView(constantMenu, new ReportingIntervalsDelegate(app, constantMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :saveBatteryOnWifi) {
            var wifiMenu = buildSaveBatteryOnWifiMenu(app);
            WatchUi.pushView(wifiMenu, new SaveBatteryOnWifiDelegate(app, wifiMenu, menu), WatchUi.SLIDE_LEFT);
        } else if (id == :physiologicalMonitoring) {
            var enabled = !app.isPhysiologicalMonitoringEnabled();
            app.setPhysiologicalMonitoringEnabled(enabled);
            item.setSubLabel(toolToggleLabel(enabled));
            WatchUi.requestUpdate();
        } else if (id == :batdokCot) {
            var enabled = !app.isBatdokCotEnabled();
            app.setBatdokCotEnabled(enabled);
            item.setSubLabel(toolToggleLabel(enabled));
            WatchUi.requestUpdate();
        }
    }

    function updatePreferenceLabel(value as String) as Void {
        var item = preferencesMenu.getItem(preferencesMenu.findItemById(:reportingStrategy));
        if (item != null) { item.setSubLabel(value); }
    }
}

(:extendedCode)
class ReportingIntervalsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, intervalMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = intervalMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var setting = reportingIntervalSetting(item.getId() as Symbol);
        var valuesMenu = buildReportingIntervalValuesMenu(app, setting);
        WatchUi.pushView(valuesMenu, new ReportingIntervalValuesDelegate(app, valuesMenu, menu, setting), WatchUi.SLIDE_LEFT);
    }
}

(:extendedCode)
class ReportingIntervalValuesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var valuesMenu as WatchUi.Menu2;
    var intervalMenu as WatchUi.Menu2;
    var setting as Symbol;

    function initialize(application as StandaloneApp, valueMenu as WatchUi.Menu2, parentMenu as WatchUi.Menu2, intervalSetting as Symbol) {
        Menu2InputDelegate.initialize();
        app = application;
        valuesMenu = valueMenu;
        intervalMenu = parentMenu;
        setting = intervalSetting;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var seconds = item.getId() as Number;
        app.setReportingInterval(setting, seconds);
        var parentId = setting == :stationary ? :intervalStationary : setting == :onFoot ? :intervalOnFoot : setting == :vehicle ? :intervalVehicle : setting == :whileAlerting ? :intervalWhileAlerting : :intervalConstant;
        intervalMenu.getItem(intervalMenu.findItemById(parentId)).setSubLabel(seconds.toString() + " seconds");
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

(:extendedCode)
class SaveBatteryOnWifiDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var wifiMenu as WatchUi.Menu2;
    var reportingMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, modeMenu as WatchUi.Menu2, parentMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        wifiMenu = modeMenu;
        reportingMenu = parentMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :wifiAll || id == :wifiNone || id == :wifiSome) {
            var mode = id == :wifiAll ? "All WiFi Connections" : id == :wifiNone ? "No WiFi Connections" : "Some WiFi Connections";
            app.setSaveBatteryOnWifiMode(mode);
            reportingMenu.getItem(reportingMenu.findItemById(:saveBatteryOnWifi)).setSubLabel(mode);
            item.setSubLabel("Selected");
            if (id == :wifiSome) {
                var networksMenu = buildWifiNetworkMenu(app);
                WatchUi.pushView(networksMenu, new WifiNetworkDelegate(app, networksMenu), WatchUi.SLIDE_LEFT);
            }
        }
    }
}

(:extendedCode)
class WifiNetworkDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, networkMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = networkMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :addWifiNetwork) {
            WatchUi.pushView(new WatchUi.TextPicker(""), new WifiNetworkTextPickerDelegate(app, menu), WatchUi.SLIDE_UP);
        } else if (id instanceof String) {
            var ssid = id as String;
            app.toggleWifiNetwork(ssid);
            item.setSubLabel(app.isWifiNetworkSelected(ssid) ? "Selected" : "Not selected");
        }
    }
}

(:extendedCode)
class WifiNetworkTextPickerDelegate extends WatchUi.TextPickerDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, networkMenu as WatchUi.Menu2) {
        TextPickerDelegate.initialize();
        app = application;
        menu = networkMenu;
    }

    function onTextEntered(value as String, changed as Boolean) as Boolean {
        if (changed && value.length() > 0) {
            var networks = app.getKnownWifiNetworks();
            var exists = false;
            for (var index = 0; index < networks.size(); index++) {
                if ((networks[index] as String).equals(value)) { exists = true; }
            }
            if (!exists) {
                app.addKnownWifiNetwork(value);
                addMenuEntry(menu, value, "Selected", value);
            }
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onCancel() as Boolean {
        return true;
    }
}

(:extendedCode)
class MyTeamDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var preferencesMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, menu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        preferencesMenu = menu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        app.setMyTeamColor(teamColorForMenuId(item.getId() as Symbol));
        var teamItem = preferencesMenu.getItem(preferencesMenu.findItemById(:myTeam));
        if (teamItem != null) {
            teamItem.setSubLabel(app.getMyTeamColor());
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

}

(:extendedCode)
class MyRoleCategoryDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var preferencesMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, menu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        preferencesMenu = menu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var category = item.getId() == :myRoleLeo ? "LEO" : "MIL";
        var roleMenu = buildMyRoleOptionsMenu(app, category);
        WatchUi.pushView(roleMenu, new MyRoleOptionsDelegate(app, preferencesMenu, category, roleMenu), WatchUi.SLIDE_LEFT);
    }
}

(:extendedCode)
class MyRoleOptionsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var preferencesMenu as WatchUi.Menu2;
    var category as String;
    var roles as Array<String>;

    function initialize(application as StandaloneApp, menu as WatchUi.Menu2, roleCategory as String, roleMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        preferencesMenu = menu;
        category = roleCategory;
        roles = myRoleOptions(category);
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var index = item.getId() as Number;
        if (index >= 0 && index < roles.size()) {
            app.setMyRole(category, roles[index] as String);
            var roleItem = preferencesMenu.getItem(preferencesMenu.findItemById(:myRole));
            if (roleItem != null) {
                roleItem.setSubLabel(app.getMyRoleLabel());
            }
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

(:extendedCode)
class CallsignTextPickerDelegate extends WatchUi.TextPickerDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, preferencesMenu as WatchUi.Menu2) {
        TextPickerDelegate.initialize();
        app = application;
        menu = preferencesMenu;
    }

    function onTextEntered(value as String, changed as Boolean) as Boolean {
        if (changed) {
            app.setCallsign(value);
            var callsign = app.getCallsign();
            menu.getItem(menu.findItemById(:callsign)).setSubLabel(callsign.length() == 0 ? null : callsign);
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onCancel() as Boolean {
        return true;
    }
}

(:extendedCode)
class NetworkPreferencesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var parentCallback as Method? = null;

    function initialize(application as StandaloneApp, preferencesMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = preferencesMenu;
        app.getTakClient().statusCallback = method(:onClientStatusChanged);
    }

    function getRelayClient() as TakClient {
        return app.getTakClient();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
            WatchUi.showToast(app.getTakClient().relayLabel("locked"), null);
            onClientStatusChanged();
            return;
        }
        if (id == :sitxDeviceApi) {
            var sitxMenu = buildSitxDeviceApiMenu(app);
            WatchUi.pushView(sitxMenu, new SitxDeviceApiDelegate(app, sitxMenu, menu), WatchUi.SLIDE_LEFT);
        } else if (id == :takRelayMenu) {
            var relayMenu = buildTakRelayMenu(app);
            var delegate = new NetworkPreferencesDelegate(app, relayMenu);
            delegate.parentCallback = method(:onClientStatusChanged);
            WatchUi.pushView(relayMenu, delegate, WatchUi.SLIDE_LEFT);
        } else if (id == :wearTakCompanionRelay) {
            var client = getRelayClient();
            client.statusCallback = method(:onClientStatusChanged);
            if (client.relayEnabled) {
                client.disconnect();
            } else {
                client.connect();
            }
            onClientStatusChanged();
        } else if (id == :wearTakCompanionSetup) {
            WatchUi.showToast("iPhone: authorize Garmin in WearTAK Companion, select watch, then enable relay.", null);
        } else if (id == :itakRelay || id == :takAwareRelay) {
            WatchUi.showToast(item.getLabel() + " - " + item.getSubLabel(), null);
        }
    }

    function onClientStatusChanged() as Void {
        var client = getRelayClient();
        var index = menu.findItemById(:wearTakCompanionRelay);
        if (index >= 0) {
            var item = menu.getItem(index);
            if (item instanceof WatchUi.ToggleMenuItem) { item.setEnabled(client.relayEnabled); }
        }
        var statusIndex = menu.findItemById(:relayState);
        if (statusIndex >= 0) {
            menu.getItem(statusIndex).setSubLabel(client.relayStateLabel());
        }
        WatchUi.requestUpdate();
    }

    function onBack() as Void {
        app.getTakClient().statusCallback = parentCallback;
        if (parentCallback != null) { parentCallback.invoke(); }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

(:extendedCode)
class TakChannelsMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var servers as Array;
    var channels as Array;
    var serverIndex as Number = -1;
    var showingChannels as Boolean = false;
    var busy as Boolean = false;

    function initialize(application as StandaloneApp, serverList as Array, channelList as Array) {
        Menu2InputDelegate.initialize();
        app = application;
        servers = serverList;
        channels = channelList;
        app.getTakClient().setChannelsCallback(method(:onChannelsResponse));
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :backChannels) {
            onBack();
            return;
        }
        if (id == :channelRelayOff) {
            var networkMenu = buildNetworkPreferencesMenu(app);
            WatchUi.pushView(networkMenu, new NetworkPreferencesDelegate(app, networkMenu), WatchUi.SLIDE_LEFT);
            return;
        }
        if (id == :channelStatus) { return; }
        if (!(item.getId() instanceof Number) || busy) { return; }
        if (showingChannels) {
            var bitPosition = item.getId() as Number;
            for (var index = 0; index < channels.size(); index++) {
                var channel = channels[index] as Dictionary;
                if (channel.get("bitpos") == bitPosition) {
                    busy = true;
                    app.getTakClient().updateChannel(serverIndex, bitPosition, channel.get("active") != true);
                    WatchUi.showToast("Updating channel...", null);
                    return;
                }
            }
            return;
        }

        serverIndex = item.getId() as Number;
        busy = true;
        app.getTakClient().requestChannels(serverIndex);
        WatchUi.showToast("Loading channels...", null);
    }

    function onChannelsResponse(msgType as String, payload as Dictionary) as Void {
        if (msgType == "channels_error") {
            busy = false;
            WatchUi.showToast(payload.get("error").toString(), null);
        } else if (msgType == "channels_servers_response") {
            var serverList = payload.get("servers");
            servers = serverList instanceof Array ? serverList as Array : [];
            busy = false;
            var emptyLabel = servers.size() == 0 ? "No enabled servers" : "";
            WatchUi.switchToView(buildChannelServersMenu(servers, emptyLabel), self, WatchUi.SLIDE_LEFT);
        } else if (msgType == "channels_response") {
            var channelList = payload.get("channels");
            channels = channelList instanceof Array ? channelList as Array : [];
            var serverName = payload.get("serverName").toString();
            showingChannels = true;
            busy = false;
            WatchUi.switchToView(buildChannelsMenu(serverName, channels), self, WatchUi.SLIDE_LEFT);
        }
    }

    function onBack() as Void {
        busy = false;
        if (showingChannels) {
            showingChannels = false;
            var emptyLabel = servers.size() == 0 ? "No enabled servers" : "";
            WatchUi.switchToView(buildChannelServersMenu(servers, emptyLabel), self, WatchUi.SLIDE_RIGHT);
        } else {
            app.getTakClient().setChannelsCallback(null);
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

(:extendedCode)
class SitxDeviceApiDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var networkMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, sitxMenu as WatchUi.Menu2, parentMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = sitxMenu;
        networkMenu = parentMenu;
        app.getSitxClient().statusCallback = method(:updateMenu);
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :sitxBack) { WatchUi.popView(WatchUi.SLIDE_DOWN); return; }
        if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
            WatchUi.showToast(app.getTakClient().relayLabel("locked"), null);
            return;
        }
        var id = item.getId();
        var client = app.getSitxClient();
        if (id == :sitxEnabledToggle) {
            client.setTakEnabled(!client.isTakEnabled());
        } else if (id == :sitxApiHost) {
            WatchUi.pushView(new WatchUi.TextPicker(client.getOrganizationAddress()), new SitxSettingsTextPickerDelegate(app, menu), WatchUi.SLIDE_UP);
        } else if (id == :sitxGroup) {
            var groupsMenu = buildSitxGroupsMenu(app);
            WatchUi.pushView(groupsMenu, new SitxGroupsDelegate(app, groupsMenu, menu, networkMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :sitxStatus) {
            if (client.getUserCode().length() > 0) {
                WatchUi.showToast("Auth code: " + client.getUserCode(), null);
                if (client.getVerificationUrl().length() > 0) {
                    Communications.openWebPage(client.getVerificationUrl(), null, null);
                }
            }
        } else if (id == :sitxReauth) {
            client.refreshAuthCode();
        } else if (id == :sitxRemove) {
            client.forgetAuthorization();
        } else if (id == :sitxBack) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
        updateMenu();
    }

    function updateMenu() as Void {
        var client = app.getSitxClient();
        var organization = client.getOrganizationAddress();
        setMenuSubLabel(:sitxApiHost, organization.length() == 0 ? "Not set" : organization);
        setMenuSubLabel(:sitxEnabledToggle, toolToggleLabel(client.isTakEnabled()));
        setMenuSubLabel(:sitxGroup, client.getSelectedGroupName());
        setMenuSubLabel(:sitxStatus, client.statusText());
        var parentStatus = networkMenu.getItem(networkMenu.findItemById(:sitxDeviceApi));
        if (parentStatus != null) {
            parentStatus.setSubLabel(client.networkStatusLabel());
        }
        WatchUi.requestUpdate();
    }

    function setMenuSubLabel(id as Symbol, value as String) as Void {
        var item = menu.getItem(menu.findItemById(id));
        if (item != null) {
            item.setSubLabel(value);
        }
    }
}

(:extendedCode)
class SitxGroupsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var groupsMenu as WatchUi.Menu2;
    var sitxMenu as WatchUi.Menu2;
    var networkMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, groupMenu as WatchUi.Menu2, settingsMenu as WatchUi.Menu2, parentNetworkMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        groupsMenu = groupMenu;
        sitxMenu = settingsMenu;
        networkMenu = parentNetworkMenu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :sitxGroupBack || id == :sitxNoGroups) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        }
        if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
            WatchUi.showToast(app.getTakClient().relayLabel("locked"), null);
            return;
        }
        if (!(id instanceof Number)) { return; }
        var groups = app.getSitxClient().getGroups();
        var index = id as Number;
        if (index < 0 || index >= groups.size()) { return; }
        app.getSitxClient().setSelectedGroup(groups[index] as SitxGroup);
        var groupItem = sitxMenu.getItem(sitxMenu.findItemById(:sitxGroup));
        if (groupItem != null) { groupItem.setSubLabel(app.getSitxClient().getSelectedGroupName()); }
        var stateItem = sitxMenu.getItem(sitxMenu.findItemById(:sitxStatus));
        if (stateItem != null) { stateItem.setSubLabel(app.getSitxClient().statusText()); }
        var networkItem = networkMenu.getItem(networkMenu.findItemById(:sitxDeviceApi));
        if (networkItem != null) { networkItem.setSubLabel(app.getSitxClient().networkStatusLabel()); }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

(:extendedCode)
class SitxSettingsTextPickerDelegate extends WatchUi.TextPickerDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, sitxMenu as WatchUi.Menu2) {
        TextPickerDelegate.initialize();
        app = application;
        menu = sitxMenu;
    }

    function onTextEntered(value as String, changed as Boolean) as Boolean {
        if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
            WatchUi.showToast(app.getTakClient().relayLabel("locked"), null);
            return false;
        }
        if (changed) {
            app.getSitxClient().setApiHost(value);
            var organization = app.getSitxClient().getOrganizationAddress();
            menu.getItem(menu.findItemById(:sitxApiHost)).setSubLabel(organization.length() == 0 ? "Not set" : organization);
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onCancel() as Boolean {
        return true;
    }
}

(:extendedCode)
class AlertingPreferencesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :environmentalAlerts) {
            WatchUi.pushView(buildEnvironmentalAlertsMenu(app), new EnvironmentalAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :batteryAlertsToggle) {
            app.setBatteryAlertsEnabled(!app.isBatteryAlertsEnabled());
            item.setSubLabel(batteryAlertsLabel(app));
            WatchUi.requestUpdate();
        } else if (id == :physiologicalAlerts) {
            WatchUi.pushView(buildPhysiologicalAlertsMenu(app), new PhysiologicalAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :sos) {
            var sosMenu = buildSosMenu(app);
            WatchUi.pushView(sosMenu, new SosMenuDelegate(app, true), WatchUi.SLIDE_LEFT);
        } else if (id == :toolPreferences) {
            WatchUi.pushView(buildToolPreferencesMenu(app), new ToolPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class EnvironmentalAlertsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :immersionAlertsToggle) {
            app.setImmersionAlertsEnabled(!app.isImmersionAlertsEnabled());
            item.setSubLabel(immersionAlertsLabel(app));
            WatchUi.requestUpdate();
        } else if (id == :atmPressureAlerts) {
            WatchUi.pushView(buildAtmPressureAlertsMenu(app), new AtmPressureAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class AtmPressureAlertsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :lowPressureAlertsToggle) {
            app.setLowPressureAlertsEnabled(!app.isLowPressureAlertsEnabled());
            item.setSubLabel(pressureAlertsLabel(app.isLowPressureAlertsEnabled()));
            WatchUi.requestUpdate();
        } else if (id == :highPressureAlertsToggle) {
            app.setHighPressureAlertsEnabled(!app.isHighPressureAlertsEnabled());
            item.setSubLabel(pressureAlertsLabel(app.isHighPressureAlertsEnabled()));
            WatchUi.requestUpdate();
        } else if (id == :lowPressureThreshold || id == :highPressureThreshold) {
            var setting = id as Symbol;
            WatchUi.pushView(buildPressureValueMenu(app, setting), new AlertValueDelegate(app, setting, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
function buildPressureValueMenu(app as StandaloneApp, setting as Symbol) as WatchUi.Menu2 {
    var menu = createMenu(setting == :lowPressureThreshold ? "Low Pressure Threshold" : "High Pressure Threshold");
    if (setting == :lowPressureThreshold) {
        addAlertValues(menu, 800, 1100, 5);
    } else {
        addAlertValues(menu, 1000, 3000, 100);
    }
    return menu;
}

(:extendedCode)
class PhysiologicalAlertsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :physiologicalMonitoring) {
            app.setPhysiologicalMonitoringEnabled(!app.isPhysiologicalMonitoringEnabled());
            item.setSubLabel(toolToggleLabel(app.isPhysiologicalMonitoringEnabled()));
            WatchUi.requestUpdate();
        } else if (id == :physiologicalAlertsToggle) {
            app.setPhysiologicalAlertsEnabled(!app.isPhysiologicalAlertsEnabled());
            item.setSubLabel(physiologicalAlertsLabel(app));
            WatchUi.requestUpdate();
        } else if (id == :restingHeartRateAlerts) {
            WatchUi.pushView(buildRestingHeartRateMenu(app), new RestingHeartRateDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :exertionAlerts) {
            WatchUi.pushView(buildExertionAlertsMenu(app), new ExertionAlertsDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class RestingHeartRateDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :highThreshold || id == :highWarning || id == :highAlert || id == :lowThreshold || id == :lowWarning || id == :lowAlert) {
            var setting = id as Symbol;
            WatchUi.pushView(buildAlertValueMenu(app, setting, item), new AlertValueDelegate(app, setting, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class ExertionAlertsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :exertionWarningThreshold || id == :exertionWarningLength || id == :exertionAlertThreshold || id == :exertionAlertLength) {
            var setting = id as Symbol;
            WatchUi.pushView(buildAlertValueMenu(app, setting, item), new AlertValueDelegate(app, setting, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class UserMetricsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :medicalProfile) {
            WatchUi.pushView(buildMedicalProfileMenu(app), new MedicalProfileDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (item.getId() == :gaitTracking) {
            WatchUi.pushView(buildGaitTrackingMenu(app), new GaitTrackingDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class MedicalProfileDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :birthYear || id == :height || id == :weight || id == :sex || id == :bloodType || id == :userType) {
            var setting = id as Symbol;
            WatchUi.pushView(buildProfileValueMenu(app, setting), new ProfileValueDelegate(app, setting, item), WatchUi.SLIDE_LEFT);
        } else if (id == :allergies) {
            var allergyMenu = buildAllergiesMenu(app);
            WatchUi.pushView(allergyMenu, new AllergiesDelegate(app, allergyMenu, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class AllergiesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;
    var parentItem as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, allergiesMenu as WatchUi.Menu2, profileItem as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = allergiesMenu;
        parentItem = profileItem;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var allergy = item.getId() as String;
        app.toggleAllergy(allergy);
        parentItem.setSubLabel(app.allergiesLabel());
        refreshLabels();
        WatchUi.requestUpdate();
    }

    function refreshLabels() as Void {
        var options = allergyOptions();
        for (var i = 0; i < options.size(); i++) {
            var item = menu.getItem(i) as WatchUi.MenuItem;
            item.setSubLabel(app.isAllergySelected(options[i] as String) ? "Enabled" : "Disabled");
        }
    }
}

(:extendedCode)
class ProfileValueDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var setting as Symbol;
    var parentItem as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, profileSetting as Symbol, item as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        setting = profileSetting;
        parentItem = item;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var value = item.getId();
        app.setUserMetric(setting, value);
        parentItem.setSubLabel(profileSettingLabel(setting, value));
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

(:extendedCode)
class GaitTrackingDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :uniformWaistSize || id == :strideLength || id == :uniformPantsLength || id == :loadoutWeight) {
            var setting = id as Symbol;
            WatchUi.pushView(buildProfileValueMenu(app, setting), new ProfileValueDelegate(app, setting, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class AlertValueDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var setting as Symbol;
    var parentItem as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, alertSetting as Symbol, item as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        setting = alertSetting;
        parentItem = item;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var value = item.getId() as Number;
        app.setAlertSetting(setting, value);
        parentItem.setSubLabel(alertSettingLabel(setting, value));
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

(:extendedCode)
class ToolPreferencesDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :bloodhoundCompass) {
            WatchUi.pushView(buildBloodhoundMenu(app), new BloodhoundDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :plugins) {
            WatchUi.pushView(buildPluginsMenu(), new ToolPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :commands || id == :ditto || id == :everywhereComms ||
            id == :goTenna || id == :somewearLabs) {
            // Menu2 toggles before onSelect; placeholders must never remain enabled.
            if (item instanceof WatchUi.ToggleMenuItem) {
                item.setEnabled(false);
            }
        } else if (id == :sensorManager) {
            WatchUi.pushView(buildSensorManagerMenu(app), new ToolPreferencesDelegate(app), WatchUi.SLIDE_LEFT);
        } else if (id == :sensorManagerEnabledToggle) {
            app.setSensorManagerEnabled(!app.isSensorManagerEnabled());
            item.setSubLabel(toolToggleLabel(app.isSensorManagerEnabled()));
        } else if (id == :dataSync) {
            openDataSync(app);
        } else if (id == :mopp) {
            var moppMenu = new MoppMenu(app);
            WatchUi.pushView(moppMenu, new MoppDelegate(app, moppMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :laceStatus) {
            var statusMenu = buildUserStatusMenu(app, :lace);
            WatchUi.pushView(statusMenu, new UserStatusMenuDelegate(app, :lace, statusMenu), WatchUi.SLIDE_LEFT);
        } else if (id == :clearPoints) {
            var confirmation = createMenu(WatchUi.loadResource(Rez.Strings.ConfirmClearPointsTitle));
            addMenuEntry(confirmation, WatchUi.loadResource(Rez.Strings.LabelClearPoints), null, :clear);
            addMenuEntry(confirmation, WatchUi.loadResource(Rez.Strings.LabelCancel), null, :cancel);
            WatchUi.pushView(confirmation, new ClearPointsDelegate(app), WatchUi.SLIDE_UP);
        } else if (id == :chat) {
            WatchUi.pushView(buildChatMenu(app), new ChatMenuDelegate(app), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class BloodhoundDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :bloodhoundProximityVibrationToggle) {
            app.setBloodhoundProximityVibrationEnabled(!app.isBloodhoundProximityVibrationEnabled());
            item.setSubLabel(toolToggleLabel(app.isBloodhoundProximityVibrationEnabled()));
            WatchUi.requestUpdate();
        } else if (id == :bloodhoundProximityRadius) {
            WatchUi.pushView(buildBloodhoundRadiusMenu(app), new BloodhoundValueDelegate(app, :radius, item), WatchUi.SLIDE_LEFT);
        } else if (id == :bloodhoundProximityIntensity) {
            WatchUi.pushView(buildBloodhoundIntensityMenu(app), new BloodhoundValueDelegate(app, :intensity, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
class BloodhoundValueDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var setting as Symbol;
    var parentItem as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, bloodhoundSetting as Symbol, item as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        setting = bloodhoundSetting;
        parentItem = item;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var value = item.getId();
        if (setting == :radius) {
            app.setBloodhoundProximityRadius(value as Number);
            parentItem.setSubLabel(app.formatDistance(value as Number, 0));
        } else {
            app.setBloodhoundProximityIntensity(value as String);
            parentItem.setSubLabel(value as String);
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

(:extendedCode)
class ClearPointsDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;

    function initialize(application as StandaloneApp) {
        Menu2InputDelegate.initialize();
        app = application;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :clear) {
            if (app.getMapView().clearDroppedPoints()) {
                WatchUi.showToast(app.text(Rez.Strings.TextOldPointsCleared), null);
            }
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
