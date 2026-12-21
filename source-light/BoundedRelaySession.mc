import Toybox.Lang;

(:extendedCode)
function boundedRelayValidText(value, limit as Number) as Boolean {
    if (!(value instanceof String) || value.length() == 0 || value.length() > limit) { return false; }
    var bytes = value.toUtf8Array();
    if (bytes.size() > limit) { return false; }
    var nonblank = false;
    for (var i = 0; i < bytes.size(); i++) {
        if (bytes[i] < 32 || bytes[i] == 127
                || (bytes[i] == 0xc2 && i + 1 < bytes.size() && bytes[i + 1] >= 0x80 && bytes[i + 1] <= 0x9f)) {
            return false;
        }
        if (bytes[i] > 32) { nonblank = true; }
    }
    return nonblank;
}

(:extendedCode)
class BoundedRelaySession {
    var session as String;
    var watchUid as String;
    var phoneUid as String? = null;
    var stopped as Boolean = false;
    var lastSequence as Number = 0;
    var lastResult as String? = null;
    var lastKind as String? = null;
    var lastData as Dictionary? = null;
    var onStatus as Method;
    var onEntity as Method;
    var onResult as Method? = null;

    function initialize(sessionId as String, localWatchUid as String, statusHandler as Method, entityHandler as Method) {
        session = sessionId;
        watchUid = localWatchUid;
        onStatus = statusHandler;
        onEntity = entityHandler;
    }

    function receive(payload as Dictionary) as Dictionary? {
        if (payload.size() != 5 || !(payload.get("v") instanceof Number)
                || payload.get("v") != 1 || !session.equals(payload.get("session"))) {
            return null;
        }
        var sequence = payload.get("seq");
        if (!(sequence instanceof Number) || sequence < 1) { return null; }
        if (sequence == lastSequence && lastResult != null) {
            if (lastResult.equals("rejected") || sameAppliedFrame(payload)) {
                return ack(sequence, lastResult as String);
            }
            return null;
        }
        if (stopped || sequence != lastSequence + 1) { return null; }

        var kind = payload.get("kind");
        var data = payload.get("data");
        var accepted = false;
        if (kind instanceof String && data instanceof Dictionary) {
            if (kind.equals("status") && validStatus(data)) {
                var acceptedPhoneUid = data.get("phoneUid") as String;
                accepted = onStatus.invoke(data) == true;
                if (accepted) { phoneUid = acceptedPhoneUid; }
            } else if (kind.equals("entity") && phoneUid != null && validEntity(data)) {
                accepted = onEntity.invoke(data) == true;
            } else if (kind.equals("update_result") && phoneUid != null && onResult != null
                    && validUpdateResult(data)) {
                accepted = onResult.invoke(data) == true;
            }
        }
        if (kind instanceof String && kind.equals("status") && !accepted) {
            phoneUid = null;
        }
        lastSequence = sequence;
        lastResult = accepted ? "applied" : "rejected";
        if (accepted) {
            lastKind = kind as String;
            var snapshot = {};
            var entries = (data as Dictionary).keys();
            for (var i = 0; i < entries.size(); i++) {
                snapshot.put(entries[i], data.get(entries[i]));
            }
            lastData = snapshot;
        }
        if (!accepted) { stopped = true; }
        return ack(sequence, lastResult as String);
    }

    function sameAppliedFrame(payload as Dictionary) as Boolean {
        var kind = payload.get("kind");
        var data = payload.get("data");
        if (!(kind instanceof String) || lastKind == null || !lastKind.equals(kind)
                || !(data instanceof Dictionary) || lastData == null) { return false; }
        var previous = lastData as Dictionary;
        if (previous.size() != data.size()) { return false; }
        var keys = previous.keys();
        for (var i = 0; i < keys.size(); i++) {
            var key = keys[i];
            if (!data.hasKey(key)) { return false; }
            var oldValue = previous.get(key);
            var newValue = data.get(key);
            if (oldValue instanceof String) {
                if (!(newValue instanceof String) || !oldValue.equals(newValue)) { return false; }
            } else if (oldValue != newValue) {
                return false;
            }
        }
        return true;
    }

    function ack(sequence as Number, result as String) as Dictionary {
        return {"msgType" => "bounded_ack", "payload" =>
            {"v" => 1, "session" => session, "seq" => sequence, "result" => result}};
    }

    function validStatus(data as Dictionary) as Boolean {
        var uid = data.get("phoneUid");
        return data.size() == 5 && data.get("degraded") == true && data.get("mapIncomplete") == true
            && data.get("routesSupported") == false && data.get("historyComplete") == false
            && validText(watchUid, 128) && validText(uid, 128) && !watchUid.equals(uid)
            && (phoneUid == null || phoneUid.equals(uid));
    }

    function validUpdateResult(data as Dictionary) as Boolean {
        var sequence = data.get("updateSeq");
        var result = data.get("result");
        if (!(sequence instanceof Number) || sequence < 1 || !(result instanceof String)) { return false; }
        if (result.equals("applied")) { return data.size() == 2; }
        if (!result.equals("rejected") || data.size() != 3 || !(data.get("reason") instanceof String)) {
            return false;
        }
        return data.get("reason").equals("invalid_payload") || data.get("reason").equals("local_rejected");
    }

    function validEntity(data as Dictionary) as Boolean {
        var keys = data.keys();
        var allowed = ["uid", "type", "lat", "lon", "time", "stale", "callSign", "category",
            "isUser", "isPoint", "isAlert", "isDelete", "active"];
        for (var i = 0; i < keys.size(); i++) {
            if (!(keys[i] instanceof String) || allowed.indexOf(keys[i]) < 0) { return false; }
        }
        if (!validText(data.get("uid"), 128) || !validText(data.get("type"), 64)) { return false; }
        if (data.get("isUser") == true
                && (watchUid.equals(data.get("uid")) || phoneUid.equals(data.get("uid")))) { return false; }
        var textKeys = ["time", "stale", "callSign", "category"];
        for (var i = 0; i < textKeys.size(); i++) {
            var value = data.get(textKeys[i]);
            var limit = i < 2 ? 40 : 64;
            if (data.hasKey(textKeys[i]) && !validText(value, limit)) { return false; }
        }
        if (data.hasKey("time") && !RouteNavigation.validCotUtcTimestamp(data.get("time"))) { return false; }
        var flags = ["isUser", "isPoint", "isAlert", "isDelete", "active"];
        for (var i = 0; i < flags.size(); i++) {
            var flag = data.get(flags[i]);
            if (data.hasKey(flags[i]) && !(flag instanceof Boolean)) { return false; }
        }
        if (data.get("isUser") == true && (data.get("isDelete") == true
                || !data.hasKey("lat") || !data.hasKey("lon") || !RouteNavigation.validCotUtcTimestamp(data.get("stale")))) {
            return false;
        }
        var latitude = data.get("lat");
        var longitude = data.get("lon");
        if (data.hasKey("lat") != data.hasKey("lon")) { return false; }
        return !data.hasKey("lat") || (coordinate(latitude, 90) && coordinate(longitude, 180));
    }

    function coordinate(value, limit as Number) as Boolean {
        return (value instanceof Number || value instanceof Float || value instanceof Double || value instanceof Long)
            && value == value && value >= -limit && value <= limit;
    }

    function validText(value, limit as Number) as Boolean {
        return boundedRelayValidText(value, limit);
    }
}
