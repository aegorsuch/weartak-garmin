import Toybox.Lang;
import Toybox.System;

(:extendedCode)
class BoundedRelayController {
    var session as BoundedRelaySession? = null;
    var state as Symbol = :idle;
    var failure as String? = null;
    var lastReceive as Number = 0;
    var send as Method;
    var onStatus as Method;
    var onEntity as Method;
    var onResult as Method? = null;
    var cleanup as Method;
    var lastStartedSession as String? = null;

    function initialize(sender as Method, statusHandler as Method, entityHandler as Method, cleanupHandler as Method) {
        send = sender;
        onStatus = statusHandler;
        onEntity = entityHandler;
        cleanup = cleanupHandler;
    }

    function start(sessionId as String, watchUid as String, now as Number) as Boolean {
        if (state == :connecting || state == :degraded) { return false; }
        session = null;
        var decoder = new BoundedRelaySession(sessionId, watchUid, onStatus, onEntity);
        onResult = null;
        if (!validSessionId(sessionId) || !decoder.validText(watchUid, 128)
                || (lastStartedSession != null && lastStartedSession.equals(sessionId))) {
            fail("Invalid watch identity or session");
            return false;
        }
        lastStartedSession = sessionId;
        session = decoder;
        failure = null;
        lastReceive = now;
        state = :connecting;
        if (send.invoke({"msgType" => "bounded_hello", "payload" =>
                {"v" => 1, "session" => sessionId, "watchUid" => watchUid}}) != true) {
            fail("Phone handoff failed");
            return false;
        }
        return true;
    }

    function receive(envelope as Dictionary, now as Number) as Void {
        if ((state == :connecting || state == :degraded)
                && (now < lastReceive || now - lastReceive >= 45000)) {
            fail("Phone relay timed out");
            return;
        }
        if (session == null || state == :idle || envelope.size() != 2
                || !(envelope.get("msgType") instanceof String)
                || !envelope.get("msgType").equals("bounded_frame")
                || !(envelope.get("payload") instanceof Dictionary)) { return; }
        var decoder = session as BoundedRelaySession;
        if (state == :failed && (!decoder.stopped || decoder.lastResult == null
                || !decoder.lastResult.equals("rejected"))) { return; }
        var ack = decoder.receive(envelope.get("payload") as Dictionary);
        if (ack == null) { return; }
        var result = (ack.get("payload") as Dictionary).get("result");
        if (send.invoke(ack) != true) {
            fail("Phone acknowledgement handoff failed");
            return;
        }
        if (!(result instanceof String) || !result.equals("applied")) {
            fail("Phone frame rejected");
            return;
        }
        if (state == :failed) { return; }
        lastReceive = now;
        if (decoder.phoneUid != null) { state = :degraded; }
    }

    function tick(now as Number) as Void {
        if ((state == :connecting || state == :degraded)
                && (now < lastReceive || now - lastReceive >= 45000)) {
            fail("Phone relay timed out");
        }
    }

    function setResultHandler(handler as Method?) as Void {
        onResult = handler;
        if (session != null) { (session as BoundedRelaySession).onResult = handler; }
    }

    function stop() as Void {
        if (state == :connecting || state == :degraded) { cleanup.invoke(); }
        session = null;
        state = :idle;
        failure = null;
    }

    function fail(message as String) as Void {
        System.println("TAK bounded relay: " + message);
        if (state == :connecting || state == :degraded) { cleanup.invoke(); }
        state = :failed;
        failure = message;
    }

    function validSessionId(value as String) as Boolean {
        if (value.length() == 0 || value.length() > 32) { return false; }
        var allowed = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-";
        for (var index = 0; index < value.length(); index++) {
            if (allowed.find(value.substring(index, index + 1)) == null) { return false; }
        }
        return true;
    }
}
