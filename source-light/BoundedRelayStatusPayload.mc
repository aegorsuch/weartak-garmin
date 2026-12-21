import Toybox.Lang;
import Toybox.System;

(:extendedCode)
function boundedRelayStatusPayload(status as UserStatus.UserSelfStatus) as Dictionary? {
    if (status.restoreFailed) {
        System.println("TAK bounded relay: saved status unavailable");
        return null;
    }
    var snapshot = status.snapshot();
    var ppe = snapshot.get("ppe");
    var lace = snapshot.get("lace");
    if (ppe == null && lace == null) { return {"sharing" => false}; }
    if ((ppe != null && !status.validPpe(ppe)) || (lace != null && !status.validLace(lace))) {
        System.println("TAK bounded relay: saved status invalid");
        return null;
    }
    var safePpe = ppe == null ? null : {"level" => (ppe as Dictionary).get("level"),
        "savedAt" => (ppe as Dictionary).get("savedAt")};
    var safeLace = null;
    if (lace != null) {
        safeLace = {};
        var fields = ["liquid", "ammo", "casualty", "equipment", "urgentWia",
            "priorityWia", "routineWia", "kia", "savedAt"];
        for (var index = 0; index < fields.size(); index++) {
            safeLace.put(fields[index], (lace as Dictionary).get(fields[index]));
        }
    }
    return {"sharing" => true, "ppe" => safePpe, "lace" => safeLace};
}

(:extendedCode)
function boundedRelayStatusAuthorized(payload as Dictionary, status as UserStatus.UserSelfStatus) as Boolean {
    var current = boundedRelayStatusPayload(status);
    return current != null && boundedRelayStatusValuesEqual(current, payload);
}

(:extendedCode)
function boundedRelayStatusValuesEqual(expected, actual) as Boolean {
    if (expected instanceof Dictionary) {
        if (!(actual instanceof Dictionary) || expected.size() != actual.size()) { return false; }
        var keys = expected.keys();
        for (var index = 0; index < keys.size(); index++) {
            if (!actual.hasKey(keys[index])
                    || !boundedRelayStatusValuesEqual(expected.get(keys[index]), actual.get(keys[index]))) {
                return false;
            }
        }
        return true;
    }
    if (expected instanceof String) { return actual instanceof String && expected.equals(actual); }
    return expected == actual;
}
