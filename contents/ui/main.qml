import QtQuick
import org.kde.plasma.plasmoid

import "Playlist.js" as Playlist

WallpaperItem {
    id: root

    // Config keys are unchanged from the Plasma 5 version, so existing settings carry over.
    readonly property string videoUrl: configuration.Video
    readonly property bool shuffle: configuration.Shuffle
    readonly property bool isPlaylist: Playlist.isPlaylist(videoUrl)

    onVideoUrlChanged: Qt.callLater(load)
    onShuffleChanged: if (isPlaylist) Qt.callLater(load)
    Component.onCompleted: Qt.callLater(load)

    Deck {
        id: deck
        anchors.fill: parent
        muted: root.configuration.Muted
        rate: root.configuration.Rate
        shuffle: root.shuffle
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
            deck.play(root.shuffle ? Playlist.shuffled(urls) : urls);
        }
        function onFailed(playlistUrl, message) {
            console.warn("org.kde.video: cannot read playlist", playlistUrl, message);
        }
    }

    function load() {
        deck.stop();
        if (isPlaylist) {
            // If the Loader isn't ready yet, its onLoaded does the read. A repeat
            // read of the same file while one is pending is a no-op in DataSource.
            if (m3uReader.item) {
                m3uReader.item.read(videoUrl);
            }
        } else if (videoUrl !== "") {
            deck.play([videoUrl]);
        }
    }
}

/* Advice: */
// Q: How to debug this beautiful thing?
// A: Watch plasmashell's log while you change settings:
//    journalctl --user -u plasma-plasmashell -f
