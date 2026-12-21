import Toybox.Lang;
import Toybox.Position;
import Toybox.Time;
import Toybox.Test;

(:test)
class BoundedPliFix {
    var position;
    var accuracy = Position.QUALITY_USABLE;
    var when;
    function initialize(latitude, longitude, seconds as Number) {
        position = new Position.Location({:latitude => latitude, :longitude => longitude, :format => :degrees});
        when = new Time.Moment(seconds);
    }
}

(:test)
class BoundedPliPolicyCapture extends BoundedUplinkCapture {
    var fix;
    var optedIn as Boolean = true;
    function initialize() { fix = new BoundedPliFix(38.0, -77.0, 1767312000); }
    function authorize(kind as String, data as Dictionary, current as Number) as Boolean {
        return kind.equals("pli") && boundedRelayPliAuthorized(data, fix, "WATCH", optedIn,
            new Time.Moment(1767312059 + current / 1000));
    }
}

(:test)
function boundedPliRequiresOptInAndFreshUsableWatchFix(logger) as Boolean {
    var current = new Time.Moment(1767312060);
    var fix = new BoundedPliFix(38.0, -77.0, 1767312000);
    var payload = boundedRelayPliPayload(fix, "WATCH", true, current);
    Test.assert(payload != null);
    Test.assertEqual(payload.get("time"), "2026-01-02T00:00:00Z");
    Test.assert(boundedRelayPliAuthorized(payload, fix, "WATCH", true, current));
    Test.assert(boundedRelayPliPayload(fix, "WATCH", true, new Time.Moment(1767312061)) == null);
    Test.assert(!boundedRelayPliAuthorized(payload, fix, "WATCH", false, current));
    Test.assert(!boundedRelayPliAuthorized(payload, fix, "CHANGED", true, current));
    fix.when = new Time.Moment(1767312061);
    Test.assert(boundedRelayPliPayload(fix, "WATCH", true, current) == null);
    fix.when = new Time.Moment(1767312060);
    fix.accuracy = Position.QUALITY_POOR;
    Test.assert(boundedRelayPliPayload(fix, "WATCH", true, current) == null);
    Test.assertEqual(boundedRelayPliPayload(null, null, false, current).get("sharing"), false);
    Test.assert(boundedRelayPliPayload(fix, "bad\nname", true, current) == null);
    return true;
}

(:test)
function boundedPliRejectsNoFixPlaceholder(logger) as Boolean {
    var current = new Time.Moment(1767312000);
    var fix = new BoundedPliFix(0.0, 0.0, 1767312000);
    Test.assert(boundedRelayPliPayload(fix, "WATCH", true, current) == null);
    return true;
}

(:test)
function boundedPliStopsRetryWhenFixExpires(logger) as Boolean {
    var phone = new BoundedControllerCapture();
    var controller = phone.controller();
    Test.assert(controller.start("session-1", "watch-1", 0));
    controller.receive(phone.statusFrame(1, "session-1"), 0);
    var policy = new BoundedPliPolicyCapture();
    var uplink = policy.newUplink(controller);
    var payload = boundedRelayPliPayload(policy.fix, "WATCH", true, new Time.Moment(1767312059));
    Test.assert(uplink.submit("pli", payload));
    policy.time = 2000;
    uplink.tick(policy.time);
    Test.assertEqual(uplink.state, :failed);
    Test.assertEqual(policy.sent.size(), 1);
    Test.assertEqual(policy.aborts, 1);
    return true;
}
