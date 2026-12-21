import Toybox.Lang;
import Toybox.System;

(:extendedCode)
class BoundedRelayUplink {
    var session as String;
    var controller as BoundedRelayController;
    var validator as BoundedRelaySession;
    var send as Method;
    var authorize as Method;
    var now as Method;
    var report as Method;
    var abort as Method;
    var sequence as Number = 1;
    var state as Symbol = :idle;
    var pending as Dictionary? = null;
    var attempts as Number = 0;
    var sentAt as Number = 0;
    var aborted as Boolean = false;

    function initialize(owner as BoundedRelayController, decoder as BoundedRelaySession, sender as Method, permission as Method,
            clock as Method, reporter as Method, abortSession as Method) {
        controller = owner;
        validator = decoder;
        session = decoder.session;
        send = sender;
        authorize = permission;
        now = clock;
        report = reporter;
        abort = abortSession;
    }

    // Permission must recheck current opt-in and position freshness on every call.
    function submit(kind as String, data as Dictionary) as Boolean {
        if (state != :idle || !currentSession()) { return false; }
        if (!validUpdate(kind, data)) {
            System.println("TAK bounded uplink: invalid update");
            return false;
        }
        var copy = copyData(data);
        var current = now.invoke() as Number;
        if (authorize.invoke(kind, copyData(copy), current) != true) {
            System.println("TAK bounded uplink: update not authorized or stale");
            return false;
        }
        pending = {"v" => 1, "session" => session, "seq" => sequence, "kind" => kind, "data" => copy};
        state = :waiting;
        attempts = 0;
        return transmit(current);
    }

    function transmit(current as Number) as Boolean {
        var payload = pending as Dictionary;
        var kind = payload.get("kind") as String;
        if (!currentSession() || authorize.invoke(kind, copyData(payload.get("data") as Dictionary), current) != true) {
            fail("Update authorization changed or expired");
            return false;
        }
        var envelope = {"msgType" => "bounded_update", "payload" => copyPayload(payload)};
        attempts++;
        sentAt = current;
        if (send.invoke(envelope) != true) {
            fail("Phone handoff failed");
            return false;
        }
        return true;
    }

    function tick(current as Number) as Void {
        if (state != :waiting) { return; }
        if (current < sentAt) { fail("Clock changed"); return; }
        var payload = pending as Dictionary;
        if (!currentSession() || authorize.invoke(payload.get("kind"), copyData(payload.get("data") as Dictionary), current) != true) {
            fail("Update authorization changed or expired");
            return;
        }
        if (current - sentAt < 2000) { return; }
        if (attempts >= 3) { fail("Phone application result timed out"); return; }
        transmit(current);
    }

    function handleResult(data as Dictionary) as Boolean {
        if (state != :waiting || pending == null || !validator.validUpdateResult(data)
                || data.get("updateSeq") != sequence) { return false; }
        var current = now.invoke() as Number;
        if (current < sentAt || (attempts >= 3 && current - sentAt >= 2000)) {
            fail("Phone application result timed out");
            return false;
        }
        var payload = pending as Dictionary;
        if (!currentSession() || authorize.invoke(payload.get("kind"), copyData(payload.get("data") as Dictionary), current) != true) {
            fail("Update authorization changed or expired");
            return false;
        }
        var result = data.get("result") as String;
        var reason = data.get("reason");
        pending = null;
        if (result.equals("rejected")) {
            state = :failed;
        } else if (sequence == 2147483647) {
            state = :closed;
        } else {
            sequence++;
            state = :idle;
        }
        report.invoke(result, reason);
        return true;
    }

    function cancel() as Void {
        if (state == :waiting) { fail("Update cancelled before confirmation"); }
        else {
            pending = null;
            state = :closed;
            abortCurrent();
        }
    }

    function currentSession() as Boolean {
        return controller.state == :degraded && controller.session == validator
            && !validator.stopped && validator.phoneUid != null;
    }

    function fail(message as String) as Void {
        System.println("TAK bounded uplink: " + message);
        pending = null;
        state = :failed;
        report.invoke("unknown", message);
        abortCurrent();
    }

    function abortCurrent() as Void {
        if (!aborted && controller.session == validator) {
            aborted = true;
            abort.invoke();
        }
    }

    function validUpdate(kind as String, data as Dictionary) as Boolean {
        if ((!kind.equals("pli") && !kind.equals("self_status"))
                || !(data.get("sharing") instanceof Boolean)) { return false; }
        if (data.get("sharing") == false) { return data.size() == 1; }
        if (kind.equals("pli")) {
            var lat = data.get("lat");
            var lon = data.get("lon");
            return data.size() == 5 && validator.coordinate(lat, 90) && validator.coordinate(lon, 180)
                && !(lat == 0 && lon == 0) && validator.validText(data.get("callSign"), 64)
                && RouteNavigation.validCotUtcTimestamp(data.get("time"));
        }
        if (data.size() != 3 || !data.hasKey("ppe") || !data.hasKey("lace")) { return false; }
        var ppe = data.get("ppe");
        var lace = data.get("lace");
        if (ppe == null && lace == null) { return false; }
        if (ppe != null && (!(ppe instanceof Dictionary) || ppe.size() != 2
                || !(ppe.get("level") instanceof String)
                || ["None", "MOPP 0", "MOPP 1", "MOPP 2", "MOPP 3", "MOPP 4"].indexOf(ppe.get("level")) < 0
                || !RouteNavigation.validCotUtcTimestamp(ppe.get("savedAt")))) { return false; }
        if (lace == null) { return true; }
        if (!(lace instanceof Dictionary) || lace.size() != 9 || !RouteNavigation.validCotUtcTimestamp(lace.get("savedAt"))) {
            return false;
        }
        var levels = ["liquid", "ammo", "casualty", "equipment"];
        for (var index = 0; index < levels.size(); index++) {
            if (["GREEN", "YELLOW", "RED", "BLACK"].indexOf(lace.get(levels[index])) < 0) { return false; }
        }
        var counts = ["urgentWia", "priorityWia", "routineWia", "kia"];
        for (var index = 0; index < counts.size(); index++) {
            var value = lace.get(counts[index]);
            if (!(value instanceof Number) || value < 0 || value > 99) { return false; }
        }
        return true;
    }

    function copyPayload(payload as Dictionary) as Dictionary {
        return {"v" => payload.get("v"), "session" => payload.get("session"), "seq" => payload.get("seq"),
            "kind" => payload.get("kind"), "data" => copyData(payload.get("data") as Dictionary)};
    }

    function copyData(data as Dictionary) as Dictionary {
        var result = {};
        var keys = data.keys();
        for (var index = 0; index < keys.size(); index++) {
            var value = data.get(keys[index]);
            result.put(keys[index], value instanceof Dictionary ? copyData(value) : value);
        }
        return result;
    }
}
