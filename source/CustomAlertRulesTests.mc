import Toybox.Application;
import Toybox.Lang;
import Toybox.Test;

(:test)
function customAlertRulesCountNormalizeAndRejectControls(logger) as Boolean {
    var sixty = "";
    for (var i = 0; i < 60; i++) { sixty += "A"; }
    Test.assertEqual(normalizeCustomManualAlert(sixty), sixty);
    Test.assert(normalizeCustomManualAlert(sixty + "A") == null);
    Test.assert(normalizeCustomManualAlert("") == null);
    Test.assertEqual(normalizeCustomManualAlert("  Aid   Needed\u00a0 Now  "), "Aid Needed Now");
    Test.assert(normalizeCustomManualAlert("\u0000") == null);
    var controls = ["\n", "\r", "\t", "\u0001", "\u001f", "\u007f", "\u0085", "\u009f"];
    for (var i = 0; i < controls.size(); i++) {
        Test.assert(normalizeCustomManualAlert(controls[i] + "Aid") == null);
        Test.assert(normalizeCustomManualAlert("Aid" + controls[i]) == null);
    }
    var nonBmp = "";
    for (var i = 0; i < 30; i++) { nonBmp += "🚀"; }
    Test.assertEqual(normalizeCustomManualAlert(nonBmp), nonBmp);
    Test.assert(normalizeCustomManualAlert(nonBmp + "A") == null);
    Test.assert(manualAlertLabelsEqual("Alert", "ALERT"));
    Test.assert(manualAlertLabelsEqual("I", "\u0131"));
    Test.assert(!manualAlertLabelsEqual("\u00df", "SS"));
    return true;
}

(:test)
function customAlertRulesLimitOnlyNewInputAndPreserveLegacy(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var previous = Application.Storage.getValue("customManualAlerts");
    var old = "";
    for (var i = 0; i < 70; i++) { old += "L"; }
    var legacy = [old, "  Legacy  Spacing  ", "Line\nBreak", "Gunshot", "duplicate", "duplicate"];
    Application.Storage.setValue("customManualAlerts", legacy);
    app.loadCustomManualAlerts();
    var loaded = app.getCustomManualAlerts();
    Test.assertEqual(loaded.size(), legacy.size());
    for (var i = 0; i < legacy.size(); i++) { Test.assertEqual(loaded[i], legacy[i]); }
    Test.assert(app.addCustomManualAlert("legacy spacing") != null);
    Test.assert(app.addCustomManualAlert("gunshot") != null);
    Test.assert(app.removeCustomManualAlert(old));
    Test.assert(app.getCustomManualAlerts().indexOf("Line\nBreak") >= 0);
    Application.Storage.setValue("customManualAlerts", []);
    app.loadCustomManualAlerts();
    var alerting = app.getTakClient().isAlerting();
    var queueSize = app.getTakClient().pointReplies.replies.size();
    for (var i = 0; i < 20; i++) { Test.assert(app.addCustomManualAlert("Saved " + i) == null); }
    Test.assert(app.addCustomManualAlert("Twenty First") != null);
    app.loadCustomManualAlerts();
    Test.assertEqual(app.getCustomManualAlerts().size(), 20);
    Test.assertEqual(app.getTakClient().isAlerting(), alerting);
    Test.assertEqual(app.getTakClient().pointReplies.replies.size(), queueSize);
    Test.assert(app.removeCustomManualAlert("Saved 0"));
    Test.assert(app.addCustomManualAlert("Twenty First") == null);
    var oversized = app.getCustomManualAlerts();
    oversized.add("Legacy twenty first");
    Application.Storage.setValue("customManualAlerts", oversized);
    app.loadCustomManualAlerts();
    Test.assertEqual(app.getCustomManualAlerts().size(), 21);
    Test.assertEqual((Application.Storage.getValue("customManualAlerts") as Array).size(), 21);
    Test.assert(app.addCustomManualAlert("Still Full") != null);
    if (previous == null) { Application.Storage.deleteValue("customManualAlerts"); }
    else { Application.Storage.setValue("customManualAlerts", previous); }
    app.loadCustomManualAlerts();
    return true;
}

(:test)
function visualCbrnCustomCollisionRemainsRemovable(logger) as Boolean {
    var app = Application.getApp() as StandaloneApp;
    var previous = Application.Storage.getValue("customManualAlerts");
    var saved = "  visual  CBRN exposure  ";
    Application.Storage.setValue("customManualAlerts", [saved, "Other Alert"]);
    app.loadCustomManualAlerts();
    var alerting = app.getTakClient().isAlerting();
    var queueSize = app.getTakClient().pointReplies.replies.size();
    Test.assert(app.addCustomManualAlert("  VISUAL cbrn EXPOSURE ") != null);
    var menu = buildSosMenu(app);
    Test.assert(menu.findItemById(:visualCbrnExposure) >= 0);
    var customCount = 0;
    var deleteFound = false;
    for (var index = 0; menu.getItem(index) != null; index++) {
        var item = menu.getItem(index);
        if (item.getId() == :customAlert) { customCount++; }
        if (item.getId() instanceof Dictionary) {
            var label = (item.getId() as Dictionary).get("deleteAlert");
            if (label instanceof String && (label as String).equals(saved)) { deleteFound = true; }
        }
    }
    Test.assertEqual(customCount, 1);
    Test.assert(deleteFound);
    Test.assertEqual((Application.Storage.getValue("customManualAlerts") as Array)[0], saved);
    Test.assert(app.removeCustomManualAlert(saved));
    Test.assertEqual(app.getCustomManualAlerts().size(), 1);
    Test.assertEqual(app.getTakClient().isAlerting(), alerting);
    Test.assertEqual(app.getTakClient().pointReplies.replies.size(), queueSize);
    if (previous == null) { Application.Storage.deleteValue("customManualAlerts"); }
    else { Application.Storage.setValue("customManualAlerts", previous); }
    app.loadCustomManualAlerts();
    return true;
}
