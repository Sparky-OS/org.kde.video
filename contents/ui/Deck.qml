import QtQuick
import QtMultimedia

import "Playlist.js" as Playlist

// Plays a queue of videos in a loop, a single video being a queue of one.
//
// Two layers take turns. While one is on screen, the other has the next entry open and
// paused on its first frame, so the switch at the end of a video is immediate. Changing
// one player's source instead shows black while the next file opens (#19).
//
// The back layer is hidden, not stacked underneath. On Sparky Stereo OS each VideoOutput
// showing 3D video has a stereo subsurface of its own, and a new one is always placed on
// top of the others, whatever the items' z. Stacked layers then hid the video on screen
// when a 3D video followed a 2D one. Hidden layers are correct everywhere; there, a switch
// to a 3D video still blinks while its stereo layer is set up.
Item {
    id: deck

    property bool muted: false
    property real rate: 1.0
    property bool shuffle: false

    // Read-only from outside; tests/tst_deck.qml inspects them.
    property var queue: []
    property int queueIndex: -1     // the entry on screen
    property int backIndex: -1      // the entry last opened in the back layer
    property int failuresInARow: 0  // stops a playlist of broken files from spinning
    property string playing: ""     // the URL on screen

    // A video was put on screen (again, for one played twice in a row). It may still
    // fail to open; a failure moves on to the next one.
    signal switched(string url)

    property VideoLayer front: layerA
    readonly property VideoLayer back: front === layerA ? layerB : layerA

    VideoLayer {
        id: layerA
        anchors.fill: parent
        visible: deck.front === layerA
        live: deck.front === layerA
        muted: deck.muted
        rate: deck.rate
        // A single video loops inside the player, which avoids reopening the file
        // (and the black flash that came with it) on every pass.
        loops: deck.queue.length > 1 ? 1 : MediaPlayer.Infinite
        onEnded: deck.ended(layerA)
        onFailed: errorString => deck.failed(layerA, errorString)
    }

    VideoLayer {
        id: layerB
        anchors.fill: parent
        visible: deck.front === layerB
        live: deck.front === layerB
        muted: deck.muted
        rate: deck.rate
        loops: deck.queue.length > 1 ? 1 : MediaPlayer.Infinite
        onEnded: deck.ended(layerB)
        onFailed: errorString => deck.failed(layerB, errorString)
    }

    function play(urls) {
        stop();
        queue = urls;
        if (queue.length === 0) {
            return;
        }
        queueIndex = 0;
        playing = String(queue[0]);
        // The back layer first: a file that fails at once can then be skipped.
        preloadAfter(0);
        front.player.source = queue[0];
        front.player.play();
        switched(playing);
    }

    function stop() {
        for (const layer of [layerA, layerB]) {
            layer.player.stop();
            layer.player.source = "";
        }
        queue = [];
        queueIndex = -1;
        backIndex = -1;
        failuresInARow = 0;
        playing = "";
        front = layerA;
    }

    // Opens the entry after `index` in the back layer, paused on its first frame.
    function preloadAfter(index) {
        if (queue.length < 2) {
            return;
        }
        const next = Playlist.following(queue, index, shuffle, undefined, playing);
        queue = next.queue;
        backIndex = next.index;
        back.player.source = queue[backIndex];
        back.player.pause();
    }

    // The back layer holds an entry that hasn't failed. It may still be opening: play()
    // then starts it as soon as it can.
    function backReady() {
        return backIndex >= 0 && !back.broken && String(back.player.source) !== "";
    }

    function ended(layer) {
        if (layer !== front || queue.length < 2) {
            return;
        }
        failuresInARow = 0;
        if (backReady()) {
            advance();
        } else {
            // Nothing to switch to (the next files were broken): play this one again,
            // and look for the next one again.
            front.player.position = 0;
            front.player.play();
            switched(playing);
            preloadAfter(backIndex);
        }
    }

    // Puts the back layer on screen and starts it, then preloads the entry after it.
    function advance() {
        const old = front;
        front = back;
        queueIndex = backIndex;
        playing = String(queue[queueIndex]);
        front.player.play();
        switched(playing);
        old.player.stop();
        preloadAfter(queueIndex);
    }

    function failed(layer, errorString) {
        console.warn("org.kde.video:", layer.player.source, errorString);
        if (queue.length < 2) {
            return;
        }
        const givingUp = ++failuresInARow >= queue.length;
        if (layer === front) {
            if (!givingUp && backReady()) {
                advance();
            }
        } else if (!givingUp) {
            preloadAfter(backIndex); // skip the broken entry
        }
        // Giving up on the back layer leaves the video on screen playing; when it
        // ends, ended() plays it again and tries the others once more.
    }
}
