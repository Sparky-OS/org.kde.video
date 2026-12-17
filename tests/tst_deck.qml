import QtQuick
import QtMultimedia
import QtTest

import "../contents/ui"

// The playlist player, with real (tiny) clips: the order, the switch between the two
// layers, broken files, and a single video.
TestCase {
    id: test
    name: "Deck"
    width: 32
    height: 18
    when: windowShown

    function clip(name) {
        return Qt.resolvedUrl("data/clips/" + name).toString();
    }

    Deck {
        id: deck
        anchors.fill: parent
        muted: true
        property var played: []
        onSwitched: url => played.push(url.substring(url.lastIndexOf("/") + 1))
    }

    function init() {
        deck.stop();
        deck.played = [];
    }

    function cleanup() {
        deck.stop();
    }

    function test_playsInOrderAndWraps() {
        deck.play([clip("red.webm"), clip("lime.webm"), clip("blue.webm")]);
        tryVerify(() => deck.played.length >= 5, 15000, "played " + deck.played);
        compare(deck.played.slice(0, 5), ["red.webm", "lime.webm", "blue.webm", "red.webm", "lime.webm"]);
        // the next one is already open, paused, in the other layer
        verify(deck.front !== deck.back);
        tryCompare(deck.back.player, "playbackState", MediaPlayer.PausedState, 2000);
        verify(String(deck.back.player.source) !== String(deck.front.player.source));
    }

    function test_skipsABrokenEntry() {
        deck.play([clip("red.webm"), clip("broken.webm"), clip("blue.webm")]);
        tryVerify(() => deck.played.length >= 4, 15000, "played " + deck.played);
        compare(deck.played.slice(0, 4), ["red.webm", "blue.webm", "red.webm", "blue.webm"]);
    }

    // Two broken files out of three used to leave the screen black for good: the
    // failure count ran out with a broken file in the back layer, which then went on screen.
    function test_keepsPlayingWhenMostEntriesAreBroken() {
        deck.play([clip("broken.webm"), clip("lime.webm"), clip("broken two.webm")]);
        tryVerify(() => deck.played.filter(p => p === "lime.webm").length >= 3, 15000, "played " + deck.played);
        compare(deck.front.player.playbackState, MediaPlayer.PlayingState);
        verify(deck.playing.endsWith("lime.webm"));
    }

    // An m3u whose first two files were moved: the third must still come on screen. Qt's
    // late InvalidMedia for a failed file used to land on the player already opening it.
    function test_reachesAGoodEntryAfterTwoMissing() {
        deck.play([clip("nope1.webm"), clip("nope2.webm"), clip("red.webm")]);
        tryVerify(() => deck.playing.endsWith("red.webm") && deck.front.player.playbackState === MediaPlayer.PlayingState, 5000,
                  "played " + deck.played);
        tryVerify(() => deck.played.filter(p => p === "red.webm").length >= 2, 10000, "played " + deck.played);
    }

    function test_reachesAGoodEntryAfterTwoBroken() {
        deck.play([clip("broken.webm"), clip("broken two.webm"), clip("red.webm")]);
        tryVerify(() => deck.played.filter(p => p === "red.webm").length >= 2, 10000, "played " + deck.played);
    }

    function test_givesUpOnAllBroken() {
        deck.play([clip("broken.webm"), clip("broken two.webm")]);
        tryVerify(() => deck.front.broken && deck.back.broken, 5000);
        wait(200);
        const settled = deck.failuresInARow;
        verify(settled <= 4, "tried " + settled + " times");
        wait(1500);
        compare(deck.failuresInARow, settled, "it must not spin");
    }

    function test_singleVideoLoopsInOnePlayer() {
        deck.play([clip("lime.webm")]);
        compare(deck.front.loops, MediaPlayer.Infinite);
        compare(String(deck.back.player.source), "");
        tryCompare(deck.front.player, "playbackState", MediaPlayer.PlayingState, 5000);
        wait(1500); // more than two passes of the 0.6 s clip
        compare(deck.front.player.playbackState, MediaPlayer.PlayingState);
        compare(deck.played, ["lime.webm"]);
    }
}
