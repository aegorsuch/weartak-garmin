import Toybox.Lang;
import Toybox.Test;

(:test)
class BoundedRelayCapture {
    var statuses as Number = 0;
    var entities as Number = 0;
    var results as Number = 0;
    var accept as Boolean = true;
    function status(data as Dictionary) as Boolean { statuses++; return accept; }
    function entity(data as Dictionary) as Boolean { entities++; return accept; }
    function result(data as Dictionary) as Boolean {
        results++;
        return accept && data.get("updateSeq") == 1;
    }
    static function entityResult(entity as Dictionary) as String {
        var capture = new BoundedRelayCapture();
        var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
        var status = {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
            "historyComplete" => false, "phoneUid" => "phone-1"};
        var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "status", "data" => status};
        relay.receive(frame);
        frame.put("seq", 2);
        frame.put("kind", "entity");
        frame.put("data", entity);
        return (relay.receive(frame).get("payload") as Dictionary).get("result") as String;
    }
}

(:test)
function boundedRelayResultsRequirePendingLocalUpdate(logger) as Boolean {
    var capture = new BoundedRelayCapture();
    var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    relay.onResult = capture.method(:result);
    var data = {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
        "historyComplete" => false, "phoneUid" => "phone-1"};
    var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "status", "data" => data};
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    frame.put("seq", 2);
    frame.put("kind", "update_result");
    frame.put("data", {"updateSeq" => 1, "result" => "applied"});
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    Test.assertEqual(capture.results, 1);
    frame.put("seq", 3);
    frame.put("data", {"updateSeq" => 2, "result" => "applied"});
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual(capture.results, 2);
    Test.assert(relay.stopped);
    return true;
}

(:test)
function boundedRelayRejectsInvalidOrUnexpectedResults(logger) as Boolean {
    var capture = new BoundedRelayCapture();
    var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "status", "data" =>
        {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
            "historyComplete" => false, "phoneUid" => "phone-1"}};
    relay.receive(frame);
    frame.put("seq", 2);
    frame.put("kind", "update_result");
    frame.put("data", {"updateSeq" => 1, "result" => "applied"});
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual(capture.results, 0);
    relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    relay.onResult = capture.method(:result);
    frame.put("seq", 1);
    frame.put("kind", "status");
    frame.put("data", {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
        "historyComplete" => false, "phoneUid" => "phone-1"});
    relay.receive(frame);
    frame.put("seq", 2);
    frame.put("kind", "update_result");
    frame.put("data", {"updateSeq" => 1, "result" => "rejected", "reason" => "unknown"});
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual(capture.results, 0);
    return true;
}

(:test)
function boundedRelaySessionOrdersAndDeduplicatesFrames(logger) as Boolean {
    var capture = new BoundedRelayCapture();
    var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    var status = {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
        "historyComplete" => false, "phoneUid" => "phone-1"};
    var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "status", "data" => status};
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    Test.assertEqual(capture.statuses, 1);
    frame.put("seq", 3);
    Test.assert(relay.receive(frame) == null);
    frame.put("seq", 2);
    frame.put("session", "stale");
    Test.assert(relay.receive(frame) == null);
    frame.put("session", "session-1");
    status.put("historyComplete", true);
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual(capture.statuses, 1);
    return true;
}

(:test)
function boundedRelaySessionValidatesEntityFrames(logger) as Boolean {
    var capture = new BoundedRelayCapture();
    var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    var entity = {"uid" => "user", "type" => "a-f-G", "isUser" => true,
        "lat" => 38.0, "lon" => -77.0, "stale" => "2026-12-18T20:00:00Z"};
    var status = {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
        "historyComplete" => false, "phoneUid" => "phone-1"};
    var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "status", "data" => status};
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    frame.put("kind", "entity");
    frame.put("data", entity);
    frame.put("seq", 2);
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    entity.remove("stale");
    frame.put("seq", 3);
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    frame.put("seq", 4);
    Test.assert(relay.receive(frame) == null);
    Test.assertEqual(capture.entities, 1);

    entity.put("stale", "2026-12-18T20:00:00Z");
    entity.put("unknown", []);
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.remove("unknown");
    entity.put("lat", 91.0);
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.put("lat", 38.0);
    entity.put("callSign", "bad\nname");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.remove("callSign");
    entity.put("callSign", "   ");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.remove("callSign");
    entity.put("stale", "2026-02-29T20:00:00Z");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.put("stale", "2028-02-29T20:00:00.123Z");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "applied");
    entity.put("time", "not-a-timestamp");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.put("time", "2026-12-18T19:00:00.123456Z");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "applied");
    entity.remove("time");
    entity.remove("lon");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.put("lon", -77.0);
    entity.put("isDelete", true);
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.remove("isDelete");
    entity.put("isPoint", null);
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.remove("isPoint");
    entity.put("uid", "phone-1");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    entity.put("uid", "watch-1");
    Test.assertEqual(BoundedRelayCapture.entityResult(entity), "rejected");
    return true;
}

(:test)
function boundedRelaySessionFencesPhoneIdentity(logger) as Boolean {
    var capture = new BoundedRelayCapture();
    var relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    var entity = {"uid" => "user", "type" => "a-f-G", "isUser" => true,
        "stale" => "2026-12-18T20:00:00Z"};
    var frame = {"v" => 1, "session" => "session-1", "seq" => 1, "kind" => "entity", "data" => entity};
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    var status = {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
        "historyComplete" => false, "phoneUid" => "phone-1"};
    frame.put("seq", 2);
    frame.put("kind", "status");
    frame.put("data", status);
    Test.assert(relay.receive(frame) == null);
    relay = new BoundedRelaySession("session-1", "watch-1", capture.method(:status), capture.method(:entity));
    frame.put("seq", 1);
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "applied");
    status.put("phoneUid", "phone-2");
    frame.put("seq", 2);
    Test.assertEqual((relay.receive(frame).get("payload") as Dictionary).get("result"), "rejected");
    frame.put("seq", 3);
    frame.put("kind", "entity");
    frame.put("data", entity);
    Test.assert(relay.receive(frame) == null);
    frame.put("seq", 4);
    frame.put("kind", "status");
    frame.put("data", status);
    Test.assert(relay.receive(frame) == null);
    Test.assertEqual(capture.entities, 0);
    return true;
}
