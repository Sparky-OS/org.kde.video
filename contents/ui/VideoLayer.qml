import QtQuick
import QtMultimedia

// A video on screen: a VideoOutput with a MediaPlayer of its own. Deck.qml keeps two of
// these and lets them take turns. (This is what Qt's Video element is made of; Video
// doesn't expose mediaStatus, which a playlist needs to know when a video has ended.)
VideoOutput {
    id: layer

    property alias player: mediaPlayer
    property alias muted: audio.muted
    property alias rate: mediaPlayer.playbackRate
    property alias loops: mediaPlayer.loops

    signal ended()
    // source is the file that failed (as String(player.source)), which may no longer be the player's
    signal failed(string errorString, string source)

    fillMode: VideoOutput.PreserveAspectCrop

    MediaPlayer {
        id: mediaPlayer
        videoOutput: layer
        audioOutput: AudioOutput {
            id: audio
        }
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia) {
                layer.ended();
            }
        }
        onErrorOccurred: (error, errorString) => layer.failed(errorString, String(source))
    }
}
