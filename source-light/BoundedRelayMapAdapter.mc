import Toybox.Lang;
import Toybox.System;

(:extendedCode)
class BoundedRelayMapAdapter {
    var map as StandaloneMapView;
    var watchUid as String;

    function initialize(target as StandaloneMapView, localWatchUid as String) {
        map = target;
        watchUid = localWatchUid;
    }

    function status(data as Dictionary) as Boolean {
        var deviceId = System.getDeviceSettings().uniqueIdentifier;
        var phoneUid = data.get("phoneUid");
        if (!(deviceId instanceof String) || !watchUid.equals(deviceId)
                || !(phoneUid instanceof String) || watchUid.equals(phoneUid)) { return false; }
        map.phoneUserExcludedUids = [watchUid, phoneUid];
        map.phoneUserIdentityReady = true;
        map.phoneUserSyncRequested = false;
        map.removeIncomingUserSource(watchUid, "phone-relay");
        map.removeIncomingUserSource(phoneUid, "phone-relay");
        map.markPhoneUserMapIncomplete();
        return true;
    }

    function entity(data as Dictionary) as Boolean {
        var uid = data.get("uid");
        var cotType = data.get("type");
        var stale = data.get("stale");
        if (!map.phoneUserIdentityReady || !(uid instanceof String) || !(cotType instanceof String)
                || data.get("isUser") != true || data.get("isDelete") == true
                || !isIncomingUser(cotType, data) || map.phoneUserExcludedUids.indexOf(uid) != -1
                || !(stale instanceof String) || map.userDeadlineExpired(stale)
                || !data.hasKey("lat") || !data.hasKey("lon")) { return false; }
        var marker = map.incomingDetails.get("cot-" + uid);
        if (marker instanceof Dictionary && marker.get("isUser") != true) { return false; }
        var sources = map.userSourceStates.get(uid);
        var previous = sources instanceof Dictionary ? sources.get("phone-relay") : null;
        var revision = incomingPointRevision(data);
        if (previous instanceof RouteNavigation.IncomingUserSource
                && map.compareIncomingRevision(revision, previous.revision) < 0) { return false; }
        if (previous == null && (map.phoneRelayUserCount() >= RouteNavigation.phoneUserLimit()
                || (sources == null && map.userSourceStates.size() >= RouteNavigation.phoneUserLimit())
                || (marker == null && map.incomingIds.size() >= RouteNavigation.phoneUserLimit()))) { return false; }
        var metadata = {"__source" => "phone-relay", "isUser" => true, "isPoint" => false, "stale" => stale};
        if (data.hasKey("time")) { metadata.put("time", data.get("time")); }
        var callSign = data.get("callSign");
        map.updateIncomingCot(uid, data.get("lat"), data.get("lon"), cotType,
            callSign instanceof String ? callSign : null, null, null, metadata);
        sources = map.userSourceStates.get(uid);
        var stored = sources instanceof Dictionary ? sources.get("phone-relay") : null;
        return stored instanceof RouteNavigation.IncomingUserSource
            && stored.latitude == data.get("lat") && stored.longitude == data.get("lon")
            && stored.deadline.equals(stale) && stored.revision.equals(revision);
    }

    function reset() as Void {
        map.applyPhoneUserLifecycle("reset", {});
        map.markPhoneUserMapIncomplete();
    }
}
