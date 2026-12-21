import Toybox.Lang;
import Toybox.Test;

(:test)
function boundedStatusSharesOnlyOptedInSavedValues(logger) as Boolean {
    var relay = new TestSelfStatusRelay();
    var status = new UserStatus.UserSelfStatus(relay);
    Test.assertEqual(boundedRelayStatusPayload(status).get("sharing"), false);
    Test.assert(status.savePpe("MOPP 2"));
    var draft = status.newLaceDraft();
    relay.completeLaceDraft(draft);
    draft.put("urgentWia", 2);
    draft.put("liquidNeeds", "private note");
    Test.assert(status.saveLace(draft));
    Test.assertEqual(boundedRelayStatusPayload(status).get("sharing"), false);
    Test.assert(status.setEnabled(:lace, true));
    var payload = boundedRelayStatusPayload(status);
    Test.assertEqual(payload.get("sharing"), true);
    Test.assert(boundedRelayStatusAuthorized(payload, status));
    Test.assert(payload.get("ppe") == null);
    var lace = payload.get("lace") as Dictionary;
    Test.assertEqual(lace.size(), 9);
    Test.assertEqual(lace.get("urgentWia"), 2);
    Test.assert(!lace.hasKey("liquidNeeds") && !lace.hasKey("ammoDetails") && !lace.hasKey("equipmentNotes"));
    draft.put("urgentWia", 9);
    Test.assertEqual(lace.get("urgentWia"), 2);
    Test.assert(boundedRelayStatusAuthorized(payload, status));
    Test.assert(status.saveLace(draft));
    Test.assert(!boundedRelayStatusAuthorized(payload, status));
    Test.assert(status.setEnabled(:ppe, true));
    payload = boundedRelayStatusPayload(status);
    Test.assertEqual((payload.get("ppe") as Dictionary).get("level"), "MOPP 2");
    Test.assert(status.setEnabled(:lace, false));
    payload = boundedRelayStatusPayload(status);
    Test.assert(payload.get("lace") == null);
    Test.assert(status.setEnabled(:ppe, false));
    var revoked = boundedRelayStatusPayload(status);
    Test.assertEqual(revoked.get("sharing"), false);
    Test.assert(boundedRelayStatusAuthorized(revoked, status));
    return true;
}

(:test)
function boundedStatusRejectsInvalidSavedState(logger) as Boolean {
    var relay = new TestSelfStatusRelay();
    relay.stored.put("userSelfStatus", {"ppeEnabled" => true, "laceEnabled" => false, "ppe" => null});
    var status = new UserStatus.UserSelfStatus(relay);
    Test.assert(status.restoreFailed);
    Test.assert(boundedRelayStatusPayload(status) == null);
    return true;
}
