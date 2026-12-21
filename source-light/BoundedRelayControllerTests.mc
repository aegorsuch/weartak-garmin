import Toybox.Lang;
import Toybox.Test;

(:test)
class BoundedControllerCapture {
    var sent as Array<Dictionary> = [];
    var statuses as Number = 0;
    var entities as Number = 0;
    var cleanups as Number = 0;
    var sendOk as Boolean = true;
    var applyOk as Boolean = true;
    function send(envelope as Dictionary) as Boolean { sent.add(envelope); return sendOk; }
    function status(data as Dictionary) as Boolean { statuses++; return applyOk; }
    function entity(data as Dictionary) as Boolean { entities++; return applyOk; }
    function cleanup() as Void { cleanups++; }
    function controller() as BoundedRelayController {
        return new BoundedRelayController(method(:send), method(:status), method(:entity), method(:cleanup));
    }
    function statusFrame(sequence as Number, session as String) as Dictionary {
        return {"msgType" => "bounded_frame", "payload" =>
            {"v" => 1, "session" => session, "seq" => sequence, "kind" => "status", "data" =>
                {"degraded" => true, "mapIncomplete" => true, "routesSupported" => false,
                    "historyComplete" => false, "phoneUid" => "phone-1"}}};
    }
}

(:test)
function boundedControllerHandshakesAcknowledgesAndTimesOut(logger) as Boolean {
    var capture = new BoundedControllerCapture();
    var controller = capture.controller();
    Test.assert(controller.start("session-1", "watch-1", 1000));
    Test.assertEqual(capture.sent[0].get("msgType"), "bounded_hello");
    Test.assertEqual(controller.state, :connecting);
    var frame = capture.statusFrame(1, "session-1");
    controller.receive(frame, 2000);
    Test.assertEqual(controller.state, :degraded);
    Test.assertEqual((capture.sent[1].get("payload") as Dictionary).get("result"), "applied");
    controller.receive(frame, 3000);
    Test.assertEqual(capture.statuses, 1);
    Test.assertEqual(capture.sent.size(), 3);
    var altered = capture.statusFrame(1, "session-1");
    ((altered.get("payload") as Dictionary).get("data") as Dictionary).put("phoneUid", "other-phone");
    controller.receive(altered, 46000);
    Test.assertEqual(capture.sent.size(), 3);
    controller.receive(capture.statusFrame(2, "old"), 47000);
    controller.tick(47999);
    Test.assertEqual(controller.state, :degraded);
    controller.tick(48000);
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual(controller.failure, "Phone relay timed out");
    Test.assertEqual(capture.cleanups, 1);
    controller.stop();
    Test.assertEqual(controller.state, :idle);
    Test.assert(!controller.start("session-1", "watch-1", 49000));
    return true;
}

(:test)
function boundedControllerRejectsFramesAfterTimeout(logger) as Boolean {
    var capture = new BoundedControllerCapture();
    var controller = capture.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(capture.statusFrame(1, "session-1"), 1);
    controller.receive(capture.statusFrame(2, "session-1"), 45001);
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual(capture.statuses, 1);
    Test.assertEqual(capture.sent.size(), 2);
    Test.assertEqual(capture.cleanups, 1);
    return true;
}

(:test)
function boundedControllerFailsClosedAndRepeatsRejection(logger) as Boolean {
    var capture = new BoundedControllerCapture();
    var controller = capture.controller();
    Test.assert(!controller.start("bad session", "watch-1", 0));
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual(capture.sent.size(), 0);
    Test.assert(controller.start("session-2", "watch-1", 0));
    var frame = capture.statusFrame(1, "session-2");
    capture.applyOk = false;
    controller.receive(frame, 1);
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual((capture.sent[1].get("payload") as Dictionary).get("result"), "rejected");
    controller.receive(frame, 2);
    Test.assertEqual((capture.sent[2].get("payload") as Dictionary).get("result"), "rejected");
    Test.assertEqual(capture.statuses, 1);
    Test.assertEqual(capture.cleanups, 1);
    Test.assertEqual(controller.lastReceive, 0);
    return true;
}

(:test)
function boundedControllerReportsTransportFailure(logger) as Boolean {
    var capture = new BoundedControllerCapture();
    var controller = capture.controller();
    capture.sendOk = false;
    Test.assert(!controller.start("session-1", "watch-1", 0));
    Test.assertEqual(controller.state, :failed);
    capture.sendOk = true;
    Test.assert(controller.start("session-2", "watch-1", 0));
    capture.sendOk = false;
    controller.receive(capture.statusFrame(1, "session-2"), 100);
    Test.assertEqual(controller.state, :failed);
    Test.assertEqual(controller.failure, "Phone acknowledgement handoff failed");
    capture.sendOk = true;
    controller.receive({"msgType" => "bounded_frame", "payload" =>
        {"v" => 1, "session" => "session-2", "seq" => 2, "kind" => "entity", "data" =>
            {"uid" => "remote", "type" => "a-f-G", "isUser" => true,
                "lat" => 38.0, "lon" => -77.0, "stale" => "2099-01-01T00:00:00Z"}}}, 200);
    Test.assertEqual(capture.entities, 0);
    return true;
}
