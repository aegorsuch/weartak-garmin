import Toybox.Lang;
import Toybox.WatchUi;

module UserStatus {

(:extendedCode)
function toolToggleLabel(enabled as Boolean) as String {
    return enabled ? "On" : "Off";
}

(:extendedCode)
function buildUserStatusMenu(app as StandaloneApp, kind as Symbol) as WatchUi.Menu2 {
    var status = app.selfStatus;
    var saved = kind == :ppe ? status.ppe : status.lace;
    var enabled = kind == :ppe ? status.ppeEnabled : status.laceEnabled;
    var menu = createMenu(kind == :ppe ? "MOPP" : "LACE");
    if (status.restoreFailed) {
        addMenuEntry(menu, "Storage error", "Status unavailable", :statusError);
        return menu;
    }
    addMenuEntry(menu, "Edit", saved == null ? "Not saved" : "Saved on watch", :editStatus);
    addToggleEntry(menu, "Share in phone PLI", enabled, :shareStatus);
    addMenuEntry(menu, "Clear saved status", null, :clearStatus);
    var client = app.getTakClient();
    addMenuEntry(menu, "Phone relay",
        client.isConnected() && client.selfStatus.supported ? "Delivery not confirmed" : "Unavailable", :statusInfo);
    return menu;
}

(:extendedCode)
class UserStatusMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var kind as Symbol;
    var statusMenu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, statusKind as Symbol, menu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        kind = statusKind;
        statusMenu = menu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :editStatus) {
            var editor = new UserStatusEditorDelegate(app, kind, item);
            WatchUi.pushView(editor.build(), editor, WatchUi.SLIDE_LEFT);
        } else if (id == :shareStatus) {
            var status = app.selfStatus;
            var enabled = kind == :ppe ? status.ppeEnabled : status.laceEnabled;
            if (!status.setEnabled(kind, !enabled)) {
                WatchUi.showToast("Save status first or check storage", null);
            } else {
                item.setSubLabel(toolToggleLabel(!enabled));
            }
        } else if (id == :clearStatus) {
            var menu = createMenu("Clear saved status?");
            addMenuEntry(menu, "Clear", null, :confirmClear);
            addMenuEntry(menu, "Cancel", null, :cancelClear);
            WatchUi.pushView(menu, new UserStatusClearDelegate(app, kind, statusMenu), WatchUi.SLIDE_UP);
        }
    }
}

(:extendedCode)
class UserStatusClearDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var kind as Symbol;
    var statusMenu as WatchUi.Menu2;
    function initialize(application as StandaloneApp, statusKind as Symbol, menu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        kind = statusKind;
        statusMenu = menu;
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :confirmClear) {
            if (!app.selfStatus.clear(kind)) {
                WatchUi.showToast("Could not clear status", null);
                return;
            }
            statusMenu.getItem(0).setSubLabel("Not saved");
            statusMenu.getItem(1).setSubLabel(toolToggleLabel(false));
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else if (item.getId() == :cancelClear) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
    }
}

(:extendedCode)
class UserStatusEditorDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var kind as Symbol;
    var draft as Dictionary;
    var selectedPpe as String? = null;
    var parent as WatchUi.MenuItem;

    function initialize(application as StandaloneApp, statusKind as Symbol, parentItem as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        app = application;
        kind = statusKind;
        parent = parentItem;
        draft = app.selfStatus.newLaceDraft();
        if (app.selfStatus.ppe != null) { selectedPpe = app.selfStatus.ppe.get("level"); }
    }

    function build() as WatchUi.Menu2 {
        var menu = createMenu(kind == :ppe ? "Edit MOPP" : "Edit LACE");
        if (kind == :ppe) {
            addMenuEntry(menu, "Posture", selectedPpe == null ? "Not selected" : selectedPpe, "ppe");
        } else {
            addMenuEntry(menu, "Liquid", statusLevelLabel(draft.get("liquid") as String), "liquid");
            addMenuEntry(menu, "Liquid needs", draft.get("liquidNeeds"), "liquidNeeds");
            addMenuEntry(menu, "Ammunition", statusLevelLabel(draft.get("ammo") as String), "ammo");
            addMenuEntry(menu, "Ammo details", draft.get("ammoDetails"), "ammoDetails");
            addMenuEntry(menu, "Casualty", statusLevelLabel(draft.get("casualty") as String), "casualty");
            addMenuEntry(menu, "Urgent WIA", statusCountLabel(draft.get("urgentWia") as Number), "urgentWia");
            addMenuEntry(menu, "Priority WIA", statusCountLabel(draft.get("priorityWia") as Number), "priorityWia");
            addMenuEntry(menu, "Routine WIA", statusCountLabel(draft.get("routineWia") as Number), "routineWia");
            addMenuEntry(menu, "KIA", statusCountLabel(draft.get("kia") as Number), "kia");
            addMenuEntry(menu, "Equipment", statusLevelLabel(draft.get("equipment") as String), "equipment");
            addMenuEntry(menu, "Equipment notes", draft.get("equipmentNotes"), "equipmentNotes");
        }
        addMenuEntry(menu, "Save on watch", null, "save");
        return menu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var key = item.getId() as String;
        if (key.equals("save")) {
            var saved = kind == :ppe
                ? (selectedPpe != null && app.selfStatus.savePpe(selectedPpe as String))
                : app.selfStatus.saveLace(draft);
            if (!saved) {
                WatchUi.showToast("Complete fields or check storage", null);
                return;
            }
            parent.setSubLabel("Saved on watch");
            WatchUi.showToast("Saved on watch", null);
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
        } else if (key.equals("liquidNeeds") || key.equals("ammoDetails") || key.equals("equipmentNotes")) {
            WatchUi.pushView(new WatchUi.TextPicker(draft.get(key) as String),
                new UserStatusTextDelegate(self, key, item), WatchUi.SLIDE_UP);
        } else {
            var options = createMenu(item.getLabel() as String);
            if (key.equals("ppe")) {
                addProfileStringValues(options, ["None", "MOPP 0", "MOPP 1", "MOPP 2", "MOPP 3", "MOPP 4"]);
            } else if (key.equals("liquid") || key.equals("ammo") || key.equals("casualty") || key.equals("equipment")) {
                var levels = ["GREEN", "YELLOW", "RED", "BLACK"];
                for (var i = 0; i < levels.size(); i++) {
                    addMenuEntry(options, statusLevelLabel(levels[i]), null, levels[i]);
                }
            } else {
                addUserStatusCountGroups(options);
                WatchUi.pushView(options, new UserStatusCountGroupDelegate(self, key, item), WatchUi.SLIDE_LEFT);
                return;
            }
            WatchUi.pushView(options, new UserStatusValueDelegate(self, key, item), WatchUi.SLIDE_LEFT);
        }
    }
}

(:extendedCode)
function statusLevelLabel(level as String) as String {
    return level.equals("UNSET") ? "Not set" : level.equals("YELLOW") ? "AMBER" : level;
}

(:extendedCode)
function statusCountLabel(count as Number) as String {
    return count < 0 ? "Not set" : count.toString();
}

(:extendedCode)
function addUserStatusCountGroups(menu as WatchUi.Menu2) as Void {
    for (var first = 0; first <= 90; first += 10) {
        addMenuEntry(menu, first.toString() + "-" + (first + 9).toString(), null, first);
    }
}

(:extendedCode)
class UserStatusCountGroupDelegate extends WatchUi.Menu2InputDelegate {
    var editor as UserStatusEditorDelegate;
    var key as String;
    var parent as WatchUi.MenuItem;
    function initialize(owner as UserStatusEditorDelegate, field as String, item as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        editor = owner;
        key = field;
        parent = item;
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        var first = item.getId() as Number;
        var options = createMenu(parent.getLabel() as String);
        addProfileNumberValues(options, first, first + 9, 1);
        WatchUi.switchToView(options, new UserStatusValueDelegate(editor, key, parent), WatchUi.SLIDE_LEFT);
    }
}

(:extendedCode)
class UserStatusValueDelegate extends WatchUi.Menu2InputDelegate {
    var editor as UserStatusEditorDelegate;
    var key as String;
    var parent as WatchUi.MenuItem;
    function initialize(owner as UserStatusEditorDelegate, field as String, item as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        editor = owner;
        key = field;
        parent = item;
    }
    function onSelect(item as WatchUi.MenuItem) as Void {
        var value = item.getId();
        if (key.equals("ppe")) {
            editor.selectedPpe = value as String;
        } else {
            editor.draft.put(key, value);
        }
        parent.setSubLabel(value instanceof String ? statusLevelLabel(value) : value.toString());
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

(:extendedCode)
class UserStatusTextDelegate extends WatchUi.TextPickerDelegate {
    var editor as UserStatusEditorDelegate;
    var key as String;
    var parent as WatchUi.MenuItem;
    function initialize(owner as UserStatusEditorDelegate, field as String, item as WatchUi.MenuItem) {
        TextPickerDelegate.initialize();
        editor = owner;
        key = field;
        parent = item;
    }
    function onTextEntered(value as String, changed as Boolean) as Boolean {
        if (!editor.app.selfStatus.validNote(value)) {
            WatchUi.showToast("Invalid or too-long note", null);
            return false;
        }
        if (changed) {
            editor.draft.put(key, value);
            parent.setSubLabel(value);
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
    function onCancel() as Boolean { return true; }
}

}
