import Toybox.Lang;
import Toybox.WatchUi;

module RouteNavigation {

(:nativeMap)
function newPlatformMapDelegate(map, showMainMenuOnBack as Boolean, app as StandaloneApp) {
    return new StandaloneMapDelegate(map, showMainMenuOnBack, app);
}

(:nativeMap)
function platformMapAvailable() as Boolean { return true; }

(:nativeMap)
function phoneUserLimit() as Number { return PHONE_USER_RETAINED_LIMIT; }

(:nativeMap)
function platformPhoneRelayAvailable() as Boolean { return true; }

(:nativeMap)
function routePointLimit() as Number { return ROUTE_POINT_LIMIT; }
(:nativeMap)
function routeTotalPointLimit() as Number { return ROUTE_TOTAL_POINT_LIMIT; }

(:nativeMap)
function drawPhoneUserLimitWarning(dc, width as Number, height as Number, incomplete as Boolean) as Void {}

(:nativeMap)
class PlatformMapView extends WatchUi.MapView {
    function initialize() {
        WatchUi.MapView.initialize();
    }

    function onUpdate(dc) {
        WatchUi.MapView.onUpdate(dc);
    }

    function setPreviewMode() as Void {
        setMapMode(WatchUi.MAP_MODE_PREVIEW);
    }

    function newPlatformMarker(location) {
        return new WatchUi.MapMarker(location);
    }
}

}
