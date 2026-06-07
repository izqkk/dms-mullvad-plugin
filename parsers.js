.pragma library

// Parse the JSON output of `mullvad status -j` into a flat state object.
// Handles disconnected / connecting / connected / disconnecting / error states.
function parseStatus(jsonStr) {
    var out = {
        state: "unknown",
        country: "",
        city: "",
        ipv4: "",
        ipv6: "",
        hostname: "",
        entryHostname: "",
        mullvadExit: false,
        lockedDown: false,
        errorMsg: ""
    };
    if (!jsonStr || !jsonStr.trim())
        return out;
    var data;
    try {
        data = JSON.parse(jsonStr.trim());
    } catch (e) {
        return out;
    }
    out.state = data.state || "unknown";
    var d = data.details || {};
    // In the error state, `details` is the error cause object/string.
    if (out.state === "error") {
        if (typeof d === "string")
            out.errorMsg = d;
        else if (d && d.cause)
            out.errorMsg = typeof d.cause === "string" ? d.cause : JSON.stringify(d.cause);
        return out;
    }
    var loc = d.location || {};
    out.country = loc.country || "";
    out.city = loc.city || "";
    out.ipv4 = loc.ipv4 || "";
    out.ipv6 = loc.ipv6 || "";
    out.hostname = loc.hostname || "";
    out.entryHostname = loc.entry_hostname || "";
    out.mullvadExit = !!loc.mullvad_exit_ip;
    out.lockedDown = !!d.locked_down;
    return out;
}

// Parse `mullvad account get` plain-text output.
function parseAccount(text) {
    var out = { account: "", expires: "", device: "", daysLeft: null };
    if (!text)
        return out;
    var lines = text.split("\n");
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        var m;
        if ((m = line.match(/Mullvad account:\s*(.+?)\s*$/)))
            out.account = m[1];
        else if ((m = line.match(/Expires at:\s*(.+?)\s*$/)))
            out.expires = m[1];
        else if ((m = line.match(/Device name:\s*(.+?)\s*$/)))
            out.device = m[1];
    }
    if (out.expires) {
        // Expires string looks like "2026-06-25 17:51:06 +02:00"
        var iso = out.expires.replace(" ", "T").replace(/\s+([+-]\d\d:\d\d)$/, "$1");
        var when = Date.parse(iso);
        if (!isNaN(when)) {
            var diff = when - Date.now();
            out.daysLeft = Math.floor(diff / 86400000);
        }
    }
    return out;
}

// Parse a single "Setting: value" style line, returning true for on/allow/enabled.
function parseOnOff(text, positiveWords) {
    if (!text)
        return false;
    var lower = text.toLowerCase();
    for (var i = 0; i < positiveWords.length; i++) {
        if (lower.indexOf(positiveWords[i]) !== -1)
            return true;
    }
    return false;
}

// Parse `mullvad relay list` into a flat, searchable list of country and city
// entries. Server hostnames are counted but not listed individually to keep the
// picker manageable (matches the "basic" GUI location view).
function parseRelayList(text) {
    var entries = [];
    if (!text)
        return entries;
    var lines = text.split("\n");
    var currentCountry = null;
    var currentCity = null;
    for (var i = 0; i < lines.length; i++) {
        var raw = lines[i];
        if (!raw.trim())
            continue;
        var m;
        // Country: "Albania (al)" — starts at column 0
        if ((m = raw.match(/^(\S.*?)\s+\(([a-z]{2})\)\s*$/))) {
            currentCountry = {
                label: m[1],
                code: m[2],
                args: [m[2]],
                isCountry: true,
                country: m[1],
                cityCount: 0,
                relayCount: 0,
                search: (m[1] + " " + m[2]).toLowerCase()
            };
            entries.push(currentCountry);
            currentCity = null;
            continue;
        }
        // City: "\tTirana (tia) @ 41.3°N, 19.8°W" — one leading tab
        if ((m = raw.match(/^\t([^\t(][^(]*?)\s+\(([a-z]{3})\)\s*@/))) {
            if (!currentCountry)
                continue;
            currentCity = {
                label: m[1],
                code: m[2],
                args: [currentCountry.code, m[2]],
                isCountry: false,
                country: currentCountry.label,
                countryCode: currentCountry.code,
                relayCount: 0,
                search: (currentCountry.label + " " + m[1] + " " + currentCountry.code + " " + m[2]).toLowerCase()
            };
            entries.push(currentCity);
            currentCountry.cityCount += 1;
            continue;
        }
        // Server: "\t\tse-got-wg-001 (1.2.3.4) - hosted by ..." — two leading tabs
        if (raw.match(/^\t\t\S/)) {
            if (currentCountry)
                currentCountry.relayCount += 1;
            if (currentCity)
                currentCity.relayCount += 1;
        }
    }
    return entries;
}

// Human friendly label for a tunnel state.
function stateLabel(state) {
    switch (state) {
    case "connected":
        return "Connected";
    case "connecting":
        return "Connecting…";
    case "disconnecting":
        return "Disconnecting…";
    case "disconnected":
        return "Disconnected";
    case "error":
        return "Blocked";
    default:
        return "Unknown";
    }
}
