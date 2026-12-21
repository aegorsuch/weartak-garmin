import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

(:test)
function boundedMapAdapterAppliesUsersAndPreservesDirectSources(logger) as Boolean {
    var watchUid = System.getDeviceSettings().uniqueIdentifier;
    Test.assert(watchUid instanceof String);
    var map = new TestMapSelectionView();
    var adapter = new BoundedRelayMapAdapter(map, watchUid);
    Test.assert(adapter.status({"phoneUid" => "phone-1"}));
    Test.assert(map.phoneUserMapIncomplete);
    var user = {"uid" => "remote", "type" => "a-f-G", "isUser" => true,
        "lat" => 38.0, "lon" => -77.0, "time" => "2026-01-02T00:00:00Z",
        "stale" => "2099-01-01T00:00:00Z"};
    Test.assert(adapter.entity(user));
    Test.assert(map.incomingDetails.hasKey("cot-remote"));
    var direct = {"__source" => "sitx", "isUser" => true,
        "time" => "2026-01-01T00:00:00Z", "stale" => "2099-01-01T00:00:00Z"};
    map.updateIncomingCot("remote", 37.0, -76.0, "a-f-G", "DIRECT", null, null, direct);
    adapter.reset();
    Test.assert(map.incomingDetails.hasKey("cot-remote"));
    Test.assertEqual((map.incomingDetails.get("cot-remote") as Dictionary).get("source"), "sitx");
    Test.assert(map.phoneUserMapIncomplete);
    Test.assert(!map.phoneUserIdentityReady);
    return true;
}

(:test)
function boundedMapAdapterRejectsUnsupportedExpiredAndExcessData(logger) as Boolean {
    var watchUid = System.getDeviceSettings().uniqueIdentifier;
    Test.assert(watchUid instanceof String);
    var map = new TestMapSelectionView();
    var adapter = new BoundedRelayMapAdapter(map, watchUid);
    Test.assert(adapter.status({"phoneUid" => "phone-1"}));
    var user = {"uid" => "remote", "type" => "a-f-G", "isUser" => true,
        "lat" => 38.0, "lon" => -77.0, "time" => "2026-01-02T00:00:00Z",
        "stale" => "2099-01-01T00:00:00Z"};
    user.put("isAlert", true);
    Test.assert(!adapter.entity(user));
    user.remove("isAlert");
    user.put("stale", "2000-01-01T00:00:00Z");
    Test.assert(!adapter.entity(user));
    user.put("stale", "2099-01-01T00:00:00Z");
    user.put("uid", "phone-1");
    Test.assert(!adapter.entity(user));
    map.updateIncomingCot("occupied", 38.0, -77.0, "a-f-G", "POINT", null, null, {"isPoint" => true});
    user.put("uid", "occupied");
    Test.assert(!adapter.entity(user));
    Test.assertEqual((map.incomingDetails.get("cot-occupied") as Dictionary).get("isPoint"), true);
    map.removeIncomingPoint("cot-occupied", false);
    for (var index = 0; index < 3; index++) {
        user.put("uid", "remote-" + index);
        Test.assert(adapter.entity(user));
    }
    user.put("uid", "overflow");
    Test.assert(!adapter.entity(user));
    Test.assertEqual(map.phoneRelayUserCount(), 3);
    Test.assert(map.phoneUserMapIncomplete);
    return true;
}

(:test)
function boundedRelayAcknowledgesOnlyAppliedMapUpdates(logger) as Boolean {
    var watchUid = System.getDeviceSettings().uniqueIdentifier;
    Test.assert(watchUid instanceof String);
    var map = new TestMapSelectionView();
    var adapter = new BoundedRelayMapAdapter(map, watchUid);
    var capture = new BoundedControllerCapture();
    var controller = new BoundedRelayController(capture.method(:send), adapter.method(:status),
        adapter.method(:entity), adapter.method(:reset));
    Test.assert(controller.start("session-1", watchUid, 0));
    controller.receive(capture.statusFrame(1, "session-1"), 100);
    Test.assertEqual(controller.state, :degraded);
    var payload = {"v" => 1, "session" => "session-1", "seq" => 2, "kind" => "entity", "data" =>
        {"uid" => "remote", "type" => "a-f-G", "isUser" => true,
            "lat" => 38.0, "lon" => -77.0, "time" => "2026-01-02T00:00:00Z",
            "stale" => "2099-01-01T00:00:00Z"}};
    var frame = {"msgType" => "bounded_frame", "payload" => payload};
    controller.receive(frame, 200);
    Test.assert(map.incomingDetails.hasKey("cot-remote"));
    Test.assertEqual((capture.sent[2].get("payload") as Dictionary).get("result"), "applied");
    payload.put("seq", 3);
    payload.put("data", {"uid" => "alert", "type" => "b-a-o", "isAlert" => true, "active" => true});
    controller.receive(frame, 300);
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual((capture.sent[3].get("payload") as Dictionary).get("result"), "rejected");
    Test.assert(!map.incomingDetails.hasKey("cot-remote"));
    Test.assert(map.phoneUserMapIncomplete);
    Test.assert(!map.incomingDetails.hasKey("cot-alert"));
    payload.put("seq", 4);
    payload.put("data", {"uid" => "late", "type" => "a-f-G", "isUser" => true,
        "lat" => 38.0, "lon" => -77.0, "stale" => "2099-01-01T00:00:00Z"});
    controller.receive(frame, 400);
    Test.assert(!map.incomingDetails.hasKey("cot-late"));
    return true;
}
