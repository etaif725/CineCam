// Posts a CineCam bug report after the player recorded a session, stopped it,
// and pressed Send report. Watch mode stays in the background and sends that
// recording while the player stays in the game.

var fso = new ActiveXObject("Scripting.FileSystemObject");
var here = fso.GetParentFolderName(WScript.ScriptFullName);

function quit(code) {
    WScript.Quit(code);
}

function say(text) {
    WScript.Echo(text);
}

function readUtf8(path) {
    var stream = new ActiveXObject("ADODB.Stream");
    stream.Type = 2;
    stream.Charset = "utf-8";
    stream.Open();
    stream.LoadFromFile(path);
    var text = stream.ReadText();
    stream.Close();
    if (text.length && text.charCodeAt(0) === 0xFEFF) {
        text = text.substring(1);
    }
    return text;
}

function writeUtf8(path, text) {
    var stream = new ActiveXObject("ADODB.Stream");
    stream.Type = 2;
    stream.Charset = "utf-8";
    stream.Open();
    stream.WriteText(text);
    stream.Position = 0;
    stream.Type = 1;
    stream.Position = 3;
    var binary = stream.Read();
    stream.Close();
    var out = new ActiveXObject("ADODB.Stream");
    out.Type = 1;
    out.Open();
    out.Write(binary);
    out.SaveToFile(path, 2);
    out.Close();
}

function utf8Binary(text) {
    var stream = new ActiveXObject("ADODB.Stream");
    stream.Type = 2;
    stream.Charset = "utf-8";
    stream.Open();
    stream.WriteText(text);
    stream.Position = 0;
    stream.Type = 1;
    stream.Position = 3;
    var binary = stream.Read();
    stream.Close();
    return binary;
}

function utf8Bytes(text) {
    var bytes = [];
    var i, c, c2, cp;
    for (i = 0; i < text.length; i++) {
        c = text.charCodeAt(i);
        if (c < 0x80) {
            bytes.push(c);
        } else if (c < 0x800) {
            bytes.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
        } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
            c2 = text.charCodeAt(++i);
            cp = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
            bytes.push(
                0xF0 | (cp >> 18),
                0x80 | ((cp >> 12) & 0x3F),
                0x80 | ((cp >> 6) & 0x3F),
                0x80 | (cp & 0x3F)
            );
        } else {
            bytes.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
        }
    }
    return bytes;
}

function rotr(value, bits) {
    return (value >>> bits) | (value << (32 - bits));
}

function sha256Hex(text) {
    var k = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ];
    var h = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
    var bytes = utf8Bytes(text);
    var bitLen = bytes.length * 8;
    bytes.push(0x80);
    while ((bytes.length % 64) !== 56) {
        bytes.push(0);
    }
    var i;
    for (i = 7; i >= 0; i--) {
        bytes.push((bitLen / Math.pow(2, i * 8)) & 0xFF);
    }
    var w = new Array(64);
    var offset, t, a, b, c, d, e, f, g, hh, s0, s1, ch, maj, temp1, temp2;
    for (offset = 0; offset < bytes.length; offset += 64) {
        for (t = 0; t < 16; t++) {
            w[t] = (bytes[offset + t * 4] << 24) | (bytes[offset + t * 4 + 1] << 16) | (bytes[offset + t * 4 + 2] << 8) | bytes[offset + t * 4 + 3];
        }
        for (t = 16; t < 64; t++) {
            s0 = rotr(w[t - 15], 7) ^ rotr(w[t - 15], 18) ^ (w[t - 15] >>> 3);
            s1 = rotr(w[t - 2], 17) ^ rotr(w[t - 2], 19) ^ (w[t - 2] >>> 10);
            w[t] = (w[t - 16] + s0 + w[t - 7] + s1) | 0;
        }
        a = h[0]; b = h[1]; c = h[2]; d = h[3]; e = h[4]; f = h[5]; g = h[6]; hh = h[7];
        for (t = 0; t < 64; t++) {
            s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            ch = (e & f) ^ ((~e) & g);
            temp1 = (hh + s1 + ch + k[t] + w[t]) | 0;
            s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            maj = (a & b) ^ (a & c) ^ (b & c);
            temp2 = (s0 + maj) | 0;
            hh = g; g = f; f = e; e = (d + temp1) | 0;
            d = c; c = b; b = a; a = (temp1 + temp2) | 0;
        }
        h[0] = (h[0] + a) | 0;
        h[1] = (h[1] + b) | 0;
        h[2] = (h[2] + c) | 0;
        h[3] = (h[3] + d) | 0;
        h[4] = (h[4] + e) | 0;
        h[5] = (h[5] + f) | 0;
        h[6] = (h[6] + g) | 0;
        h[7] = (h[7] + hh) | 0;
    }
    var hex = "";
    for (i = 0; i < 8; i++) {
        hex += ("00000000" + (h[i] >>> 0).toString(16)).slice(-8);
    }
    return hex;
}

function skipSpace(state) {
    while (state.i < state.s.length) {
        var c = state.s.charAt(state.i);
        if (c === " " || c === "\t" || c === "\n" || c === "\r") {
            state.i++;
        } else {
            break;
        }
    }
}

function parseString(state) {
    var out = "";
    state.i++;
    while (state.i < state.s.length) {
        var c = state.s.charAt(state.i++);
        if (c === '"') {
            return out;
        }
        if (c === "\\") {
            if (state.i >= state.s.length) {
                throw new Error("bad json");
            }
            var e = state.s.charAt(state.i++);
            if (e === '"' || e === "\\" || e === "/") {
                out += e;
            } else if (e === "b") {
                out += "\b";
            } else if (e === "f") {
                out += "\f";
            } else if (e === "n") {
                out += "\n";
            } else if (e === "r") {
                out += "\r";
            } else if (e === "t") {
                out += "\t";
            } else if (e === "u") {
                var hex = state.s.substr(state.i, 4);
                if (!/^[0-9a-fA-F]{4}$/.test(hex)) {
                    throw new Error("bad json");
                }
                out += String.fromCharCode(parseInt(hex, 16));
                state.i += 4;
            } else {
                throw new Error("bad json");
            }
        } else {
            out += c;
        }
    }
    throw new Error("bad json");
}

function parseNumber(state) {
    var start = state.i;
    if (state.s.charAt(state.i) === "-") {
        state.i++;
    }
    while (state.i < state.s.length && state.s.charAt(state.i) >= "0" && state.s.charAt(state.i) <= "9") {
        state.i++;
    }
    if (state.s.charAt(state.i) === ".") {
        state.i++;
        while (state.i < state.s.length && state.s.charAt(state.i) >= "0" && state.s.charAt(state.i) <= "9") {
            state.i++;
        }
    }
    var next = state.s.charAt(state.i);
    if (next === "e" || next === "E") {
        state.i++;
        next = state.s.charAt(state.i);
        if (next === "+" || next === "-") {
            state.i++;
        }
        while (state.i < state.s.length && state.s.charAt(state.i) >= "0" && state.s.charAt(state.i) <= "9") {
            state.i++;
        }
    }
    return Number(state.s.substring(start, state.i));
}

function parseValue(state) {
    skipSpace(state);
    if (state.i >= state.s.length) {
        throw new Error("bad json");
    }
    var c = state.s.charAt(state.i);
    if (c === "{") {
        return parseObject(state);
    }
    if (c === "[") {
        return parseArray(state);
    }
    if (c === '"') {
        return parseString(state);
    }
    if (c === "-" || (c >= "0" && c <= "9")) {
        return parseNumber(state);
    }
    if (state.s.substr(state.i, 4) === "true") {
        state.i += 4;
        return true;
    }
    if (state.s.substr(state.i, 5) === "false") {
        state.i += 5;
        return false;
    }
    if (state.s.substr(state.i, 4) === "null") {
        state.i += 4;
        return null;
    }
    throw new Error("bad json");
}

function parseObject(state) {
    var obj = {};
    state.i++;
    skipSpace(state);
    if (state.s.charAt(state.i) === "}") {
        state.i++;
        return obj;
    }
    while (state.i < state.s.length) {
        skipSpace(state);
        if (state.s.charAt(state.i) !== '"') {
            throw new Error("bad json");
        }
        var key = parseString(state);
        skipSpace(state);
        if (state.s.charAt(state.i) !== ":") {
            throw new Error("bad json");
        }
        state.i++;
        obj[key] = parseValue(state);
        skipSpace(state);
        var c = state.s.charAt(state.i++);
        if (c === "}") {
            return obj;
        }
        if (c !== ",") {
            throw new Error("bad json");
        }
    }
    throw new Error("bad json");
}

function parseArray(state) {
    var arr = [];
    state.i++;
    skipSpace(state);
    if (state.s.charAt(state.i) === "]") {
        state.i++;
        return arr;
    }
    while (state.i < state.s.length) {
        arr.push(parseValue(state));
        skipSpace(state);
        var c = state.s.charAt(state.i++);
        if (c === "]") {
            return arr;
        }
        if (c !== ",") {
            throw new Error("bad json");
        }
    }
    throw new Error("bad json");
}

function parseJson(text) {
    var state = { s: String(text), i: 0 };
    var value = parseValue(state);
    skipSpace(state);
    if (state.i !== state.s.length) {
        throw new Error("bad json");
    }
    return value;
}

function isArray(value) {
    return Object.prototype.toString.call(value) === "[object Array]";
}

function jsonString(text) {
    var out = '"';
    var i, c, code, hex;
    for (i = 0; i < text.length; i++) {
        c = text.charAt(i);
        code = text.charCodeAt(i);
        if (code === 8) {
            out += "\\b";
        } else if (code === 9) {
            out += "\\t";
        } else if (code === 10) {
            out += "\\n";
        } else if (code === 12) {
            out += "\\f";
        } else if (code === 13) {
            out += "\\r";
        } else if (c === '"') {
            out += '\\"';
        } else if (c === "\\") {
            out += "\\\\";
        } else if (code < 32) {
            hex = ("0000" + code.toString(16)).slice(-4);
            out += "\\u" + hex;
        } else {
            out += c;
        }
    }
    return out + '"';
}

function canonicalNumber(value) {
    if (Math.floor(value) === value && Math.abs(value) <= 9007199254740991) {
        return String(value < 0 ? Math.ceil(value) : Math.floor(value));
    }
    return String(value);
}

function canonicalJson(value) {
    if (value === null || typeof value === "undefined") {
        return "null";
    }
    if (value === true) {
        return "true";
    }
    if (value === false) {
        return "false";
    }
    if (typeof value === "number") {
        if (!isFinite(value)) {
            return "null";
        }
        return canonicalNumber(value);
    }
    if (typeof value === "string") {
        return jsonString(value);
    }
    if (isArray(value)) {
        var items = [];
        var i;
        for (i = 0; i < value.length; i++) {
            items.push(canonicalJson(value[i]));
        }
        return "[" + items.join(",") + "]";
    }
    var keys = [];
    var key;
    for (key in value) {
        if (Object.prototype.hasOwnProperty.call(value, key)) {
            keys.push(key);
        }
    }
    keys.sort();
    var parts = [];
    for (i = 0; i < keys.length; i++) {
        parts.push(jsonString(keys[i]) + ":" + canonicalJson(value[keys[i]]));
    }
    return "{" + parts.join(",") + "}";
}

function prettyJson(value, indent) {
    indent = indent || "";
    var next = indent + "  ";
    if (value === null || typeof value === "undefined") {
        return "null";
    }
    if (value === true || value === false || typeof value === "number") {
        return canonicalJson(value);
    }
    if (typeof value === "string") {
        return jsonString(value);
    }
    var i, parts, keys, key;
    if (isArray(value)) {
        if (!value.length) {
            return "[]";
        }
        parts = [];
        for (i = 0; i < value.length; i++) {
            parts.push(next + prettyJson(value[i], next));
        }
        return "[\n" + parts.join(",\n") + "\n" + indent + "]";
    }
    keys = [];
    for (key in value) {
        if (Object.prototype.hasOwnProperty.call(value, key)) {
            keys.push(key);
        }
    }
    if (!keys.length) {
        return "{}";
    }
    parts = [];
    for (i = 0; i < keys.length; i++) {
        parts.push(next + jsonString(keys[i]) + ": " + prettyJson(value[keys[i]], next));
    }
    return "{\n" + parts.join(",\n") + "\n" + indent + "}";
}

function addUnique(list, value) {
    var i;
    for (i = 0; i < list.length; i++) {
        if (list[i] === value) {
            return;
        }
    }
    list.push(value);
}

function searchVise(folder, depth, maxDepth, found) {
    if (!folder || depth > maxDepth) {
        return;
    }
    var files, subs, file, sub;
    try {
        files = new Enumerator(folder.Files);
        for (; !files.atEnd(); files.moveNext()) {
            file = files.item();
            if (String(file.Name).toLowerCase() === "vise_core.dll") {
                addUnique(found, fso.BuildPath(folder.Path, "scripts"));
            }
        }
    } catch (err) {}
    if (depth === maxDepth) {
        return;
    }
    try {
        subs = new Enumerator(folder.SubFolders);
        for (; !subs.atEnd(); subs.moveNext()) {
            sub = subs.item();
            if (String(sub.Name).toLowerCase() === "windows") {
                continue;
            }
            searchVise(sub, depth + 1, maxDepth, found);
        }
    } catch (err2) {}
}

function findViseScripts() {
    var found = [];
    var seen = {};
    var roots = [];
    var localApp = "";
    try {
        localApp = new ActiveXObject("WScript.Shell").ExpandEnvironmentStrings("%LOCALAPPDATA%");
    } catch (err) {}
    if (localApp && localApp !== "%LOCALAPPDATA%" && fso.FolderExists(localApp)) {
        roots.push(localApp);
    }
    var drives = new Enumerator(fso.Drives);
    var drive;
    for (; !drives.atEnd(); drives.moveNext()) {
        drive = drives.item();
        try {
            if (drive.IsReady) {
                roots.push(drive.Path + "\\");
            }
        } catch (err2) {}
    }
    var i, root, key;
    for (i = 0; i < roots.length; i++) {
        root = roots[i];
        key = String(root).replace(/\\+$/, "").toLowerCase();
        if (seen[key]) {
            continue;
        }
        seen[key] = true;
        try {
            searchVise(fso.GetFolder(root), 0, 4, found);
        } catch (err3) {}
    }
    return found;
}

function readShareUrl() {
    var path = fso.BuildPath(here, "install_share.json");
    if (!fso.FileExists(path)) {
        return "";
    }
    try {
        var cfg = parseJson(readUtf8(path));
        return String(cfg.share_url || "");
    } catch (err) {
        return "";
    }
}

function httpPost(url, body) {
    var xhr = new ActiveXObject("WinHttp.WinHttpRequest.5.1");
    xhr.Open("POST", url, false);
    try {
        xhr.Option(9) = 0x2800;
    } catch (err) {}
    xhr.SetRequestHeader("Content-Type", "application/json; charset=utf-8");
    if (body === "") {
        xhr.Send("{}");
    } else {
        xhr.Send(utf8Binary(body));
    }
    return { status: xhr.Status, text: String(xhr.ResponseText || "") };
}

function asList(value) {
    if (isArray(value)) {
        return value;
    }
    if (value && typeof value === "object") {
        var key;
        for (key in value) {
            if (Object.prototype.hasOwnProperty.call(value, key)) {
                return value;
            }
        }
        return [];
    }
    return [];
}

function normalizeReport(report) {
    if (!report || typeof report !== "object") {
        return report;
    }
    report.samples = asList(report.samples);
    report.events = asList(report.events);
    report.errors = asList(report.errors);
    if (report.diagnostics) {
        report.timeline = asList(report.timeline);
    }
    if (report.report_schema === 3) {
        report.changes = asList(report.changes);
    }
    return report;
}

function errorCount(report) {
    if (!report || !isArray(report.errors)) {
        return 0;
    }
    return report.errors.length;
}

function settingsFile(target) {
    return fso.BuildPath(fso.BuildPath(target, ".data"), "cinecam.json");
}

function sentFile(target) {
    return fso.BuildPath(fso.BuildPath(target, ".data"), "cinecam_report_sent.txt");
}

function reportKey(report) {
    return String(report.submitted_at || "") + "|" + String(report.started_at || "") + "|" + String(report.session_seconds || "");
}

function alreadySent(target, key) {
    var path = sentFile(target);
    if (!fso.FileExists(path)) {
        return false;
    }
    try {
        return readUtf8(path).replace(/^\s+|\s+$/g, "") === key;
    } catch (err) {
        return false;
    }
}

function postReport(report) {
    var base = readShareUrl().replace(/\/+$/, "");
    if (!base) {
        return false;
    }
    var canonical = canonicalJson(report);
    if (report.report_schema === 3 && utf8Bytes(canonical).length > 48000) {
        return false;
    }
    var ticketRes = httpPost(base + "/token", "");
    if (ticketRes.status < 200 || ticketRes.status >= 300) {
        return false;
    }
    var ticket = parseJson(ticketRes.text);
    if (!ticket.token || !ticket.exp) {
        return false;
    }
    var exp = parseInt(ticket.exp, 10);
    var hash = sha256Hex(String(ticket.token) + "\n" + String(exp) + "\n" + canonical);
    var payload = '{"token":"' + String(ticket.token) + '","exp":' + String(exp) + ',"hash":"' + hash + '","report":' + canonical + "}";
    var sendRes = httpPost(base + "/bug", payload);
    return sendRes.status >= 200 && sendRes.status < 300;
}

function readQueued(target) {
    var settings = settingsFile(target);
    if (!fso.FileExists(settings)) {
        return null;
    }
    var store = parseJson(readUtf8(settings));
    if (!store || store.bug_send !== true || !store.bug_report) {
        return null;
    }
    return normalizeReport(store.bug_report);
}

function sendQueued(target) {
    var report = readQueued(target);
    if (!report) {
        return false;
    }
    var key = reportKey(report);
    if (alreadySent(target, key)) {
        return true;
    }
    if (!postReport(report)) {
        return false;
    }
    writeUtf8(sentFile(target), key + "\n");
    return true;
}

function readStamp() {
    var path = fso.BuildPath(here, "stamp.txt");
    if (!fso.FileExists(path)) {
        return "";
    }
    try {
        return readUtf8(path).replace(/^\s+|\s+$/g, "");
    } catch (err) {
        return "";
    }
}

function lockFresh(path) {
    if (!fso.FileExists(path)) {
        return false;
    }
    try {
        var age = (new Date() - fso.GetFile(path).DateLastModified) / 1000;
        return age >= 0 && age < 8;
    } catch (err) {
        return false;
    }
}

function watchReports(target) {
    var lockPath = fso.BuildPath(here, "watch.lock");
    var stamp = readStamp();
    // Uninstall may have removed the stamp while Windows was starting this helper.
    if (!stamp) {
        return;
    }
    var waited = 0;
    while (lockFresh(lockPath) && waited < 12) {
        WScript.Sleep(1000);
        waited++;
        if (readStamp() !== stamp) {
            return;
        }
    }
    if (lockFresh(lockPath)) {
        return;
    }
    while (true) {
        if (readStamp() !== stamp) {
            try {
                if (fso.FileExists(lockPath)) {
                    fso.DeleteFile(lockPath);
                }
            } catch (err) {}
            return;
        }
        writeUtf8(lockPath, "watching\n");
        var sent = false;
        var queued = false;
        try {
            queued = readQueued(target) !== null;
            sent = sendQueued(target);
        } catch (err2) {}
        WScript.Sleep(queued && !sent ? 15000 : 1000);
    }
}

function main() {
    if (sha256Hex("") !== "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855") {
        say("The report sender could not start.");
        quit(1);
    }

    var mode = "";
    var target = "";
    if (WScript.Arguments.Unnamed.Length > 0) {
        mode = String(WScript.Arguments.Unnamed.Item(0) || "");
    }
    if (mode === "watch") {
        if (WScript.Arguments.Unnamed.Length > 1) {
            target = String(WScript.Arguments.Unnamed.Item(1) || "");
        }
        if (!target) {
            quit(1);
        }
        watchReports(target);
        quit(0);
    }

    say("");
    say("CineCam bug report");
    say("Nothing is sent unless you recorded a session, stopped it, and pressed Send report.");
    say("");

    if (mode && mode !== "watch") {
        target = mode;
    }
    if (!target) {
        var found = findViseScripts();
        if (found.length === 1) {
            target = found[0];
        } else if (found.length > 1) {
            say("More than one VISE scripts folder was found. Pass the scripts folder.");
            quit(1);
        } else {
            say("VISE scripts folder was not found. Pass the scripts folder.");
            quit(1);
        }
    }

    var settings = settingsFile(target);
    if (!fso.FileExists(settings)) {
        say("No CineCam settings file was found. Open F2 > Settings > Help > Bug report in the game.");
        quit(1);
    }

    var report;
    try {
        report = readQueued(target);
    } catch (err) {
        say("The CineCam settings file could not be read. Nothing was sent.");
        quit(1);
    }

    if (!report) {
        say("No bug report is waiting. Open F2 > Settings > Help > Bug report. Record a session, stop it, then press Send report.");
        quit(0);
    }

    say("Version: " + String(report.version || ""));
    say("Camera: " + String(report.preset_name || ""));
    say("Session: " + String(report.session_seconds || 0) + " seconds");
    if (report.diagnostics) {
        say("Frames observed: " + String(report.diagnostics.frames || 0));
        say("Diagnostic frames saved: " + String(report.timeline.length));
    }
    if (report.report_schema === 3) {
        say("Feature changes saved: " + String(report.changes.length));
        say("Feature changes dropped: " + String(report.diagnostics.trimmed_changes || 0));
    }
    say("Errors logged: " + String(errorCount(report)));
    say("");
    say("Sending the saved settings and recorded feature diagnostics.");

    try {
        if (!sendQueued(target)) {
            throw new Error("send");
        }
    } catch (err3) {
        say("The report is still queued. The installed helper will retry automatically.");
        quit(1);
    }

    say("Thank you. The bug report was sent.");
}

main();
