import Toybox.Lang;

function isIncomingCamera(cotType as String, metadata as Dictionary) as Boolean {
    return cotType.equals("b-i-v") || metadata.get("__video") instanceof Dictionary;
}

function isIncomingUser(cotType as String, metadata as Dictionary) as Boolean {
    return !isIncomingAlert(cotType, metadata)
        && incomingCotSymbol(cotType).length() == 0
        && (metadata.get("isUser") == true ? metadata.get("isPoint") != true : !isIncomingMapPoint(cotType, metadata))
        && cotType.find("a-") == 0
        && (metadata.get("isUser") == true || cotType.find("-G-U-C") != null);
}

function incomingCotSymbol(cotType as String) as String {
    if (cotType.equals("b-m-p-s-p-i")) { return "spi"; }
    if (cotType.find("a-") != 0 || cotType.length() < 5 || !cotType.substring(3, 4).equals("-")) { return ""; }
    var family = cotType.substring(4, cotType.length());
    if (family.equals("A-C-F") || family.find("A-C-F-") == 0) { return "fixed"; }
    if (family.equals("A-C-H") || family.find("A-C-H-") == 0) { return "rotary"; }
    if (family.equals("A-M") || family.find("A-M-") == 0) { return "uav"; }
    if (family.equals("S") || family.find("S-") == 0) { return "sea"; }
    if (family.equals("G-U-C-I-I") || family.find("G-U-C-I-I-") == 0) { return "vehicle"; }
    return "";
}

function isIncomingCoordinateValue(value) as Boolean {
    return value instanceof Number || value instanceof Float || value instanceof Double
        || value instanceof Long;
}

function incomingCoordinateFloat(value) as Float? {
    if (value instanceof Float) { return value as Float; }
    if (value instanceof Number) { return (value as Number).toFloat(); }
    if (value instanceof Double) { return (value as Double).toFloat(); }
    if (value instanceof Long) { return (value as Long).toFloat(); }
    return null;
}

function isCancelState(value) as Boolean {
    if (value == null) { return false; }
    if (value instanceof Boolean) { return value == false; }
    if (value instanceof Number) { return value == 0; }
    if (!(value instanceof String)) { return false; }
    var normalized = (value as String).toUpper();
    return normalized.equals("CANCEL") || normalized.equals("CANCELLED")
        || normalized.equals("CANCELED") || normalized.equals("FALSE") || normalized.equals("0");
}

function isBooleanTrue(value) as Boolean {
    if (value == null) { return false; }
    if (value instanceof Boolean) { return value == true; }
    if (value instanceof Number) { return value == 1; }
    if (value instanceof String) {
        var normalized = (value as String).toLower();
        return normalized.equals("true") || normalized.equals("1");
    }
    return false;
}

function isIncomingAlert(cotType as String, metadata as Dictionary) as Boolean {
    if (cotType == null) { return false; }
    var type = cotType.toString();
    if (type.equals("b-a-o") || type.find("b-a-o-") == 0) { return true; }
    if (metadata.get("isAlert") == true || isBooleanTrue(metadata.get("isAlert"))) { return true; }
    if (metadata.get("emergency") instanceof Dictionary) { return true; }
    if (metadata.get("emergency") instanceof String) { return true; }
    if (metadata.get("alertType") instanceof String) { return true; }
    if (metadata.get("category") instanceof String) { return true; }
    if (metadata.get("catg") instanceof String) { return true; }
    if (metadata.get("active") == true) { return true; }
    if (isBooleanTrue(metadata.get("cancel")) || isCancelState(metadata.get("state"))) { return true; }
    return false;
}

function isIncomingAlertCleared(cotType as String, metadata as Dictionary) as Boolean {
    if (!isIncomingAlert(cotType, metadata)) { return false; }
    if (cotType != null && (cotType.equals("b-a-o-can") || cotType.find("b-a-o-can") == 0)) { return true; }
    var state = metadata.get("state");
    if (isCancelState(state)) { return true; }
    var active = metadata.get("active");
    if (active instanceof Boolean && active == false) { return true; }
    if (active instanceof Number && active == 0) { return true; }
    if (active instanceof String && (active as String).toLower().equals("false")) { return true; }
    var emergency = metadata.get("emergency");
    if (emergency instanceof Dictionary) {
        var cancel = emergency.get("cancel");
        if (isBooleanTrue(cancel) || isCancelState(emergency.get("state"))) { return true; }
    }
    var cancel = metadata.get("cancel");
    if (isBooleanTrue(cancel) || isCancelState(cancel)) { return true; }
    return false;
}

function isIncomingMapPoint(cotType as String, metadata as Dictionary) as Boolean {
    var explicitPoint = metadata.get("isPoint");
    if (explicitPoint instanceof Boolean) { return explicitPoint; }
    if (cotType.equals("b-m-p-s-m")) { return true; }
    var takv = metadata.get("takv");
    if (takv instanceof Dictionary) {
        var device = takv.get("device");
        if (device instanceof String && device.toLower().equals("map marker")) { return true; }
    }
    if (cotType.find("a-") != 0 || cotType.find("-G-U-C") != null) { return false; }
    var how = metadata.get("how");
    return how instanceof String && how.find("h-") == 0;
}

function incomingAffiliationColor(cotType as String) as Number {
    var code = cotType.length() >= 4 && cotType.find("a-") == 0 ? cotType.substring(2, 3) : "u";
    if (code.equals("f") || code.equals("a")) { return Toybox.Graphics.COLOR_BLUE; }
    if (code.equals("h") || code.equals("s") || code.equals("j") || code.equals("k")) { return Toybox.Graphics.COLOR_RED; }
    if (code.equals("n")) { return Toybox.Graphics.COLOR_GREEN; }
    return Toybox.Graphics.COLOR_YELLOW;
}

function incomingCircleRadius(metadata as Dictionary) as Float? {
    var radius = incomingCoordinateFloat(metadata.get("radius"));
    var shape = metadata.get("shape");
    var ellipse = shape instanceof Dictionary ? shape.get("ellipse") : null;
    if (ellipse instanceof Dictionary) {
        var major = incomingCoordinateFloat(ellipse.get("major"));
        var minor = incomingCoordinateFloat(ellipse.get("minor"));
        if (major != null && minor != null && major == minor) {
            radius = major;
        }
    }
    return radius != null && radius > 0 && radius <= 100000 ? radius : null;
}

function incomingPointSender(metadata as Dictionary) as String {
    if (!(metadata instanceof Dictionary)) { return ""; }
    var candidates = ["senderUID", "senderUid", "sender", "sourceUid", "sourceUID", "deviceUid", "deviceUID"];
    for (var i = 0; i < candidates.size(); i++) {
        var sender = metadata.get(candidates[i]);
        if (sender instanceof String && (sender as String).length() > 0) { return sender as String; }
    }
    var emergency = metadata.get("emergency");
    if (emergency instanceof Dictionary) {
        for (var j = 0; j < candidates.size(); j++) {
            var sender = emergency.get(candidates[j]);
            if (sender instanceof String && (sender as String).length() > 0) { return sender as String; }
        }
    }
    var link = metadata.get("link");
    if (link instanceof Dictionary) {
        var relation = link.get("relation");
        var uid = link.get("uid");
        if (relation instanceof String && uid instanceof String && !uid.toString().equals("")) {
            var relationName = (relation as String).toLower();
            if (relationName.equals("p-p") || relationName.equals("parent") || relationName.equals("p-c") || relationName.equals("child")) {
                return uid as String;
            }
        }
    }
    return "";
}

function incomingPointRevision(metadata as Dictionary) as String {
    if (!(metadata instanceof Dictionary)) { return ""; }
    var expected = ["time", "tStart", "start", "revision", "lastUpdated", "created", "updated"];
    for (var i = 0; i < expected.size(); i++) {
        var value = metadata.get(expected[i]);
        if (value instanceof String && (value as String).length() > 0) { return value as String; }
    }
    var emergency = metadata.get("emergency");
    if (emergency instanceof Dictionary) {
        for (var j = 0; j < expected.size(); j++) {
            var value = emergency.get(expected[j]);
            if (value instanceof String && (value as String).length() > 0) { return value as String; }
        }
    }
    return "";
}

function incomingPointSource(metadata as Dictionary) as String {
    if (!(metadata instanceof Dictionary)) { return "phone-relay"; }
    var source = metadata.get("__source");
    if (source == null) { source = metadata.get("source"); }
    if (source instanceof String && (source as String).length() > 0) { return source as String; }
    return "phone-relay";
}

function incomingPointStaleDeadline(metadata as Dictionary) as String {
    if (!(metadata instanceof Dictionary)) { return ""; }
    var stale = metadata.get("stale");
    if (stale == null) { stale = metadata.get("tStale"); }
    if (stale instanceof String) { return stale as String; }
    var emergency = metadata.get("emergency");
    if (emergency instanceof Dictionary) {
        var emergencyStale = emergency.get("stale");
        if (emergencyStale == null) { emergencyStale = emergency.get("tStale"); }
        if (emergencyStale instanceof String) { return emergencyStale as String; }
    }
    return "";
}

module RouteNavigation {
(:extendedCode)
function validCotUtcTimestamp(value) as Boolean {
    if (!(value instanceof String) || value.length() < 20 || value.length() > 40
            || !value.substring(value.length() - 1, value.length()).equals("Z")) { return false; }
    var digits = "0123456789";
    for (var index = 0; index < 19; index++) {
        var character = value.substring(index, index + 1);
        if (index == 4 || index == 7) {
            if (!character.equals("-")) { return false; }
        } else if (index == 10) {
            if (!character.equals("T")) { return false; }
        } else if (index == 13 || index == 16) {
            if (!character.equals(":")) { return false; }
        } else if (digits.find(character) == null) { return false; }
    }
    if (value.length() > 20) {
        if (value.length() < 22 || !value.substring(19, 20).equals(".")) { return false; }
        for (var index = 20; index < value.length() - 1; index++) {
            if (digits.find(value.substring(index, index + 1)) == null) { return false; }
        }
    }
    var year = value.substring(0, 4).toNumber();
    var month = value.substring(5, 7).toNumber();
    var day = value.substring(8, 10).toNumber();
    if (year < 1 || month < 1 || month > 12 || day < 1
            || value.substring(11, 13).toNumber() > 23 || value.substring(14, 16).toNumber() > 59
            || value.substring(17, 19).toNumber() > 59) { return false; }
    var days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    var maximum = days[month - 1];
    if (month == 2 && year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) { maximum++; }
    return day <= maximum;
}
}

function incomingPointCategory(cotType as String, metadata as Dictionary) as String {
    var candidates = ["category", "catg", "alertType", "type", "desc"];
    var emergency = metadata.get("emergency");
    if (emergency instanceof Dictionary) {
        for (var i = 0; i < candidates.size(); i++) {
            var nested = emergency.get(candidates[i]);
            if (nested instanceof String && (nested as String).length() > 0) { return nested as String; }
        }
    }
    if (emergency instanceof String && (emergency as String).length() > 0) {
        return emergency as String;
    }
    var topLevelCandidates = ["category", "catg", "alertType", "desc"];
    for (var j = 0; j < topLevelCandidates.size(); j++) {
        var value = metadata.get(topLevelCandidates[j]);
        if (value instanceof String && (value as String).length() > 0) { return value as String; }
    }
    if (cotType != null && cotType.find("b-a-o-") == 0 && cotType.length() > 6) {
        return cotType.substring(6, cotType.length());
    }
    return "";
}
