import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

module UserStatus {

(:extendedCode)
class UserSelfStatus {
    var client as TakClient;
    var ppe as Dictionary? = null;
    var lace as Dictionary? = null;
    var ppeEnabled as Boolean = false;
    var laceEnabled as Boolean = false;
    var restoreFailed as Boolean = false;

    function initialize(relay as TakClient) {
        client = relay;
        var stored = client.loadOfflineValue("userSelfStatus");
        if (stored == null) { return; }
        if (!(stored instanceof Dictionary)) {
            restoreFailed = true;
        } else {
            var data = stored as Dictionary;
            var savedPpe = data.get("ppe");
            var savedLace = data.get("lace");
            if (!(data.get("ppeEnabled") instanceof Boolean) || !(data.get("laceEnabled") instanceof Boolean)
                    || (savedPpe != null && !validPpe(savedPpe))
                    || (savedLace != null && !validLace(savedLace))
                    || (data.get("ppeEnabled") == true && savedPpe == null)
                    || (data.get("laceEnabled") == true && savedLace == null)) {
                restoreFailed = true;
            } else {
                ppe = savedPpe;
                lace = savedLace;
                ppeEnabled = data.get("ppeEnabled") as Boolean;
                laceEnabled = data.get("laceEnabled") as Boolean;
            }
        }
        if (restoreFailed) { System.println("TAK self status: stored status is invalid; refusing to overwrite"); }
        else { client.selfStatus.setLace(laceEnabled ? lace : null); }
    }

    function copy(value as Dictionary) as Dictionary {
        var result = {};
        var keys = value.keys();
        for (var i = 0; i < keys.size(); i++) { result.put(keys[i], value.get(keys[i])); }
        return result;
    }

    function timestamp() as String {
        var info = Gregorian.utcInfo(Time.now(), Time.FORMAT_SHORT);
        return info.year.format("%04d") + "-" + info.month.format("%02d") + "-" + info.day.format("%02d")
            + "T" + info.hour.format("%02d") + ":" + info.min.format("%02d") + ":" + info.sec.format("%02d") + "Z";
    }

    function validPpe(value) as Boolean {
        if (!(value instanceof Dictionary)) { return false; }
        var level = value.get("level");
        return level instanceof String && ["None", "MOPP 0", "MOPP 1", "MOPP 2", "MOPP 3", "MOPP 4"].indexOf(level) != -1
            && validTimestamp(value.get("savedAt"));
    }

    function validLace(value) as Boolean {
        if (!(value instanceof Dictionary)) { return false; }
        var levels = ["liquid", "ammo", "casualty", "equipment"];
        var choices = ["GREEN", "YELLOW", "RED", "BLACK"];
        for (var i = 0; i < levels.size(); i++) {
            var level = value.get(levels[i]);
            if (!(level instanceof String) || choices.indexOf(level) == -1) { return false; }
        }
        var counts = ["urgentWia", "priorityWia", "routineWia", "kia"];
        for (var j = 0; j < counts.size(); j++) {
            var count = value.get(counts[j]);
            if (!(count instanceof Number) || count < 0 || count > 99) { return false; }
        }
        var notes = ["liquidNeeds", "ammoDetails", "equipmentNotes"];
        for (var n = 0; n < notes.size(); n++) {
            var note = value.get(notes[n]);
            if (!(note instanceof String) || !validNote(note)) { return false; }
        }
        return validTimestamp(value.get("savedAt"));
    }

    function validNote(note as String) as Boolean {
        var chars = note.toCharArray();
        var units = 0;
        for (var i = 0; i < chars.size(); i++) {
            var code = chars[i].toNumber();
            if (code < 32 || (code >= 127 && code <= 159) || code == 0xfffe || code == 0xffff
                    || (code >= 0xd800 && code <= 0xdfff)) { return false; }
            units += code > 0xffff ? 2 : 1;
            if (units > 512) { return false; }
        }
        return true;
    }

    function validTimestamp(value) as Boolean {
        return value instanceof String && value.length() == 20 && RouteNavigation.validCotUtcTimestamp(value);
    }

    function newLaceDraft() as Dictionary {
        if (lace != null) { return copy(lace as Dictionary); }
        return {"liquid" => "UNSET", "ammo" => "UNSET", "casualty" => "UNSET", "equipment" => "UNSET",
            "urgentWia" => -1, "priorityWia" => -1, "routineWia" => -1, "kia" => -1,
            "liquidNeeds" => "", "ammoDetails" => "", "equipmentNotes" => ""};
    }

    function savePpe(level as String) as Boolean {
        var next = {"level" => level, "savedAt" => timestamp()};
        if (!validPpe(next)) { return false; }
        return persist(next, lace, ppeEnabled, laceEnabled);
    }

    function saveLace(draft as Dictionary) as Boolean {
        var next = copy(draft);
        next.put("savedAt", timestamp());
        if (!validLace(next)) { return false; }
        return persist(ppe, next, ppeEnabled, laceEnabled);
    }

    function setEnabled(kind as Symbol, enabled as Boolean) as Boolean {
        if (kind == :ppe && (!enabled || ppe != null)) { return persist(ppe, lace, enabled, laceEnabled); }
        if (kind == :lace && (!enabled || lace != null)) { return persist(ppe, lace, ppeEnabled, enabled); }
        return false;
    }

    function clear(kind as Symbol) as Boolean {
        if (kind == :ppe) { return persist(null, lace, false, laceEnabled); }
        if (kind == :lace) { return persist(ppe, null, ppeEnabled, false); }
        return false;
    }

    function persist(nextPpe as Dictionary?, nextLace as Dictionary?, nextPpeEnabled as Boolean,
            nextLaceEnabled as Boolean) as Boolean {
        if (restoreFailed) {
            System.println("TAK self status: unable to save because stored status is invalid");
            return false;
        }
        var data = {"ppe" => nextPpe, "lace" => nextLace,
            "ppeEnabled" => nextPpeEnabled, "laceEnabled" => nextLaceEnabled};
        if (!client.saveOfflineValue("userSelfStatus", data)) { return false; }
        ppe = nextPpe;
        lace = nextLace;
        ppeEnabled = nextPpeEnabled;
        laceEnabled = nextLaceEnabled;
        client.selfStatus.setLace(nextLaceEnabled ? nextLace : null);
        return true;
    }

    function snapshot() as Dictionary {
        return {"ppe" => ppeEnabled && ppe != null ? copy(ppe as Dictionary) : null,
            "lace" => laceEnabled && lace != null ? copy(lace as Dictionary) : null};
    }
}

}
