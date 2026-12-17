import QtQuick
import QtTest

import "../contents/ui"
import "../contents/ui/Playlist.js" as Playlist

// Finds shipped videos on disk through the same path the settings page uses.
TestCase {
    name: "ShippedVideos"

    ShippedVideos {
        id: finder
        // a missing folder is skipped, as ~/.local/share/wallpapers usually is
        folders: [Qt.resolvedUrl("data/wallpapers").toString(), Qt.resolvedUrl("data/does not exist").toString()]
    }

    SignalSpy {
        id: foundSpy
        target: finder
        signalName: "found"
    }

    function test_listsVideosOneFolderInside() {
        if (foundSpy.count === 0) {
            foundSpy.wait(5000);
        }
        const base = Playlist.toLocalPath(Qt.resolvedUrl("data/wallpapers").toString());
        // not top.mkv (no folder of its own), not deeper/far.webm (too deep), not notes.txt (no video)
        compare(foundSpy.signalArguments[0][0], [
            Playlist.fileUrl(base + "/a set/clip one.mkv"),
            Playlist.fileUrl(base + "/it's here/CLIP #2.WEBM")
        ]);
    }
}
