import Toybox.Lang;
import Toybox.WatchUi;

// Builds the phone relay controls. ATAK owns identity and reporting.
(:extendedCode)
function buildTakServerMenu() as WatchUi.Menu2 {
    var menu = createMenu(WatchUi.loadResource(Rez.Strings.MenuTitleTakServer));
    addMenuEntry(menu, WatchUi.loadResource(Rez.Strings.LabelTakPlaceholder), null, :placeholderNotice);
    addMenuEntry(menu, connectActionLabel(), null, :toggleConnect);
    return menu;
}
(:extendedCode)
function connectActionLabel() as String {
    return WatchUi.loadResource(Rez.Strings.LabelConnect);
}
(:extendedCode)
class TakServerMenuDelegate extends WatchUi.Menu2InputDelegate {
    var app as StandaloneApp;
    var menu as WatchUi.Menu2;

    function initialize(application as StandaloneApp, takMenu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        app = application;
        menu = takMenu;
        updateStatusItem();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :toggleConnect) {
            toggleConnect();
        } else if (id == :placeholderNotice) {
            WatchUi.showToast(WatchUi.loadResource(Rez.Strings.LabelTakPlaceholder), null);
        }
    }

    function toggleConnect() as Void {
        if (app.isNetworkPreferencesLocked() || app.isPhoneManagedSettings()) {
            WatchUi.showToast(app.getTakClient().relayLabel("locked"), null);
            updateStatusItem();
            return;
        }
        var client = app.getTakClient();
        if (client.relayEnabled) {
            client.disconnect();
        } else {
            client.connect();
        }
        client.statusCallback = method(:onClientStatusChanged);
        updateStatusItem();
    }

    function onClientStatusChanged() as Void {
        updateStatusItem();
    }

    function updateStatusItem() as Void {
        var client = app.getTakClient();
        var item = menu.getItem(menu.findItemById(:toggleConnect));
        if (item == null) {
            return;
        }
        var label = client.relayEnabled ? WatchUi.loadResource(Rez.Strings.LabelDisconnect) : WatchUi.loadResource(Rez.Strings.LabelConnect);
        item.setLabel(label);
        item.setSubLabel(client.relayStateLabel());
        WatchUi.requestUpdate();
    }

    function getMenu() as WatchUi.Menu2 {
        return menu;
    }
}
