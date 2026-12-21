import Toybox.Lang;
import Toybox.Test;

(:test)
class BoundedUplinkCapture {
    var sent as Array<Dictionary> = [];
    var time as Number = 0;
    var allowed as Boolean = true;
    var sendOk as Boolean = true;
    var reports as Array = [];
    var aborts as Number = 0;
    function send(envelope as Dictionary) as Boolean { sent.add(envelope); return sendOk; }
    function authorize(kind as String, data as Dictionary, current as Number) as Boolean { return allowed; }
    function clock() as Number { return time; }
    function report(result as String, reason) as Void { reports.add([result, reason]); }
    function abort() as Void { aborts++; }
    function newUplink(controller as BoundedRelayController) as BoundedRelayUplink {
        var uplink = new BoundedRelayUplink(controller, controller.session as BoundedRelaySession, method(:send),
            method(:authorize), method(:clock), method(:report), method(:abort));
        controller.setResultHandler(uplink.method(:handleResult));
        return uplink;
    }
    function pli() as Dictionary {
        return {"sharing" => true, "lat" => 38.0, "lon" => -77.0,
            "time" => "2026-01-02T00:00:00Z", "callSign" => "WATCH"};
    }
    function result(sequence as Number, result as String) as Dictionary {
        return {"msgType" => "bounded_frame", "payload" =>
            {"v" => 1, "session" => "session-1", "seq" => 2, "kind" => "update_result", "data" =>
                {"updateSeq" => sequence, "result" => result}}};
    }
}

(:test)
function boundedUplinkRetriesImmutableUpdatesAndAcknowledgesLocalResult(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    var pli = capture.pli();
    Test.assert(uplink.submit("pli", pli));
    pli.put("lat", 10.0);
    Test.assert(!uplink.submit("pli", pli));
    capture.time = 1999;
    uplink.tick(capture.time);
    Test.assertEqual(capture.sent.size(), 1);
    capture.time = 2000;
    uplink.tick(capture.time);
    Test.assertEqual(capture.sent.size(), 2);
    var retry = capture.sent[1].get("payload") as Dictionary;
    Test.assertEqual((retry.get("data") as Dictionary).get("lat"), 38.0);
    Test.assertEqual(retry.get("seq"), 1);
    capture.time = 2100;
    var result = capture.result(1, "applied");
    controller.receive(result, capture.time);
    Test.assertEqual(uplink.state, :idle);
    Test.assertEqual(uplink.sequence, 2);
    Test.assertEqual(capture.reports.size(), 1);
    Test.assertEqual(capture.reports[0][0], "applied");
    Test.assertEqual((phone.sent[1].get("payload") as Dictionary).get("result"), "applied");
    controller.receive(result, capture.time);
    Test.assertEqual(capture.reports.size(), 1);
    return true;
}

(:test)
function boundedUplinkStopsOnRevocationAndTimeout(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    var pli = capture.pli();
    pli.put("lat", 0);
    pli.put("lon", 0);
    Test.assert(!uplink.submit("pli", pli));
    Test.assert(uplink.submit("pli", capture.pli()));
    capture.allowed = false;
    capture.time = 2000;
    uplink.tick(capture.time);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(capture.sent.size(), 1);
    Test.assertEqual(capture.aborts, 1);
    Test.assertEqual(capture.reports[0][0], "unknown");
    uplink.cancel();
    Test.assertEqual(capture.aborts, 1);

    capture = new BoundedUplinkCapture();
    uplink = capture.newUplink(controller);
    Test.assert(uplink.submit("pli", capture.pli()));
    capture.time = 2000;
    uplink.tick(capture.time);
    capture.time = 4000;
    uplink.tick(capture.time);
    capture.time = 6000;
    uplink.tick(capture.time);
    Test.assertEqual(capture.sent.size(), 3);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(capture.aborts, 1);
    Test.assertEqual(capture.reports[0][0], "unknown");
    return true;
}

(:test)
function boundedUplinkRejectsSessionChangeAndUnsupportedPayload(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    var invalid = capture.pli();
    invalid.put("extra", "not allowed");
    Test.assert(!uplink.submit("pli", invalid));
    Test.assert(uplink.submit("self_status", {"sharing" => false}));
    controller.stop();
    capture.time = 1;
    uplink.tick(capture.time);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(capture.aborts, 0);
    Test.assertEqual(capture.sent.size(), 1);
    return true;
}

(:test)
function boundedUplinkCannotAbortAReplacementSession(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    Test.assert(uplink.submit("pli", capture.pli()));
    controller.stop();
    Test.assert(controller.start("session-2", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-2"), 0);
    uplink.tick(1);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(capture.aborts, 0);
    Test.assertEqual(controller.state, :degraded);
    return true;
}

(:test)
function boundedUplinkAcceptsOnlySavedOptedInStatus(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    var relay = new TestSelfStatusRelay();
    var status = new UserStatus.UserSelfStatus(relay);
    Test.assert(status.savePpe("MOPP 1"));
    var draft = status.newLaceDraft();
    relay.completeLaceDraft(draft);
    draft.put("equipmentNotes", "private");
    Test.assert(status.saveLace(draft));
    Test.assert(status.setEnabled(:ppe, true));
    Test.assert(status.setEnabled(:lace, true));
    var payload = boundedRelayStatusPayload(status);
    Test.assert(uplink.submit("self_status", payload));
    var sent = ((capture.sent[0].get("payload") as Dictionary).get("data") as Dictionary);
    Test.assertEqual((sent.get("ppe") as Dictionary).get("level"), "MOPP 1");
    Test.assert(!(sent.get("lace") as Dictionary).hasKey("equipmentNotes"));
    return true;
}

(:test)
function boundedUplinkReportsRejectedLocalApplication(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var capture = new BoundedUplinkCapture();
    var uplink = capture.newUplink(controller);
    Test.assert(uplink.submit("pli", capture.pli()));
    var frame = capture.result(1, "rejected");
    var result = (frame.get("payload") as Dictionary).get("data") as Dictionary;
    result.put("reason", "local_rejected");
    controller.receive(frame, 1);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(capture.reports[0][0], "rejected");
    Test.assertEqual(capture.reports[0][1], "local_rejected");
    Test.assertEqual((phone.sent[1].get("payload") as Dictionary).get("result"), "applied");
    Test.assertEqual(controller.state, :degraded);
    return true;
}
