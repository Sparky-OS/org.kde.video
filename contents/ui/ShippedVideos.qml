import QtCore
import QtQuick
import org.kde.plasma.plasma5support as P5Support

import "Playlist.js" as Playlist

// Finds the videos packages install beside the system's wallpapers, for the settings page. Like M3uReader it
// goes through Plasma5Support's executable engine, and config.qml loads it with a Loader, so a missing
// plasma5support only leaves the list out.
P5Support.DataSource {
    id: finder

    signal found(var urls)

    // wallpapers/ in every data folder, the user's first: ~/.local/share/wallpapers, /usr/share/wallpapers...
    property var folders: StandardPaths.standardLocations(StandardPaths.GenericDataLocation)
        .map(location => location.toString() + "/wallpapers")

    engine: "executable"

    Component.onCompleted: connectSource(Playlist.shippedVideosCommand(folders))

    onNewData: (sourceName, data) => {
        disconnectSource(sourceName);
        found(Playlist.parseShippedVideos(data["stdout"]));
    }
}
