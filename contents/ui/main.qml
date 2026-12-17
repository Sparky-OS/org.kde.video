import QtQuick
import QtMultimedia
import org.kde.plasma.plasmoid

import "Playlist.js" as Playlist

WallpaperItem {
    id: root

    // Config keys are unchanged from the Plasma 5 version, so existing settings carry over.
    readonly property string videoUrl: configuration.Video
    readonly property bool shuffle: configuration.Shuffle
    readonly property bool isPlaylist: Playlist.isPlaylist(videoUrl)

    // What plays, in order: a single video is a queue of one.
    property var queue: []
    property int queueIndex: -1     // the entry on screen
    property int failuresInARow: 0  // stops a playlist of broken files from spinning

    // Two players take turns. While one is on screen, the other has the next
    // playlist entry open and paused on its first frame, so the switch at the end
    // of a video is immediate. Changing one player's source instead shows black
    // while the next file opens (#19).
    property VideoLayer front: layerA
    readonly property VideoLayer back: front === layerA ? layerB : layerA
    property int backIndex: -1      // the entry the back player holds

    onVideoUrlChanged: Qt.callLater(load)
    onShuffleChanged: if (isPlaylist) Qt.callLater(load)
    Component.onCompleted: Qt.callLater(load)

    VideoLayer {
        id: layerA
        anchors.fill: parent
        visible: root.front === layerA
        muted: root.configuration.Muted
        rate: root.configuration.Rate
        // A single video loops inside the player, which avoids reopening the file
        // (and the black flash that came with it) on every pass.
        loops: root.queue.length > 1 ? 1 : MediaPlayer.Infinite
        onEnded: root.ended(layerA)
        onFailed: errorString => root.failed(layerA, errorString)
    }

    VideoLayer {
        id: layerB
        anchors.fill: parent
        visible: root.front === layerB
        muted: root.configuration.Muted
        rate: root.configuration.Rate
        loops: root.queue.length > 1 ? 1 : MediaPlayer.Infinite
        onEnded: root.ended(layerB)
        onFailed: errorString => root.failed(layerB, errorString)
    }

    Loader {
        id: m3uReader
        active: root.isPlaylist
        source: "M3uReader.qml"
        onLoaded: item.read(root.videoUrl)
        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn("org.kde.video: playlists need the org.kde.plasma.plasma5support QML module");
            }
        }
    }

    Connections {
        target: m3uReader.item
        function onFinished(playlistUrl, text) {
            if (playlistUrl !== root.videoUrl) {
                return; // the setting changed while we were reading
            }
            const urls = Playlist.parseM3u(text, playlistUrl);
            root.start(root.shuffle ? Playlist.shuffled(urls) : urls);
        }
        function onFailed(playlistUrl, message) {
            console.warn("org.kde.video: cannot read playlist", playlistUrl, message);
        }
    }

    function load() {
        layerA.player.stop();
        layerB.player.stop();
        queue = [];
        queueIndex = -1;
        backIndex = -1;
        failuresInARow = 0;
        front = layerA;

        if (videoUrl === "") {
            layerA.player.source = "";
            layerB.player.source = "";
        } else if (isPlaylist) {
            // If the Loader isn't ready yet, its onLoaded does the read. A repeat
            // read of the same file while one is pending is a no-op in DataSource.
            if (m3uReader.item) {
                m3uReader.item.read(videoUrl);
            }
        } else {
            start([videoUrl]);
        }
    }

    function start(urls) {
        queue = urls;
        if (queue.length === 0) {
            return;
        }
        queueIndex = 0;
        front.player.source = queue[0];
        front.player.play();
        preloadAfter(0);
    }

    // Opens the entry after `index` in the back player, paused on its first frame.
    function preloadAfter(index) {
        if (queue.length < 2) {
            back.player.source = "";
            backIndex = -1;
            return;
        }
        const next = Playlist.following(queue, index, shuffle);
        queue = next.queue;
        backIndex = next.index;
        back.player.source = queue[backIndex];
        back.player.pause();
    }

    function ended(layer) {
        if (layer === front && queue.length > 1) {
            failuresInARow = 0;
            advance();
        }
    }

    // Puts the back player on screen and starts it, then preloads the entry after it.
    function advance() {
        const old = front;
        front = back;
        queueIndex = backIndex;
        front.player.play();
        old.player.stop();
        preloadAfter(queueIndex);
    }

    function failed(layer, errorString) {
        console.warn("org.kde.video:", layer.player.source, errorString);
        if (queue.length < 2 || ++failuresInARow >= queue.length) {
            return;
        }
        if (layer === front) {
            advance();
        } else {
            preloadAfter(backIndex); // skip the broken entry
        }
    }
}

/* Advice: */
// Q: How to debug this beautiful thing?
// A: Watch plasmashell's log while you change settings:
//    journalctl --user -u plasma-plasmashell -f
