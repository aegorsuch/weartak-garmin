import Toybox.Application;
import Toybox.ActivityMonitor;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

(:extendedCode)
class StandaloneApp extends Application.AppBase {
    var incomingPointMenuItem as WatchUi.MenuItem? = null;
    var incomingPointsMenu as IncomingPointsMenu? = null;
    var visibleMainMenu as MainMenu? = null;

    function refreshIncomingPointCount() as Void {
        if (visibleMainMenu != null) { visibleMainMenu.refresh(); }
        if (incomingPointMenuItem != null) {
            var count = getMapView().pendingIncomingPoints.size();
            incomingPointMenuItem.setSubLabel(count > 0 ? count.toString() + " " + WatchUi.loadResource(Rez.Strings.IncomingPointNew) : null);
        }
        if (incomingPointsMenu != null) { incomingPointsMenu.refresh(); }
        WatchUi.requestUpdate();
    }

    const APP_VERSION = "5.9.1-cef8f15";

    private var view;
    private var takClient;
    private var sitxClient;
    var selfStatus as UserStatus.UserSelfStatus;
    private var versionTapCount as Number = 0;
    private var devModeEnabled as Boolean = false;
    private var networkPreferencesLocked as Boolean = false;
    private var phoneManagedSettings as Boolean = false;
    private var distanceUnitPreference as String = "Metric";
    private var companionDistanceUnitPreference as String? = null;
    private var customManualAlerts as Array<String> = [];
    private var customChatQuickReplies as Array<String> = [];
    var chats as ChatConversations = new ChatConversations();
    var chatRoomsMenu as ChatRoomsMenu? = null;
    var chatConversationMenu as ChatConversationMenu? = null;
    var mainMenuReturn as MainMenuReturn? = null;

    function returnToMainMenu() as Void {
        if (mainMenuReturn == null) { mainMenuReturn = new MainMenuReturn(); }
        mainMenuReturn.start();
    }

    private var sensorInfo;
    private var exertionPercent as Number = 0;
    private var lastStepCount as Number? = null;
    private var lastStepSampleTime as Number? = null;
    private var lastStepTime as Number? = null;
    private var lastGpsMovementTime as Number? = null;
    private var lastGpsFixTime as Number? = null;
    private var reportingSpeed as DynamicReporting = new DynamicReporting();
    private var lastHeartRateSampleTime as Number? = null;
    private var lastPliSentTime as Number? = null;
    private var lastActionPliSentTime as Number? = null;
    private var locationRefreshPending as Boolean = false;
    private var lastVersionTapTime as Number? = null;
    private var locationServices as Boolean = true;
    private var physiologicalAlertsEnabled as Boolean = false;
    private var batteryAlertsEnabled as Boolean = false;
    private var immersionAlertsEnabled as Boolean = false;
    private var lowPressureAlertsEnabled as Boolean = false;
    private var highPressureAlertsEnabled as Boolean = false;
    private var lowPressureThreshold as Number = 950;
    private var highPressureThreshold as Number = 2000;
    private var bloodhoundProximityVibrationEnabled as Boolean = true;
    private var bloodhoundProximityRadius as Number = 50;
    private var bloodhoundProximityIntensity as String = "Single Burst";
    private var sensorManagerEnabled as Boolean = false;
    private var highRestingHeartRate as Number = 120;
    private var highRestingWarningLength as Number = 5;
    private var highRestingAlertLength as Number = 10;
    private var lowRestingHeartRate as Number = 40;
    private var lowRestingWarningLength as Number = 5;
    private var lowRestingAlertLength as Number = 10;
    private var highRestingWarningActive as Boolean = false;
    private var highRestingAlertActive as Boolean = false;
    private var lowRestingWarningActive as Boolean = false;
    private var lowRestingAlertActive as Boolean = false;
    private var highRestingSince as Number? = null;
    private var lowRestingSince as Number? = null;
    private var lowPressureAlertActive as Boolean = false;
    private var highPressureAlertActive as Boolean = false;
    private var pressureSamples as Array<Float> = [];
    private var lastPressureSampleTime as Number? = null;
    private var lowPressureSince as Number? = null;
    private var highPressureSince as Number? = null;
    private var immersionBaseline as Number? = null;
    private var immersionSamples as Number = 0;
    private var immersionSince as Number? = null;
    private var lastImmersionSampleTime as Number? = null;
    private var exertionWarningThreshold as Number = 80;
    private var exertionWarningLength as Number = 120;
    private var exertionAlertThreshold as Number = 90;
    private var exertionAlertLength as Number = 120;
    private var exertionWarningActive as Boolean = false;
    private var exertionAlertActive as Boolean = false;
    private var exertionWarningSince as Number? = null;
    private var exertionAlertSince as Number? = null;
    private var birthYear as Number = 1990;
    private var height as Number = 68;
    private var weight as Number = 155;
    private var sex as String = "Not Set";
    private var callsign as String = "";
    private var dashboardMetric as String = "Exertion";
    private var moppLevel as Number? = null;
    private var myTeamColor as String = "Blue";
    private var myRoleCategory as String = "MIL";
    private var myRole as String = "Team Member";
    private var dynamicReportingEnabled as Boolean = true;
    private var stationaryReportingInterval as Number = 3600;
    private var onFootReportingInterval as Number = 60;
    private var vehicleReportingInterval as Number = 60;
    private var whileAlertingReportingInterval as Number = 10;
    private var constantReportingInterval as Number = 60;
    private var saveBatteryOnWifiMode as String = "All WiFi Connections";
    private var knownWifiNetworks as Array = [];
    private var selectedWifiNetworks as Array = [];
    private var physiologicalMonitoringEnabled as Boolean = true;
    private var batdokCotEnabled as Boolean = true;
    private var bloodType as String = "Unknown";
    private var userType as String = "N/A";
    private var allergies as Array = ["N/A"];
    private var uniformWaistSize as Number = 32;
    private var strideLength as Number = 30;
    private var uniformPantsLength as Number = 32;
    private var loadoutWeight as Number = 72;

    function initialize() {
        Application.AppBase.initialize();
        Diagnostics.journal.restore(Time.now().value());
        takClient = new TakClient();
        selfStatus = new UserStatus.UserSelfStatus(takClient);
        sitxClient = new SitxClient();
        takClient.incomingCotCallback = method(:onIncomingCot);
        takClient.incomingRouteCallback = method(:onIncomingRoute);
        takClient.incomingSourceRemovedCallback = method(:onIncomingCotSourceRemoved);
        takClient.incomingUserLifecycleCallback = method(:onIncomingUserLifecycle);
        takClient.incomingChatCallback = method(:onIncomingChat);
        takClient.phoneSettingsCallback = method(:applyPhoneSettings);
        takClient.watchSettingsCallback = method(:buildWatchSettings);
        takClient.unitPreferencesCallback = method(:setCompanionDistanceUnitPreference);
        takClient.userProfileCallback = method(:buildUserProfile);
        takClient.relayReadyCallback = method(:onRelayReady);
        var storedLocationServices = Application.Storage.getValue("locationServices");
        if (storedLocationServices != null) {
            locationServices = storedLocationServices as Boolean;
        }
        loadAlertSettings();
        applyLocationServices();
        applyPhysiologicalMonitoring();
        Sensor.enableSensorEvents(method(:onSensor));
    }

    function getAppVersion() as String {
        return APP_VERSION;
    }

    function getMoppLevel() as Number? { return moppLevel; }

    function loadMoppLevel() as Void {
        var stored = Application.Storage.getValue("moppLevel");
        var savedAt = null;
        if (stored instanceof Dictionary) {
            savedAt = stored.get("savedAt");
            stored = stored.get("level");
        }
        moppLevel = stored instanceof Number && stored >= 0 && stored <= 4 ? stored : null;
        var validSavedState = (stored == null || moppLevel != null)
            && savedAt instanceof Number && savedAt >= 0 && savedAt <= Time.now().value();
        takClient.selfStatus.setPpe(moppLevel, validSavedState
            ? takClient.cotTimestamp(new Time.Moment(savedAt)) : null);
    }

    function setMoppLevel(level as Number?) as Boolean {
        if (level != null && (level < 0 || level > 4)) {
            System.println("Invalid manual MOPP level");
            return false;
        }
        var savedAt = Time.now();
        try {
            Application.Storage.setValue("moppLevel", {"level" => level, "savedAt" => savedAt.value()});
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("MOPP storage full: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("MOPP storage unavailable: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        }
        moppLevel = level;
        takClient.selfStatus.setPpe(level, takClient.cotTimestamp(savedAt));
        WatchUi.requestUpdate();
        return true;
    }

    function getCallsign() as String {
        return callsign;
    }

    function getDashboardMetric() as String {
        return dashboardMetric;
    }

    function setDashboardMetric(value as String) as Void {
        if (!isDashboardMetric(value)) { return; }
        try {
            Application.Storage.setValue("dashboardMetric", value);
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK top metric storage full: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return;
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK top metric storage unavailable: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return;
        }
        dashboardMetric = value;
        WatchUi.requestUpdate();
    }

    function isDashboardMetric(value) as Boolean {
        return value instanceof String && (value.equals("Exertion") || value.equals("Heart Rate")
            || value.equals("Lat/Long") || value.equals("MGRS") || value.equals("Skin Temp") || value.equals("Steps"));
    }

    function loadDashboardMetric() as Void {
        var stored = Application.Storage.getValue("dashboardMetric");
        dashboardMetric = isDashboardMetric(stored) ? stored as String : "Exertion";
        if (stored != null && !isDashboardMetric(stored)) { setDashboardMetric("Exertion"); }
    }

    function dashboardMetricLabel(metric as String) as String {
        if (metric.equals("Exertion")) { return text(Rez.Strings.TextExertion); }
        if (metric.equals("Heart Rate")) { return text(Rez.Strings.TextHeartRate); }
        if (metric.equals("Lat/Long")) { return text(Rez.Strings.TextLatLon); }
        if (metric.equals("MGRS")) { return text(Rez.Strings.TextMgrs); }
        if (metric.equals("Skin Temp")) { return text(Rez.Strings.TopMetricSkinTemp); }
        return text(Rez.Strings.TopMetricSteps);
    }

    function getDashboardLocation() as Position.Location? {
        var info = takClient.lastPosition;
        return info == null ? null : dashboardLocationFromFix(info.position, info.accuracy,
            lastGpsFixTime, Time.now().value(), locationServices);
    }

    function dashboardLocationFromFix(location as Position.Location?, quality as Number,
            fixTime as Number?, now as Number, enabled as Boolean) as Position.Location? {
        if (!enabled || location == null || quality < Position.QUALITY_USABLE || fixTime == null
                || now < fixTime || now - fixTime > 60) { return null; }
        var degrees = location.toDegrees();
        if (!(degrees[0] >= -90 && degrees[0] <= 90 && degrees[1] >= -180 && degrees[1] <= 180)) { return null; }
        return location;
    }

    function getDashboardSteps() as Number? {
        var info = ActivityMonitor.getInfo();
        return info == null ? null : info.steps;
    }

    function dashboardMetricLines() as Array<String> {
        return dashboardMetricLinesFor(dashboardMetric);
    }

    function dashboardMetricLinesFor(metric as String) as Array<String> {
        var unavailable = text(Rez.Strings.TextUnavailable);
        if (metric.equals("Lat/Long") || metric.equals("MGRS")) {
            var location = getDashboardLocation();
            if (location == null) { return [text(Rez.Strings.TextWaitingForLocation)]; }
            var coordinates = location.toDegrees();
            if (!(coordinates[0] >= -90 && coordinates[0] <= 90
                    && coordinates[1] >= -180 && coordinates[1] <= 180)) { return [unavailable]; }
            if (metric.equals("Lat/Long")) {
                var degrees = location.toDegrees();
                return [degrees[0].format("%.5f") + ",", degrees[1].format("%.5f")];
            }
            var mgrs = getMapView().mgrsLabel(location);
            var firstSpace = mgrs.find(" ");
            var secondSpace = firstSpace == null ? null : mgrs.substring(firstSpace + 1, mgrs.length()).find(" ");
            if (secondSpace == null) { return [unavailable]; }
            var split = firstSpace + secondSpace + 1;
            return [mgrs.substring(0, split), mgrs.substring(split + 1, mgrs.length())];
        }
        if (!isPhysiologicalMonitoringEnabled() && (metric.equals("Exertion")
                || metric.equals("Heart Rate") || metric.equals("Skin Temp")
                || metric.equals("Steps"))) {
            return [text(Rez.Strings.LabelDisabled)];
        }
        if (metric.equals("Exertion")) {
            return [isExertionAvailable() ? getExertionPercent().format("%.0f") + "%" : unavailable];
        }
        if (metric.equals("Heart Rate")) {
            var heartRate = getHeartRate();
            return [heartRate == null ? unavailable : heartRate.toString() + " BPM"];
        }
        if (metric.equals("Steps")) {
            var steps = getDashboardSteps();
            return [steps == null ? unavailable : steps.toString()];
        }
        // Sensor.Info.temperature is not a skin-temperature measurement.
        return [unavailable];
    }

    function setCallsign(value as String) as Void {
        var normalized = normalizeCallsign(value);
        if (callsign.equals(normalized)) {
            return;
        }
        callsign = normalized;
        Application.Storage.setValue("callsign", callsign);
        requestPositionForAction("identity");
        sendPliNow();
    }

    function isCallsignWhitespace(character as String) as Boolean {
        return character.equals(" ") || character.equals("\t") || character.equals("\r") || character.equals("\n");
    }

    function getMyTeamColor() as String {
        return myTeamColor;
    }

    function setMyTeamColor(value as String) as Void {
        if (!isSupportedTeamColor(value)) {
            return;
        }
        if (myTeamColor.equals(value)) {
            return;
        }
        myTeamColor = value;
        Application.Storage.setValue("myTeamColor", myTeamColor);
        requestPositionForAction("identity");
        sendPliNow();
    }

    function isSupportedTeamColor(value as String) as Boolean {
        return value.equals("White") || value.equals("Yellow") || value.equals("Orange") || value.equals("Magenta")
            || value.equals("Red") || value.equals("Maroon") || value.equals("Purple") || value.equals("Dark Blue")
            || value.equals("Blue") || value.equals("Cyan") || value.equals("Teal") || value.equals("Green")
            || value.equals("Dark Green") || value.equals("Brown");
    }

    function isDynamicReportingEnabled() as Boolean {
        return dynamicReportingEnabled;
    }

    function setDynamicReportingEnabled(enabled as Boolean) as Void {
        dynamicReportingEnabled = enabled;
        Application.Storage.setValue("dynamicReportingEnabled", enabled);
        lastPliSentTime = null;
        sendPliIfDue();
    }

    function getReportingInterval(setting as Symbol) as Number {
        if (setting == :stationary) { return stationaryReportingInterval; }
        else if (setting == :onFoot) { return onFootReportingInterval; }
        else if (setting == :vehicle) { return vehicleReportingInterval; }
        else if (setting == :whileAlerting) { return whileAlertingReportingInterval; }
        return constantReportingInterval;
    }

    function setReportingInterval(setting as Symbol, seconds as Number) as Void {
        var key = "constantReportingInterval";
        if (setting == :stationary) {
            stationaryReportingInterval = seconds;
            key = "stationaryReportingInterval";
        } else if (setting == :onFoot) {
            onFootReportingInterval = seconds;
            key = "onFootReportingInterval";
        } else if (setting == :vehicle) {
            vehicleReportingInterval = seconds;
            key = "vehicleReportingInterval";
        } else if (setting == :whileAlerting) {
            whileAlertingReportingInterval = seconds;
            key = "whileAlertingReportingInterval";
        } else {
            constantReportingInterval = seconds;
        }
        Application.Storage.setValue(key, seconds);
        lastPliSentTime = null;
        sendPliIfDue();
    }

    function getSaveBatteryOnWifiMode() as String {
        return saveBatteryOnWifiMode;
    }

    function setSaveBatteryOnWifiMode(mode as String) as Void {
        if (mode.equals("All WiFi Connections") || mode.equals("No WiFi Connections") || mode.equals("Some WiFi Connections")) {
            saveBatteryOnWifiMode = mode;
            Application.Storage.setValue("saveBatteryOnWifiMode", mode);
        }
    }

    function getKnownWifiNetworks() as Array<String> {
        return knownWifiNetworks;
    }

    function isWifiNetworkSelected(ssid as String) as Boolean {
        for (var index = 0; index < selectedWifiNetworks.size(); index++) {
            if ((selectedWifiNetworks[index] as String).equals(ssid)) {
                return true;
            }
        }
        return false;
    }

    function addKnownWifiNetwork(ssid as String) as Void {
        if (ssid.length() == 0) { return; }
        for (var index = 0; index < knownWifiNetworks.size(); index++) {
            if ((knownWifiNetworks[index] as String).equals(ssid)) { return; }
        }
        knownWifiNetworks.add(ssid);
        selectedWifiNetworks.add(ssid);
        Application.Storage.setValue("knownWifiNetworks", knownWifiNetworks);
        Application.Storage.setValue("selectedWifiNetworks", selectedWifiNetworks);
    }

    function toggleWifiNetwork(ssid as String) as Void {
        if (isWifiNetworkSelected(ssid)) {
            for (var index = selectedWifiNetworks.size() - 1; index >= 0; index--) {
                if ((selectedWifiNetworks[index] as String).equals(ssid)) { selectedWifiNetworks.remove(index); }
            }
        } else {
            selectedWifiNetworks.add(ssid);
        }
        Application.Storage.setValue("selectedWifiNetworks", selectedWifiNetworks);
    }

    function isPhysiologicalMonitoringEnabled() as Boolean {
        return physiologicalMonitoringEnabled;
    }

    function isNetworkPreferencesLocked() as Boolean {
        return networkPreferencesLocked;
    }

    function setNetworkPreferencesLocked(locked as Boolean) as Void {
        networkPreferencesLocked = locked;
        Application.Storage.setValue("networkPreferencesLocked", locked);
    }

    // Ownership survives transport loss and restart; only intentional release clears it.
    function isPhoneManagedSettings() as Boolean {
        return phoneManagedSettings;
    }

    function setPhoneManagedSettings(managed as Boolean) as String? {
        if (phoneManagedSettings == managed) { return null; }
        var error = persistPhoneSetting("phoneManagedSettings", managed);
        if (error != null) { return "Could not save phone management (" + error + ")"; }
        phoneManagedSettings = managed;
        return null;
    }

    // A null payload explicitly releases ownership without rewriting provisioned values.
    function applyPhoneSettings(payload) as String? {
        if (payload == null) {
            return setPhoneManagedSettings(false);
        }
        if (!(payload instanceof Dictionary)) { return "Invalid settings payload"; }
        var settings = payload as Dictionary;

        var callsignValue = settings.get("callsign");
        if (settings.hasKey("callsign") && !(callsignValue instanceof String)) {
            return "Invalid callsign";
        }
        var teamValue = settings.get("team");
        if (settings.hasKey("team") && !(teamValue instanceof String)) { return "Invalid team"; }
        if (teamValue instanceof String && !isSupportedTeamColor(teamValue as String)) {
            return "Unsupported team: " + teamValue;
        }
        var roleValue = settings.get("role");
        if (settings.hasKey("role") && !(roleValue instanceof String)) { return "Invalid role"; }
        var roleCategory = null;
        if (roleValue instanceof String) {
            roleCategory = phoneRoleCategory(roleValue as String);
            if (roleCategory == null) { return "Unsupported role: " + roleValue; }
        }
        var intervalValue = settings.get("reportIntSecs");
        if (settings.hasKey("reportIntSecs") && !(intervalValue instanceof Number)) {
            return "Invalid reporting interval";
        }
        if (intervalValue instanceof Number && ((intervalValue as Number) < 1 || (intervalValue as Number) > 3600)) {
            return "Reporting interval out of range";
        }

        var managedValue = settings.get("phoneManagedSettings");
        if (settings.hasKey("phoneManagedSettings") && !(managedValue instanceof Boolean)) {
            return "Invalid phone-managed setting";
        }
        var normalizedCallsign = callsignValue instanceof String
                ? normalizeCallsign(callsignValue as String) : callsign;
        var nextTeam = teamValue instanceof String ? teamValue as String : myTeamColor;
        var nextRoleCategory = roleCategory != null ? roleCategory as String : myRoleCategory;
        var nextRole = roleValue instanceof String ? roleValue as String : myRole;
        var nextDynamicReporting = dynamicReportingEnabled;
        var nextInterval = constantReportingInterval;
        if (intervalValue instanceof Number) {
            nextDynamicReporting = false;
            nextInterval = intervalValue as Number;
        }
        var nextManaged = settings.get("phoneManagedSettings") == true;

        var oldValues = {
            "callsign" => callsign,
            "myTeamColor" => myTeamColor,
            "myRoleCategory" => myRoleCategory,
            "myRole" => myRole,
            "dynamicReportingEnabled" => dynamicReportingEnabled,
            "constantReportingInterval" => constantReportingInterval,
            "phoneManagedSettings" => phoneManagedSettings
        };
        var nextValues = {
            "callsign" => normalizedCallsign,
            "myTeamColor" => nextTeam,
            "myRoleCategory" => nextRoleCategory,
            "myRole" => nextRole,
            "dynamicReportingEnabled" => nextDynamicReporting,
            "constantReportingInterval" => nextInterval,
            "phoneManagedSettings" => nextManaged
        };
        var keys = [];
        if (settings.hasKey("callsign")) { keys.add("callsign"); }
        if (settings.hasKey("team")) { keys.add("myTeamColor"); }
        if (settings.hasKey("role")) {
            keys.add("myRoleCategory");
            keys.add("myRole");
        }
        if (settings.hasKey("reportIntSecs")) {
            keys.add("dynamicReportingEnabled");
            keys.add("constantReportingInterval");
        }
        keys.add("phoneManagedSettings");

        var persisted = [];
        var storageError = null;
        for (var index = 0; index < keys.size(); index++) {
            var key = keys[index] as String;
            persisted.add(key);
            storageError = persistPhoneSetting(key, nextValues.get(key));
            if (storageError != null) { break; }
        }
        if (storageError != null) {
            var rollbackFailed = false;
            for (var index = persisted.size() - 1; index >= 0; index--) {
                var key = persisted[index] as String;
                if (persistPhoneSetting(key, oldValues.get(key)) != null) { rollbackFailed = true; }
            }
            return "Could not save settings (" + storageError
                    + (rollbackFailed ? "); restoring previous values also failed." : "); previous values restored.");
        }

        var identityChanged = !callsign.equals(normalizedCallsign)
                || !myTeamColor.equals(nextTeam) || !myRole.equals(nextRole);
        callsign = normalizedCallsign;
        myTeamColor = nextTeam;
        myRoleCategory = nextRoleCategory;
        myRole = nextRole;
        dynamicReportingEnabled = nextDynamicReporting;
        constantReportingInterval = nextInterval;
        phoneManagedSettings = nextManaged;
        if (intervalValue instanceof Number) { lastPliSentTime = null; }
        if (identityChanged) { requestPositionForAction("identity"); sendPliNow(); }
        else if (intervalValue instanceof Number) { sendPliIfDue(); }
        return null;
    }

    function persistPhoneSetting(key as String, value) as String? {
        try {
            Application.Storage.setValue(key, value);
            return null;
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            return "storage full";
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            return "storage unavailable";
        }
    }

    function normalizeCallsign(value as String) as String {
        var normalized = value;
        while (normalized.length() > 0 && isCallsignWhitespace(normalized.substring(0, 1))) {
            normalized = normalized.substring(1, normalized.length());
        }
        while (normalized.length() > 0 && isCallsignWhitespace(normalized.substring(normalized.length() - 1, normalized.length()))) {
            normalized = normalized.substring(0, normalized.length() - 1);
        }
        return normalized;
    }

    function phoneRoleCategory(role as String) as String? {
        if (isValidMyRole("MIL", role)) { return "MIL"; }
        if (isValidMyRole("LEO", role)) { return "LEO"; }
        return null;
    }

    function buildWatchSettings() as Dictionary {
        return {
            "callsign" => callsign,
            "team" => myTeamColor,
            "role" => myRole,
            "roleCategory" => myRoleCategory,
            "reportIntSecs" => getReportingInterval(:constant),
            "dynamicReporting" => dynamicReportingEnabled,
            "stationaryIntSecs" => stationaryReportingInterval,
            "onFootIntSecs" => onFootReportingInterval,
            "vehicleIntSecs" => vehicleReportingInterval,
            "alertIntSecs" => whileAlertingReportingInterval,
            "alertActive" => takClient.isAlerting(),
            "phoneManagedSettings" => phoneManagedSettings
        };
    }

    function buildUserProfile() as Dictionary {
        var heightCm = Math.round((height as Number).toFloat() * 2.54);
        var weightKg = Math.round((weight as Number).toFloat() * 0.45359237 * 10.0) / 10.0;
        return {
            "birthYear" => birthYear,
            "heightCM" => heightCm,
            "weightKG" => weightKg,
            "sex" => sex.equals("Not Set") ? null : sex,
            "bloodType" => bloodType.equals("Unknown") ? null : bloodType
        };
    }

    function isBatdokCotEnabled() as Boolean {
        return batdokCotEnabled;
    }

    function isSelfStatusPhysioEnabled() as Boolean {
        return physiologicalMonitoringEnabled && batdokCotEnabled;
    }

    function setBatdokCotEnabled(enabled as Boolean) as Void {
        batdokCotEnabled = enabled;
        Application.Storage.setValue("batdokCotEnabled", enabled);
        takClient.selfStatus.clearPhysio();
        lastPliSentTime = null;
        sendPliIfDue();
    }

    function setPhysiologicalMonitoringEnabled(enabled as Boolean) as Void {
        physiologicalMonitoringEnabled = enabled;
        Diagnostics.record(enabled ? Diagnostics.MONITORING_ON : Diagnostics.MONITORING_OFF);
        Application.Storage.setValue("physiologicalMonitoringEnabled", enabled);
        lastHeartRateSampleTime = null;
        takClient.selfStatus.clearPhysio();
        resetPhysiologicalAlerts();
        applyPhysiologicalMonitoring();
        lastPliSentTime = null;
        sendPliIfDue();
        WatchUi.requestUpdate();
    }

    function applyPhysiologicalMonitoring() as Void {
        Sensor.setEnabledSensors(physiologicalMonitoringEnabled ? [Sensor.SENSOR_HEARTRATE] : []);
    }

    function getMyRoleCategory() as String {
        return myRoleCategory;
    }

    function getMyRole() as String {
        return myRole;
    }

    function getMyRoleLabel() as String {
        return myRoleCategory + " - " + myRole;
    }

    function setMyRole(category as String, role as String) as Void {
        if (!isValidMyRole(category, role)) {
            return;
        }
        if (myRoleCategory.equals(category) && myRole.equals(role)) {
            return;
        }
        myRoleCategory = category;
        myRole = role;
        Application.Storage.setValue("myRoleCategory", myRoleCategory);
        Application.Storage.setValue("myRole", myRole);
        requestPositionForAction("identity");
        sendPliNow();
    }

    function isValidMyRole(category as String, role as String) as Boolean {
        if (category.equals("MIL")) {
            return role.equals("Forward Observer") || role.equals("HQ") || role.equals("K9") || role.equals("Medic")
                || role.equals("RTO") || role.equals("Sniper") || role.equals("Team Lead") || role.equals("Team Member");
        } else if (category.equals("LEO")) {
            return role.equals("Armed Surveillance") || role.equals("Assistant Team Leader") || role.equals("Aviation")
                || role.equals("Bomb Tech") || role.equals("Command Post") || role.equals("Critical Response")
                || role.equals("Hazards") || role.equals("Negotiator") || role.equals("Surveillance")
                || role.equals("Tactical Communicator") || role.equals("TOC");
        }
        return false;
    }

    function getSitxClient() as SitxClient {
        return sitxClient;
    }

    // Returns true when eight taps within 1.5 seconds toggle developer mode.
    function registerVersionTap() as Boolean {
        var now = System.getTimer();
        if (lastVersionTapTime != null && now - lastVersionTapTime > 1500) {
            versionTapCount = 0;
        }
        lastVersionTapTime = now;
        versionTapCount += 1;
        if (versionTapCount < 8) {
            return false;
        }
        versionTapCount = 0;
        lastVersionTapTime = null;
        var enabled = !devModeEnabled;
        try {
            Application.Storage.setValue("devModeEnabled", enabled);
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("Developer mode preference storage full");
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("Developer mode preference storage unavailable");
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        }
        devModeEnabled = enabled;
        return true;
    }

    function resetVersionTapCount() as Void {
        versionTapCount = 0;
        lastVersionTapTime = null;
    }

    function isDevModeEnabled() as Boolean {
        return devModeEnabled;
    }

    function setLocationServices(enabled as Boolean) as Void {
        locationServices = enabled;
        Diagnostics.record(enabled ? Diagnostics.LOCATION_ON : Diagnostics.LOCATION_OFF);
        if (!enabled) {
            locationRefreshPending = false;
            reportingSpeed.clear();
            reportingSpeed.stopPliTimer();
        }
        Application.Storage.setValue("locationServices", enabled);
        applyLocationServices();
    }

    function isLocationServicesEnabled() as Boolean {
        return locationServices;
    }


    function text(resourceId as ResourceId) as String {
        return WatchUi.loadResource(resourceId) as String;
    }

    function alertTypeLabel(alertType as String) as String {
        if (alertType.equals("911 Alert")) { return text(Rez.Strings.TextAlert911); }
        else if (alertType.equals("Gate Runner")) { return text(Rez.Strings.TextGateRunner); }
        else if (alertType.equals("Geofence Breached")) { return text(Rez.Strings.TextGeofenceBreached); }
        else if (alertType.equals("Gunshot")) { return text(Rez.Strings.TextGunshot); }
        else if (alertType.equals("In Contact")) { return text(Rez.Strings.TextInContact); }
        else if (alertType.equals("Injury")) { return text(Rez.Strings.TextInjury); }
        else if (alertType.equals("Ring The Bell")) { return text(Rez.Strings.TextRingTheBell); }
        else if (alertType.equals("UAS")) { return text(Rez.Strings.TextUas); }
        else if (alertType.equals("Vehicle")) { return text(Rez.Strings.TextVehicle); }
        return alertType;
    }

    function getDistanceUnitPreference() as String {
        return distanceUnitPreference;
    }

    function getEffectiveDistanceUnits() as String {
        return companionDistanceUnitPreference == null
            ? distanceUnitPreference : companionDistanceUnitPreference as String;
    }

    function distanceUnitsSummary() as String {
        return getEffectiveDistanceUnits() + (companionDistanceUnitPreference == null ? "" : " (Phone)");
    }

    function setDistanceUnitPreference(units as String) as Boolean {
        if (!units.equals("Metric") && !units.equals("Imperial")) { return false; }
        try {
            Application.Storage.setValue("distanceUnitPreference", units);
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK display preference storage full: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK display preference storage unavailable: " + error.getErrorMessage());
            WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
            return false;
        }
        distanceUnitPreference = units;
        WatchUi.requestUpdate();
        return true;
    }

    function setCompanionDistanceUnitPreference(units as String?) as Void {
        if (units == null) {
            companionDistanceUnitPreference = null;
        } else if (units.equals("Metric") || units.equals("Imperial")) {
            companionDistanceUnitPreference = units;
        }
        WatchUi.requestUpdate();
    }

    function formatDistance(meters, precision as Number) as String {
        return formatDistanceInUnits(meters, getEffectiveDistanceUnits(), precision);
    }

    function getCustomManualAlerts() as Array<String> {
        return customManualAlerts.slice(0, customManualAlerts.size());
    }

    function loadCustomManualAlerts() as Void {
        var stored = Application.Storage.getValue("customManualAlerts");
        var loaded = [];
        if (stored instanceof Array) {
            for (var index = 0; index < (stored as Array).size(); index++) {
                var candidate = (stored as Array)[index];
                if (!(candidate instanceof String)) { continue; }
                loaded.add(candidate as String);
            }
        }
        customManualAlerts = loaded;
    }

    function addCustomManualAlert(value as String) as String? {
        var normalized = normalizeCustomManualAlert(value);
        if (normalized == null) { return "Use 1-60 characters; no control characters"; }
        if (isBuiltInManualAlert(normalized as String)) { return "Alert already saved"; }
        for (var index = 0; index < customManualAlerts.size(); index++) {
            var existing = normalizeCustomManualAlert(customManualAlerts[index]);
            if (manualAlertLabelsEqual(existing == null ? customManualAlerts[index] : existing, normalized as String)) {
                return "Alert already saved";
            }
        }
        if (customManualAlerts.size() >= MANUAL_ALERT_MAX_SAVED) { return "20 saved alerts maximum; delete one first"; }
        var updated = getCustomManualAlerts();
        updated.add(normalized as String);
        if (!saveCustomManualAlerts(updated)) { return text(Rez.Strings.OfflineStorageFailed); }
        customManualAlerts = updated;
        return null;
    }

    function getCustomChatQuickReplies() as Array<String> {
        return customChatQuickReplies.slice(0, customChatQuickReplies.size());
    }

    function loadCustomChatQuickReplies() as Void {
        var stored = Application.Storage.getValue("customChatQuickReplies");
        var loaded = [];
        if (stored instanceof Array) {
            for (var index = 0; index < (stored as Array).size(); index++) {
                var candidate = (stored as Array)[index];
                if (!(candidate instanceof String)) { continue; }
                var normalized = normalizeSingleLineValue(candidate as String, CHAT_QUICK_REPLY_MAX_LENGTH);
                if (normalized == null || isBuiltInChatQuickReply(normalized as String)) { continue; }
                var duplicate = false;
                for (var existing = 0; existing < loaded.size(); existing++) {
                    if (loaded[existing].toLower().equals((normalized as String).toLower())) {
                        duplicate = true;
                        break;
                    }
                }
                if (!duplicate) { loaded.add(normalized as String); }
            }
        }
        customChatQuickReplies = loaded;
    }

    function addCustomChatQuickReply(value as String) as String? {
        var normalized = normalizeSingleLineValue(value, CHAT_QUICK_REPLY_MAX_LENGTH);
        if (normalized == null) { return "Use 1-128 characters without line breaks"; }
        if (isBuiltInChatQuickReply(normalized as String)) { return "Quick reply already saved"; }
        for (var index = 0; index < customChatQuickReplies.size(); index++) {
            if (customChatQuickReplies[index].toLower().equals((normalized as String).toLower())) {
                return "Quick reply already saved";
            }
        }
        var updated = getCustomChatQuickReplies();
        updated.add(normalized as String);
        if (!saveCustomChatQuickReplies(updated)) { return text(Rez.Strings.OfflineStorageFailed); }
        customChatQuickReplies = updated;
        return null;
    }

    function removeCustomChatQuickReply(value as String) as Boolean {
        var updated = [];
        var removed = false;
        for (var index = 0; index < customChatQuickReplies.size(); index++) {
            if (customChatQuickReplies[index].equals(value)) { removed = true; }
            else { updated.add(customChatQuickReplies[index]); }
        }
        if (!removed || !saveCustomChatQuickReplies(updated)) { return false; }
        customChatQuickReplies = updated;
        return true;
    }

    function saveCustomChatQuickReplies(replies as Array) as Boolean {
        try {
            Application.Storage.setValue("customChatQuickReplies", replies);
            return true;
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK custom chat quick reply storage full: " + error.getErrorMessage());
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK custom chat quick reply storage unavailable: " + error.getErrorMessage());
        }
        WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
        return false;
    }

    function removeCustomManualAlert(value as String) as Boolean {
        var updated = [];
        var removed = false;
        for (var index = 0; index < customManualAlerts.size(); index++) {
            if (customManualAlerts[index].equals(value)) { removed = true; }
            else { updated.add(customManualAlerts[index]); }
        }
        if (!removed || !saveCustomManualAlerts(updated)) { return false; }
        customManualAlerts = updated;
        return true;
    }

    function saveCustomManualAlerts(alerts as Array<String>) as Boolean {
        try {
            Application.Storage.setValue("customManualAlerts", alerts);
            return true;
        } catch (error instanceof Lang.StorageFullException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK custom alert storage full: " + error.getErrorMessage());
        } catch (error instanceof Application.ObjectStoreAccessException) {
            Diagnostics.record(Diagnostics.STORAGE_ERROR);
            System.println("TAK custom alert storage unavailable: " + error.getErrorMessage());
        }
        WatchUi.showToast(text(Rez.Strings.OfflineStorageFailed), null);
        return false;
    }

    function loadAlertSettings() as Void {
        callsign = storedString("callsign", callsign);
        var storedDistanceUnits = Application.Storage.getValue("distanceUnitPreference");
        distanceUnitPreference = storedDistanceUnits instanceof String
                && (storedDistanceUnits as String).equals("Imperial") ? "Imperial" : "Metric";
        loadCustomManualAlerts();
        loadCustomChatQuickReplies();
        loadDashboardMetric();
        loadMoppLevel();
        myTeamColor = storedString("myTeamColor", myTeamColor);
        if (!isSupportedTeamColor(myTeamColor)) {
            myTeamColor = "Blue";
        }
        dynamicReportingEnabled = storedBoolean("dynamicReportingEnabled", dynamicReportingEnabled);
        stationaryReportingInterval = storedNumber("stationaryReportingInterval", stationaryReportingInterval);
        onFootReportingInterval = storedNumber("onFootReportingInterval", onFootReportingInterval);
        vehicleReportingInterval = storedNumber("vehicleReportingInterval", vehicleReportingInterval);
        whileAlertingReportingInterval = storedNumber("whileAlertingReportingInterval", whileAlertingReportingInterval);
        constantReportingInterval = storedNumber("constantReportingInterval", constantReportingInterval);
        saveBatteryOnWifiMode = storedString("saveBatteryOnWifiMode", saveBatteryOnWifiMode);
        knownWifiNetworks = storedStringArray("knownWifiNetworks");
        selectedWifiNetworks = storedStringArray("selectedWifiNetworks");
        physiologicalMonitoringEnabled = storedBoolean("physiologicalMonitoringEnabled", physiologicalMonitoringEnabled);
        batdokCotEnabled = storedBoolean("batdokCotEnabled", batdokCotEnabled);
        networkPreferencesLocked = storedBoolean("networkPreferencesLocked", networkPreferencesLocked);
        phoneManagedSettings = storedBoolean("phoneManagedSettings", phoneManagedSettings);
        myRoleCategory = storedString("myRoleCategory", myRoleCategory);
        myRole = storedString("myRole", myRole);
        if (!isValidMyRole(myRoleCategory, myRole)) {
            myRoleCategory = "MIL";
            myRole = "Team Member";
        }
        var storedValue = Application.Storage.getValue("physiologicalAlertsEnabled");
        if (storedValue != null) {
            physiologicalAlertsEnabled = storedValue as Boolean;
        }
        batteryAlertsEnabled = storedBoolean("batteryAlertsEnabled", batteryAlertsEnabled);
        immersionAlertsEnabled = storedBoolean("immersionAlertsEnabled", immersionAlertsEnabled);
        lowPressureAlertsEnabled = storedBoolean("lowPressureAlertsEnabled", lowPressureAlertsEnabled);
        highPressureAlertsEnabled = storedBoolean("highPressureAlertsEnabled", highPressureAlertsEnabled);
        lowPressureThreshold = storedNumber("lowPressureThreshold", lowPressureThreshold);
        highPressureThreshold = storedNumber("highPressureThreshold", highPressureThreshold);
        bloodhoundProximityVibrationEnabled = storedBoolean("bloodhoundProximityVibrationEnabled", bloodhoundProximityVibrationEnabled);
        bloodhoundProximityRadius = storedNumber("bloodhoundProximityRadius", bloodhoundProximityRadius);
        bloodhoundProximityIntensity = storedString("bloodhoundProximityIntensity", bloodhoundProximityIntensity);
        sensorManagerEnabled = storedBoolean("sensorManagerEnabled", sensorManagerEnabled);
        highRestingHeartRate = storedNumber("highRestingHeartRate", highRestingHeartRate);
        highRestingWarningLength = storedNumber("highRestingWarningLength", highRestingWarningLength);
        highRestingAlertLength = storedNumber("highRestingAlertLength", highRestingAlertLength);
        lowRestingHeartRate = storedNumber("lowRestingHeartRate", lowRestingHeartRate);
        lowRestingWarningLength = storedNumber("lowRestingWarningLength", lowRestingWarningLength);
        lowRestingAlertLength = storedNumber("lowRestingAlertLength", lowRestingAlertLength);
        exertionWarningThreshold = storedNumber("exertionWarningThreshold", exertionWarningThreshold);
        exertionWarningLength = storedNumber("exertionWarningLength", exertionWarningLength);
        exertionAlertThreshold = storedNumber("exertionAlertThreshold", exertionAlertThreshold);
        exertionAlertLength = storedNumber("exertionAlertLength", exertionAlertLength);
        birthYear = storedNumber("birthYear", birthYear);
        height = storedNumber("height", height);
        weight = storedNumber("weight", weight);
        sex = storedString("sex", sex);
        bloodType = storedString("bloodType", bloodType);
        userType = storedString("userType", userType);
        var storedAllergies = Application.Storage.getValue("allergies");
        if (storedAllergies != null) {
            allergies = storedAllergies as Array;
        }
        uniformWaistSize = storedNumber("uniformWaistSize", uniformWaistSize);
        strideLength = storedNumber("strideLength", strideLength);
        uniformPantsLength = storedNumber("uniformPantsLength", uniformPantsLength);
        loadoutWeight = storedNumber("loadoutWeight", loadoutWeight);
        devModeEnabled = storedBoolean("devModeEnabled", devModeEnabled);
        ensureValidAlertRange();
        ensureValidUserMetrics();
    }

    function ensureValidAlertRange() as Void {
        if (lowPressureThreshold < 800) {
            lowPressureThreshold = 950;
        } else if (lowPressureThreshold > 1100) {
            lowPressureThreshold = 1100;
        }
        if (highPressureThreshold < 1000) {
            highPressureThreshold = 2000;
        } else if (highPressureThreshold > 3000) {
            highPressureThreshold = 3000;
        }
        if (highPressureThreshold < lowPressureThreshold) {
            highPressureThreshold = lowPressureThreshold + 25;
        }

        if (highRestingHeartRate < 80) {
            highRestingHeartRate = 120;
        } else if (highRestingHeartRate > 220) {
            highRestingHeartRate = 220;
        }
        if (lowRestingHeartRate < 25) {
            lowRestingHeartRate = 40;
        } else if (lowRestingHeartRate > 110) {
            lowRestingHeartRate = 110;
        }
        if (highRestingHeartRate <= lowRestingHeartRate) {
            highRestingHeartRate = lowRestingHeartRate + 20;
        }

        if (exertionWarningThreshold < 50) {
            exertionWarningThreshold = 80;
        } else if (exertionWarningThreshold > 100) {
            exertionWarningThreshold = 100;
        }
        if (exertionAlertThreshold < 50) {
            exertionAlertThreshold = 90;
        } else if (exertionAlertThreshold > 100) {
            exertionAlertThreshold = 100;
        }
        if (exertionAlertThreshold < exertionWarningThreshold) {
            exertionAlertThreshold = exertionWarningThreshold + 5;
            if (exertionAlertThreshold > 100) {
                exertionAlertThreshold = 100;
            }
        }
    }

    function ensureValidUserMetrics() as Void {
        if (birthYear < 1920 || birthYear > 2026) {
            birthYear = 1990;
        }
        if (height < 48 || height > 84) {
            height = 68;
        }
        if (weight < 80 || weight > 320) {
            weight = 155;
        }
        if (sex == null || sex.equals("")) {
            sex = "Not Set";
        }
        if (bloodType == null || bloodType.equals("")) {
            bloodType = "Unknown";
        }
        if (userType == null || userType.equals("")) {
            userType = "N/A";
        }
        if (allergies == null || allergies.size() == 0) {
            allergies = ["N/A"];
        }
        if (uniformWaistSize < 24 || uniformWaistSize > 60) {
            uniformWaistSize = 32;
        }
        if (strideLength < 20 || strideLength > 45) {
            strideLength = 30;
        }
        if (uniformPantsLength < 24 || uniformPantsLength > 60) {
            uniformPantsLength = 32;
        }
        if (loadoutWeight < 10 || loadoutWeight > 150) {
            loadoutWeight = 72;
        }
    }

    function storedNumber(key as String, fallback as Number) as Number {
        var storedValue = Application.Storage.getValue(key);
        return storedValue == null ? fallback : storedValue as Number;
    }

    function storedBoolean(key as String, fallback as Boolean) as Boolean {
        var storedValue = Application.Storage.getValue(key);
        return storedValue == null ? fallback : storedValue as Boolean;
    }

    function storedString(key as String, fallback as String) as String {
        var storedValue = Application.Storage.getValue(key);
        return storedValue == null ? fallback : storedValue as String;
    }

    function storedStringArray(key as String) as Array {
        var storedValue = Application.Storage.getValue(key);
        return storedValue == null ? [] : storedValue as Array;
    }

    function isPhysiologicalAlertsEnabled() as Boolean {
        return physiologicalAlertsEnabled;
    }

    function setPhysiologicalAlertsEnabled(enabled as Boolean) as Void {
        physiologicalAlertsEnabled = enabled;
        Application.Storage.setValue("physiologicalAlertsEnabled", enabled);
        if (!enabled) { resetPhysiologicalAlerts(); }
        WatchUi.requestUpdate();
    }

    function resetPhysiologicalAlerts() as Void {
        highRestingSince = null;
        lowRestingSince = null;
        exertionWarningSince = null;
        exertionAlertSince = null;
        highRestingWarningActive = false;
        highRestingAlertActive = false;
        lowRestingWarningActive = false;
        lowRestingAlertActive = false;
        exertionWarningActive = false;
        exertionAlertActive = false;
        takClient.clearAutomatedAlert("High resting heart rate");
        takClient.clearAutomatedAlert("Low resting heart rate");
        takClient.clearAutomatedAlert("High exertion");
    }

    function isBatteryAlertsEnabled() as Boolean {
        return batteryAlertsEnabled;
    }

    function setBatteryAlertsEnabled(enabled as Boolean) as Void {
        batteryAlertsEnabled = enabled;
        Application.Storage.setValue("batteryAlertsEnabled", enabled);
    }

    function isImmersionAlertsEnabled() as Boolean {
        return immersionAlertsEnabled;
    }

    function setImmersionAlertsEnabled(enabled as Boolean) as Void {
        immersionAlertsEnabled = enabled;
        Application.Storage.setValue("immersionAlertsEnabled", enabled);
    }

    function isLowPressureAlertsEnabled() as Boolean {
        return lowPressureAlertsEnabled;
    }

    function setLowPressureAlertsEnabled(enabled as Boolean) as Void {
        lowPressureAlertsEnabled = enabled;
        Application.Storage.setValue("lowPressureAlertsEnabled", enabled);
    }

    function isHighPressureAlertsEnabled() as Boolean {
        return highPressureAlertsEnabled;
    }

    function setHighPressureAlertsEnabled(enabled as Boolean) as Void {
        highPressureAlertsEnabled = enabled;
        Application.Storage.setValue("highPressureAlertsEnabled", enabled);
    }

    function isBloodhoundProximityVibrationEnabled() as Boolean {
        return bloodhoundProximityVibrationEnabled;
    }

    function setBloodhoundProximityVibrationEnabled(enabled as Boolean) as Void {
        bloodhoundProximityVibrationEnabled = enabled;
        Application.Storage.setValue("bloodhoundProximityVibrationEnabled", enabled);
    }

    function getBloodhoundProximityRadius() as Number {
        return bloodhoundProximityRadius;
    }

    function setBloodhoundProximityRadius(radius as Number) as Void {
        bloodhoundProximityRadius = radius;
        Application.Storage.setValue("bloodhoundProximityRadius", radius);
    }

    function getBloodhoundProximityIntensity() as String {
        return bloodhoundProximityIntensity;
    }

    function setBloodhoundProximityIntensity(intensity as String) as Void {
        bloodhoundProximityIntensity = intensity;
        Application.Storage.setValue("bloodhoundProximityIntensity", intensity);
    }

    function isSensorManagerEnabled() as Boolean {
        return sensorManagerEnabled;
    }

    function setSensorManagerEnabled(enabled as Boolean) as Void {
        sensorManagerEnabled = enabled;
        Application.Storage.setValue("sensorManagerEnabled", enabled);
    }

    function getAlertSetting(setting as Symbol) as Number {
        if (setting == :highThreshold) {
            return highRestingHeartRate;
        } else if (setting == :highWarning) {
            return highRestingWarningLength;
        } else if (setting == :highAlert) {
            return highRestingAlertLength;
        } else if (setting == :lowThreshold) {
            return lowRestingHeartRate;
        } else if (setting == :lowWarning) {
            return lowRestingWarningLength;
        } else if (setting == :lowAlert) {
            return lowRestingAlertLength;
        } else if (setting == :exertionWarningThreshold) {
            return exertionWarningThreshold;
        } else if (setting == :exertionWarningLength) {
            return exertionWarningLength;
        } else if (setting == :exertionAlertThreshold) {
            return exertionAlertThreshold;
        } else if (setting == :lowPressureThreshold) {
            return lowPressureThreshold;
        } else if (setting == :highPressureThreshold) {
            return highPressureThreshold;
        }
        return exertionAlertLength;
    }

    function setAlertSetting(setting as Symbol, value as Number) as Void {
        var key = "exertionAlertLength";
        if (setting == :highThreshold) {
            highRestingHeartRate = value;
            key = "highRestingHeartRate";
        } else if (setting == :highWarning) {
            highRestingWarningLength = value;
            key = "highRestingWarningLength";
        } else if (setting == :highAlert) {
            highRestingAlertLength = value;
            key = "highRestingAlertLength";
        } else if (setting == :lowThreshold) {
            lowRestingHeartRate = value;
            key = "lowRestingHeartRate";
        } else if (setting == :lowWarning) {
            lowRestingWarningLength = value;
            key = "lowRestingWarningLength";
        } else if (setting == :lowAlert) {
            lowRestingAlertLength = value;
            key = "lowRestingAlertLength";
        } else if (setting == :exertionWarningThreshold) {
            exertionWarningThreshold = value;
            key = "exertionWarningThreshold";
        } else if (setting == :exertionWarningLength) {
            exertionWarningLength = value;
            key = "exertionWarningLength";
        } else if (setting == :exertionAlertThreshold) {
            exertionAlertThreshold = value;
            key = "exertionAlertThreshold";
        } else if (setting == :lowPressureThreshold) {
            lowPressureThreshold = value;
            key = "lowPressureThreshold";
        } else if (setting == :highPressureThreshold) {
            highPressureThreshold = value;
            key = "highPressureThreshold";
        } else {
            exertionAlertLength = value;
        }
        Application.Storage.setValue(key, value);
    }

    function getUserMetric(setting as Symbol) {
        if (setting == :birthYear) {
            return birthYear;
        } else if (setting == :height) {
            return height;
        } else if (setting == :weight) {
            return weight;
        } else if (setting == :sex) {
            return sex;
        } else if (setting == :bloodType) {
            return bloodType;
        } else if (setting == :uniformWaistSize) {
            return uniformWaistSize;
        } else if (setting == :strideLength) {
            return strideLength;
        } else if (setting == :uniformPantsLength) {
            return uniformPantsLength;
        } else if (setting == :loadoutWeight) {
            return loadoutWeight;
        }
        return userType;
    }

    function setUserMetric(setting as Symbol, value) as Void {
        var key = "userType";
        if (setting == :birthYear) {
            birthYear = value as Number;
            key = "birthYear";
        } else if (setting == :height) {
            height = value as Number;
            key = "height";
        } else if (setting == :weight) {
            weight = value as Number;
            key = "weight";
        } else if (setting == :sex) {
            sex = value as String;
            key = "sex";
        } else if (setting == :bloodType) {
            bloodType = value as String;
            key = "bloodType";
        } else if (setting == :uniformWaistSize) {
            uniformWaistSize = value as Number;
            key = "uniformWaistSize";
        } else if (setting == :strideLength) {
            strideLength = value as Number;
            key = "strideLength";
        } else if (setting == :uniformPantsLength) {
            uniformPantsLength = value as Number;
            key = "uniformPantsLength";
        } else if (setting == :loadoutWeight) {
            loadoutWeight = value as Number;
            key = "loadoutWeight";
        } else {
            userType = value as String;
        }
        Application.Storage.setValue(key, value);
    }

    function isAllergySelected(allergy as String) as Boolean {
        for (var i = 0; i < allergies.size(); i++) {
            if (allergies[i].equals(allergy)) {
                return true;
            }
        }
        return false;
    }

    function toggleAllergy(allergy as String) as Void {
        if (allergy.equals("N/A")) {
            allergies = ["N/A"];
        } else if (isAllergySelected(allergy)) {
            removeAllergy(allergy);
            if (allergies.size() == 0) {
                allergies = ["N/A"];
            }
        } else {
            removeAllergy("N/A");
            allergies.add(allergy);
        }
        Application.Storage.setValue("allergies", allergies);
    }

    function removeAllergy(allergy as String) as Void {
        for (var i = allergies.size() - 1; i >= 0; i--) {
            if (allergies[i].equals(allergy)) {
                allergies.remove(i);
            }
        }
    }

    function allergiesLabel() as String {
        return allergies.size() == 1 && isAllergySelected("N/A") ? "N/A" : allergies.size().toString() + " selected";
    }

    function applyLocationServices() as Void {
        if (locationServices) {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        }
    }

    function onStart(params) {
        Diagnostics.record(Diagnostics.START);
        if (takClient != null) { takClient.resumeRelay(); }
    }

    function onStop(state) {
        reportingSpeed.stopPliTimer();
        if (takClient != null) {
            takClient.relayGeneration++;
            takClient.pointReplyAttempt++;
            takClient.stopRelayRuntime();
        }
        Diagnostics.record(Diagnostics.STOP);
        if (Diagnostics.journal.enabled) { Diagnostics.journal.persist(true, Time.now().value()); }
    }

    function onPosition(info as Toybox.Position.Info) as Void {
        if (!locationServices) {
            return;
        }
        takClient.updatePosition(info);
        var now = Time.now().value();
        Diagnostics.record(info.position != null
            && (info.accuracy == Position.QUALITY_GOOD || info.accuracy == Position.QUALITY_USABLE)
            ? Diagnostics.FIX_USABLE : Diagnostics.FIX_UNUSABLE);
        reportingSpeed.observe(self, info.speed, info.when == null ? null : info.when.value(),
            info.accuracy, info.position != null, now, locationServices);
        if (info.position != null) {
            lastGpsFixTime = now;
        }
        if (info.position != null && info.speed != null
                && reportingSpeed.valid(info.speed, now, now, locationServices)) {
            if (info.speed > 0.8) {
                lastGpsMovementTime = lastGpsFixTime;
            }
        }
        if (locationRefreshPending) {
            locationRefreshPending = false;
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
            if (info.position != null) {
                sendPliNow();
            } else {
                sendPliIfDue();
            }
        } else {
            sendPliIfDue();
        }
        if (view != null) {
            view.updatePosition(info);
        }
        WatchUi.requestUpdate();
    }

    function onSensor(info as Sensor.Info) as Void {
        sensorInfo = info;
        Diagnostics.record(isSelfStatusPhysioEnabled() && info.heartRate != null
            ? Diagnostics.SENSOR_PRESENT : Diagnostics.SENSOR_ABSENT);
        Diagnostics.journal.samplePower();
        takClient.selfStatus.sample(info.heartRate, isSelfStatusPhysioEnabled());
        var now = Time.now().value();
        sendPliIfDue();
        if (!physiologicalMonitoringEnabled) {
            evaluatePressureAlerts();
            evaluateImmersionAlerts();
            WatchUi.requestUpdate();
            return;
        }
        var activityInfo = ActivityMonitor.getInfo();
        if (activityInfo != null && activityInfo.steps != null) {
            if (lastStepCount != null && activityInfo.steps > lastStepCount) {
                lastStepTime = now;
            }
            lastStepCount = activityInfo.steps;
            lastStepSampleTime = now;
        }
        if (lastHeartRateSampleTime != null && now - lastHeartRateSampleTime > 60) {
            highRestingSince = null;
            lowRestingSince = null;
            exertionWarningSince = null;
            exertionAlertSince = null;
            takClient.clearAutomatedAlert("High resting heart rate");
            takClient.clearAutomatedAlert("Low resting heart rate");
            takClient.clearAutomatedAlert("High exertion");
        }
        lastHeartRateSampleTime = now;
        exertionPercent = calculateExertionPercent(info.heartRate);
        evaluateExertionAlerts();
        evaluateRestingHeartRateAlerts();
        evaluatePressureAlerts();
        evaluateImmersionAlerts();
        WatchUi.requestUpdate();
    }

    function isMoving() as Boolean {
        var now = Time.now().value();
        return (lastStepTime != null && now - lastStepTime <= 60)
            || (lastGpsMovementTime != null && lastGpsFixTime != null
                && now - lastGpsMovementTime <= 60 && now - lastGpsFixTime <= 60);
    }

    function sendPliIfDue() as Void {
        if (!takClient.isConnected()) {
            Diagnostics.record(Diagnostics.REPORT_OFFLINE);
            reportingSpeed.stopPliTimer();
            return;
        }
        var interval = getActiveReportingInterval();
        var now = Time.now().value();
        if (lastPliSentTime != null && now - lastPliSentTime < interval) {
            Diagnostics.record(Diagnostics.REPORT_WAIT);
            reportingSpeed.schedulePliFallback(interval, now, lastPliSentTime,
                locationServices, takClient.isConnected(), method(:sendPliIfDue));
            return;
        }
        sendPliNow();
    }

    function onRelayReady() as Void {
        if (!isLocationServicesEnabled() || !getTakClient().isConnected()) { return; }
        requestPositionForAction("pli");
        sendPliNow();
    }

    function sendPliNow() as Boolean {
        if (!takClient.isConnected()) { return false; }
        var now = Time.now().value();
        var interval = getActiveReportingInterval();
        var age = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year - birthYear;
        if (age < 0) { age = 0; }
        takClient.sendPli(interval, callsign, myRole, myTeamColor,
            pliHeartRateFromSample(getHeartRate(), lastHeartRateSampleTime, now,
                isSelfStatusPhysioEnabled()), age, batdokCotEnabled);
        Diagnostics.record(Diagnostics.REPORT_SENT);
        lastPliSentTime = now;
        lastActionPliSentTime = now;
        reportingSpeed.schedulePliFallback(interval, now, lastPliSentTime,
            locationServices, takClient.isConnected(), method(:sendPliIfDue));
        return true;
    }

    function pliHeartRateFromSample(value as Number?, sampledAt as Number?, now as Number,
            enabled as Boolean) as Number? {
        if (!enabled || value == null || value < 20 || value > 250 || sampledAt == null
                || now < sampledAt || now - sampledAt > 60) { return null; }
        return value;
    }

    function refreshPliForUserAction() as Void {
        requestPositionForAction("pli");
        var now = Time.now().value();
        if (!locationServices || !takClient.isConnected()) { return; }
        if (lastActionPliSentTime != null && now - lastActionPliSentTime < 10) { return; }
        sendPliNow();
    }

    function requestPositionForAction(action as String) as Void {
        if (!locationServices) { return; }
        takClient.requestLocation(action);
        if (!locationRefreshPending) {
            locationRefreshPending = true;
            Position.enableLocationEvents(Position.LOCATION_ONE_SHOT, method(:onPosition));
        }
    }

    function getActiveReportingInterval() as Number {
        return reportingSpeed.currentInterval(self, Time.now().value(), locationServices);
    }

    function hasMotionInfo() as Boolean {
        var now = Time.now().value();
        return (lastStepSampleTime != null && now - lastStepSampleTime <= 60)
            || (lastGpsFixTime != null && now - lastGpsFixTime <= 60);
    }

    function evaluateRestingHeartRateAlerts() as Void {
        if (!physiologicalAlertsEnabled || sensorInfo.heartRate == null || !hasMotionInfo() || isMoving()) {
            highRestingSince = null;
            lowRestingSince = null;
            highRestingWarningActive = false;
            lowRestingWarningActive = false;
            highRestingAlertActive = false;
            lowRestingAlertActive = false;
            takClient.clearAutomatedAlert("High resting heart rate");
            takClient.clearAutomatedAlert("Low resting heart rate");
            return;
        }
        var heartRate = sensorInfo.heartRate;
        var now = Time.now().value();
        if (heartRate >= highRestingHeartRate) {
            lowRestingSince = null;
            lowRestingWarningActive = false;
            lowRestingAlertActive = false;
            takClient.clearAutomatedAlert("Low resting heart rate");
            if (highRestingSince == null) {
                highRestingSince = now;
            }
            var highElapsed = now - highRestingSince;
            if (!highRestingWarningActive && highElapsed >= highRestingWarningLength * 60) {
                highRestingWarningActive = true;
                notifySensorAlert("High HR warning", highRestingWarningLength, 50);
            }
            if (highElapsed >= highRestingAlertLength * 60) {
                if (!highRestingAlertActive) {
                    highRestingAlertActive = true;
                    notifySensorAlert("High HR alert", highRestingAlertLength, 100);
                }
                takClient.sendAutomatedAlert("High resting heart rate", "High resting heart rate: " + heartRate.toString() + " bpm");
            }
        } else if (heartRate <= lowRestingHeartRate) {
            highRestingSince = null;
            highRestingWarningActive = false;
            highRestingAlertActive = false;
            takClient.clearAutomatedAlert("High resting heart rate");
            if (lowRestingSince == null) {
                lowRestingSince = now;
            }
            var lowElapsed = now - lowRestingSince;
            if (!lowRestingWarningActive && lowElapsed >= lowRestingWarningLength * 60) {
                lowRestingWarningActive = true;
                notifySensorAlert("Low HR warning", lowRestingWarningLength, 50);
            }
            if (lowElapsed >= lowRestingAlertLength * 60) {
                if (!lowRestingAlertActive) {
                    lowRestingAlertActive = true;
                    notifySensorAlert("Low HR alert", lowRestingAlertLength, 100);
                }
                takClient.sendAutomatedAlert("Low resting heart rate", "Low resting heart rate: " + heartRate.toString() + " bpm");
            }
        } else {
            highRestingSince = null;
            lowRestingSince = null;
            highRestingWarningActive = false;
            highRestingAlertActive = false;
            lowRestingWarningActive = false;
            lowRestingAlertActive = false;
            takClient.clearAutomatedAlert("High resting heart rate");
            takClient.clearAutomatedAlert("Low resting heart rate");
        }
    }

    function evaluatePressureAlerts() as Void {
        if (sensorInfo.pressure == null) {
            pressureSamples = [];
            lastPressureSampleTime = null;
            lowPressureSince = null;
            highPressureSince = null;
            lowPressureAlertActive = false;
            highPressureAlertActive = false;
            takClient.clearAutomatedAlert("Low atmospheric pressure");
            takClient.clearAutomatedAlert("High atmospheric pressure");
            return;
        }
        var now = Time.now().value();
        var pressureHpa = sensorInfo.pressure / 100;
        if (lastPressureSampleTime != null && now - lastPressureSampleTime > 30) {
            pressureSamples = [];
            lowPressureSince = null;
            highPressureSince = null;
            lowPressureAlertActive = false;
            highPressureAlertActive = false;
            takClient.clearAutomatedAlert("Low atmospheric pressure");
            takClient.clearAutomatedAlert("High atmospheric pressure");
        }
        if (lastPressureSampleTime == null || now != lastPressureSampleTime) {
            pressureSamples.add(pressureHpa);
            if (pressureSamples.size() > 5) {
                pressureSamples.remove(pressureSamples[0]);
            }
            lastPressureSampleTime = now;
        }
        if (pressureSamples.size() < 5) {
            return;
        }
        var meanPressure = 0.0;
        for (var index = 0; index < pressureSamples.size(); index++) {
            meanPressure += pressureSamples[index];
        }
        meanPressure /= pressureSamples.size();
        if (lowPressureAlertsEnabled && meanPressure <= lowPressureThreshold) {
            highPressureSince = null;
            highPressureAlertActive = false;
            takClient.clearAutomatedAlert("High atmospheric pressure");
            if (lowPressureSince == null) {
                lowPressureSince = now;
            }
            if (!lowPressureAlertActive) {
                lowPressureAlertActive = true;
                notifySensorAlert("Low pressure warning", 1, 50);
            }
            if (now - lowPressureSince >= 10) {
                queueTakAlert("Low atmospheric pressure", meanPressure);
            }
        } else if (highPressureAlertsEnabled && meanPressure >= highPressureThreshold) {
            lowPressureSince = null;
            lowPressureAlertActive = false;
            takClient.clearAutomatedAlert("Low atmospheric pressure");
            if (highPressureSince == null) {
                highPressureSince = now;
            }
            if (!highPressureAlertActive) {
                highPressureAlertActive = true;
                notifySensorAlert("High pressure warning", 1, 50);
            }
            if (now - highPressureSince >= 10) {
                queueTakAlert("High atmospheric pressure", meanPressure);
            }
        } else {
            lowPressureSince = null;
            highPressureSince = null;
            lowPressureAlertActive = false;
            highPressureAlertActive = false;
            takClient.clearAutomatedAlert("Low atmospheric pressure");
            takClient.clearAutomatedAlert("High atmospheric pressure");
        }
    }

    function evaluateImmersionAlerts() as Void {
        if (!immersionAlertsEnabled || sensorInfo.pressure == null) {
            immersionBaseline = null;
            immersionSamples = 0;
            immersionSince = null;
            lastImmersionSampleTime = null;
            takClient.clearAutomatedAlert("CAT_IMMERSION_ALERT");
            return;
        }
        var now = Time.now().value();
        if (lastImmersionSampleTime != null && now == lastImmersionSampleTime) {
            return;
        }
        if (lastImmersionSampleTime != null && now - lastImmersionSampleTime > 30) {
            immersionBaseline = null;
            immersionSamples = 0;
            immersionSince = null;
            takClient.clearAutomatedAlert("CAT_IMMERSION_ALERT");
        }
        lastImmersionSampleTime = now;
        var pressureHpa = sensorInfo.pressure / 100;
        if (immersionBaseline == null) {
            immersionBaseline = pressureHpa;
            immersionSamples = 1;
            return;
        }
        if (immersionSamples < 10) {
            immersionBaseline = (immersionBaseline * immersionSamples + pressureHpa) / (immersionSamples + 1);
            immersionSamples += 1;
            return;
        }
        var rise = pressureHpa - immersionBaseline;
        if (rise >= 5) {
            if (immersionSince == null) {
                immersionSince = now;
            }
            if (now - immersionSince >= 60) {
                takClient.sendAutomatedAlert("CAT_IMMERSION_ALERT", "Probable sustained immersion: pressure rose " + rise.format("%.1f") + " hPa");
            }
        } else if (rise < 2) {
            immersionSince = null;
            takClient.clearAutomatedAlert("CAT_IMMERSION_ALERT");
            immersionBaseline = (immersionBaseline * 9 + pressureHpa) / 10;
        }
    }

    function notifySensorAlert(label as String, durationMinutes as Number, intensity as Number) as Void {
        var durationMilliseconds = durationMinutes * 1000;
        if (durationMilliseconds < 250) {
            durationMilliseconds = 250;
        } else if (durationMilliseconds > 10000) {
            durationMilliseconds = 10000;
        }
        Attention.vibrate([new Attention.VibeProfile(intensity, durationMilliseconds)]);
        WatchUi.showToast(label, null);
    }

    function queueTakAlert(label as String, value as Number or Float) as Void {
        takClient.sendAutomatedAlert(label, label + ": " + value.toString() + " hPa");
    }

    function evaluateExertionAlerts() as Void {
        if (!physiologicalAlertsEnabled || sensorInfo.heartRate == null || !isMoving()) {
            exertionWarningSince = null;
            exertionAlertSince = null;
            exertionWarningActive = false;
            exertionAlertActive = false;
            takClient.clearAutomatedAlert("High exertion");
            return;
        }
        var now = Time.now().value();
        if (exertionPercent >= exertionWarningThreshold && exertionWarningSince == null) {
            exertionWarningSince = now;
        }
        if (exertionPercent >= exertionAlertThreshold) {
            if (exertionAlertSince == null) {
                exertionAlertSince = now;
            }
            if (!exertionWarningActive && now - exertionWarningSince >= exertionWarningLength) {
                exertionWarningActive = true;
                notifyExertion("Exertion warning", exertionWarningLength, 50);
            }
            if (now - exertionAlertSince >= exertionAlertLength) {
                if (!exertionAlertActive) {
                    exertionAlertActive = true;
                    notifyExertion("Exertion alert", exertionAlertLength, 100);
                }
                takClient.sendAutomatedAlert("High exertion", "High exertion: " + exertionPercent.toNumber().toString() + "%");
            }
        } else if (exertionPercent >= exertionWarningThreshold) {
            exertionAlertSince = null;
            exertionAlertActive = false;
            takClient.clearAutomatedAlert("High exertion");
            if (!exertionWarningActive && now - exertionWarningSince >= exertionWarningLength) {
                exertionWarningActive = true;
                notifyExertion("Exertion warning", exertionWarningLength, 50);
            }
        } else {
            exertionWarningSince = null;
            exertionAlertSince = null;
            exertionWarningActive = false;
            exertionAlertActive = false;
            takClient.clearAutomatedAlert("High exertion");
        }
    }

    function notifyExertion(label as String, durationSeconds as Number, intensity as Number) as Void {
        var durationMilliseconds = durationSeconds * 1000;
        if (durationMilliseconds < 250) {
            durationMilliseconds = 250;
        } else if (durationMilliseconds > 10000) {
            durationMilliseconds = 10000;
        }
        Attention.vibrate([new Attention.VibeProfile(intensity, durationMilliseconds)]);
        WatchUi.showToast(label + " (" + exertionPercent.toNumber().toString() + "%)", null);
    }

    function calculateExertionPercent(heartRate) as Number {
        if (heartRate == null) {
            return 0;
        }
        var currentYear = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year;
        var age = currentYear - birthYear;
        if (age < 0) {
            age = 0;
        }
        var predictedMaxHeartRate = 208 - (0.7 * age);
        return (heartRate / predictedMaxHeartRate) * 100;
    }

    function getExertionPercent() as Number {
        return exertionPercent;
    }

    function isExertionAvailable() as Boolean {
        return physiologicalMonitoringEnabled && sensorInfo != null && sensorInfo.heartRate != null;
    }

    function getPhysiologicalDashboardSeverity() as Number {
        if (!physiologicalMonitoringEnabled || !physiologicalAlertsEnabled) { return 0; }
        if (highRestingAlertActive || lowRestingAlertActive || exertionAlertActive) { return 2; }
        if (highRestingWarningActive || lowRestingWarningActive || exertionWarningActive) { return 1; }
        if (sensorInfo == null || sensorInfo.heartRate == null) { return 0; }
        if (isMoving()) {
            if (exertionPercent >= exertionAlertThreshold) { return 2; }
            if (exertionPercent >= exertionWarningThreshold) { return 1; }
        } else if (sensorInfo.heartRate >= highRestingHeartRate || sensorInfo.heartRate <= lowRestingHeartRate) {
            return 1;
        }
        return 0;
    }

    function getHeartRate() as Number? {
        return !physiologicalMonitoringEnabled || sensorInfo == null ? null : sensorInfo.heartRate;
    }

    function getSensorInfo() as Sensor.Info? {
        return sensorInfo;
    }

    function onIncomingCot(uid, latitude, longitude, type, callSign, team, role, metadata as Dictionary) as Void {
        getMapView().updateIncomingCot(uid, latitude, longitude, type, callSign, team, role, metadata);
    }

    function onIncomingCotSourceRemoved(source as String) as Void {
        getMapView().removeIncomingAlertSource(source);
        if (source.equals("phone-relay")) {
            getMapView().receiveRoute("routes_reset", {"routeVersion" => 1});
        }
    }

    function onIncomingUserLifecycle(action as String, payload as Dictionary) as Void {
        getMapView().applyPhoneUserLifecycle(action, payload);
    }

    function onIncomingRoute(kind as String, payload as Dictionary) as Void {
        getMapView().receiveRoute(kind, payload);
    }
    function onIncomingChat(message as Dictionary) as Void {
        if (!chats.receive(message)) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.ChatInvalidDestination), null);
            return;
        }
        if (chatRoomsMenu != null) { chatRoomsMenu.refresh(); }
        if (chatConversationMenu != null) { chatConversationMenu.refresh(); }
    }

    function sendConversationChat(room as Dictionary, text as String) as Boolean {
        var payload = chats.payload(room, text, callsign);
        if (payload == null) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.ChatInvalidDestination), null);
            return false;
        }
        refreshPliForUserAction();
        return takClient.queueRelay("chat", payload, null);
    }

    function sendChatReply(replyTo as String, text as String) as Void {
        refreshPliForUserAction();
        takClient.sendChatReply(replyTo, text);
    }

    function sendChatMessage(text as String) as Void {
        refreshPliForUserAction();
        takClient.sendChatMessage(text, callsign);
    }

    function getMapView() as StandaloneMapView {
        if (view == null) {
            view = new StandaloneMapView();
            view.setTakClient(takClient);
        }
        view.setApplication(self);
        return view;
    }

    function getTakClient() as TakClient {
        return takClient;
    }

    function getInitialView() {
        return [buildMainMenu(self), new MainMenuDelegate(self)];
    }
}
