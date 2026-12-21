import Toybox.Lang;
import Toybox.Position;
import Toybox.Time;
import Toybox.Time.Gregorian;

(:extendedCode)
function boundedRelayPliPayload(info, callSign, sharing as Boolean, current as Time.Moment) as Dictionary? {
    if (!sharing) { return {"sharing" => false}; }
    if (info == null || info.position == null || info.when == null
            || info.accuracy < Position.QUALITY_USABLE || !boundedRelayValidText(callSign, 64)) { return null; }
    var age = current.value() - info.when.value();
    if (age < 0 || age > 60) { return null; }
    var coordinates = info.position.toDegrees();
    var lat = coordinates[0];
    var lon = coordinates[1];
    if (!isIncomingCoordinateValue(lat) || !isIncomingCoordinateValue(lon)
            || lat != lat || lon != lon || lat < -90 || lat > 90 || lon < -180 || lon > 180
            || (lat == 0 && lon == 0)) { return null; }
    var utc = Gregorian.utcInfo(info.when, Time.FORMAT_SHORT);
    var timestamp = utc.year.format("%04d") + "-" + utc.month.format("%02d") + "-" + utc.day.format("%02d")
        + "T" + utc.hour.format("%02d") + ":" + utc.min.format("%02d") + ":" + utc.sec.format("%02d") + "Z";
    return {"sharing" => true, "lat" => lat, "lon" => lon, "time" => timestamp, "callSign" => callSign};
}

(:extendedCode)
function boundedRelayPliAuthorized(payload as Dictionary, info, callSign, sharing as Boolean,
        current as Time.Moment) as Boolean {
    var fresh = boundedRelayPliPayload(info, callSign, sharing, current);
    if (fresh == null || fresh.size() != payload.size()) { return false; }
    var keys = fresh.keys();
    for (var index = 0; index < keys.size(); index++) {
        var key = keys[index];
        if (!payload.hasKey(key)) { return false; }
        var expected = fresh.get(key);
        var actual = payload.get(key);
        if (expected instanceof String) {
            if (!(actual instanceof String) || !expected.equals(actual)) { return false; }
        } else if (expected != actual) {
            return false;
        }
    }
    return true;
}
