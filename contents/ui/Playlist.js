.pragma library

// Qt 6 removed the QML Playlist type, so playlist handling lives here.
// Pure functions only, so tests/tst_playlist.qml can cover them.

function isPlaylist(url) {
    return /\.m3u8?$/i.test(String(url));
}

// Local file URL -> path, for display and for reading the file.
function toLocalPath(url) {
    var s = String(url);
    if (s.indexOf("file://") !== 0) {
        return s;
    }
    s = s.substring("file://".length);
    try {
        return decodeURIComponent(s);
    } catch (e) {
        return s; // already decoded, e.g. a literal '%' in "100% fun.mp4"
    }
}

// Parse m3u/m3u8 text into a list of URLs. Comment lines (#EXTM3U, #EXTINF...)
// and blank lines are skipped. Relative entries resolve against the playlist's
// own folder. Unlike the Plasma 5 version, paths may contain spaces.
function parseM3u(text, playlistUrl) {
    var base = String(playlistUrl);
    if (base.indexOf("file://") === 0) {
        // Config URLs are stored decoded ("my folder"), so re-encode the base;
        // otherwise a '#' or '?' in a folder name would end the path.
        base = "file://" + encodePath(toLocalPath(base));
    }
    base = base.substring(0, base.lastIndexOf("/") + 1);

    var urls = [];
    var lines = String(text).split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line === "" || line.charAt(0) === "#") {
            continue;
        }
        if (/^[a-z][a-z0-9+.-]*:\/\//i.test(line)) {
            urls.push(line); // already a URL
        } else if (line.charAt(0) === "/") {
            urls.push("file://" + encodePath(line));
        } else {
            urls.push(base + encodePath(line));
        }
    }
    return urls;
}

function encodePath(path) {
    return path.split("/").map(encodeURIComponent).join("/");
}

// Fisher-Yates. Returns a new array; random is injectable for tests.
function shuffled(list, random) {
    random = random || Math.random;
    var out = list.slice();
    for (var i = out.length - 1; i > 0; i--) {
        var j = Math.floor(random() * (i + 1));
        var tmp = out[i];
        out[i] = out[j];
        out[j] = tmp;
    }
    return out;
}

// The entry to play after `index`, and the queue to take it from: the next one, wrapping
// around. At the end of a shuffled queue a new order is drawn, which never starts with the
// video on screen (`avoid`, by default the entry at `index`). Returns {queue, index};
// random is injectable for tests.
function following(queue, index, shuffle, random, avoid) {
    var next = (index + 1) % queue.length;
    if (next !== 0 || !shuffle || queue.length < 2) {
        return { queue: queue, index: next };
    }
    if (avoid === undefined) {
        avoid = queue[index];
    }
    var order = shuffled(queue, random);
    if (order[0] === avoid) {
        order[0] = order[order.length - 1];
        order[order.length - 1] = avoid;
    }
    return { queue: order, index: 0 };
}

// Single-quote a string for /bin/sh.
function shellQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'";
}

// The video types the file dialog offers; shipped videos are found by the same list.
var videoSuffixes = ["mp4", "m4v", "mkv", "webm", "mov", "avi", "mpg", "mpeg", "ogv", "ogg", "flv"];

// The command that lists the videos packages install beside the system's wallpapers: the video files one
// folder inside each given wallpapers folder (/usr/share/wallpapers/NAME/clip.mkv), the folders Plasma's own
// Image wallpaper takes its pictures from. A folder that does not exist is skipped.
function shippedVideosCommand(folders) {
    var names = videoSuffixes.map(function (s) { return "-iname " + shellQuote("*." + s); }).join(" -o ");
    var paths = folders.map(function (f) { return shellQuote(toLocalPath(f)); }).join(" ");
    return "find -L " + paths + " -mindepth 2 -maxdepth 2 -type f \\( " + names + " \\) 2>/dev/null; true";
}

// A local path as the file dialog stores it in the config: decoded, with only '%', '#' and '?' escaped.
function fileUrl(path) {
    return "file://" + String(path).replace(/%/g, "%25").replace(/#/g, "%23").replace(/\?/g, "%3F");
}

// find's output -> the videos' URLs, sorted. A video is listed once per "NAME/file": the
// first one found wins, and find reads the user's own wallpapers folder first, the way
// Plasma itself prefers the user's copy of a wallpaper package.
function parseShippedVideos(text) {
    var seen = {};
    var urls = [];
    var lines = String(text).split("\n");
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        var key = line.split("/").slice(-2).join("/");
        if (line.charAt(0) === "/" && !seen[key]) {
            seen[key] = true;
            urls.push(fileUrl(line));
        }
    }
    return urls.sort();
}

// The index of the URL in urls that names the same file, or -1. The file dialog and
// fileUrl() don't escape the same characters (brackets, for one), so compare paths.
function indexOfFile(urls, url) {
    var path = toLocalPath(url);
    for (var i = 0; i < urls.length; i++) {
        if (toLocalPath(urls[i]) === path) {
            return i;
        }
    }
    return -1;
}

// "particles-sbs.mkv (stereo-wallpapers)": the file and the folder it was installed in.
function shippedVideoName(url) {
    var parts = toLocalPath(url).split("/");
    return parts[parts.length - 1] + " (" + parts[parts.length - 2] + ")";
}
