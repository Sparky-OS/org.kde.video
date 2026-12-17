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

    // The current source failed to open or play. Kept here rather than read from
    // mediaStatus: Qt can report a file's InvalidMedia after the next source was set.
    property bool broken: false

    // This layer is the one on screen. Its video starts as soon as it has loaded, since
    // play() does nothing while Qt still reports the previous file's InvalidMedia.
    property bool live: false

    signal ended()
    signal failed(string errorString)

    fillMode: VideoOutput.PreserveAspectCrop

    MediaPlayer {
        id: mediaPlayer
        videoOutput: layer
        audioOutput: AudioOutput {
            id: audio
        }
        onSourceChanged: layer.broken = false
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia) {
                layer.ended();
            } else if (layer.live && playbackState !== MediaPlayer.PlayingState
                       && (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia)) {
                play();
            }
        }
        onErrorOccurred: (error, errorString) => {
            layer.broken = true;
            layer.failed(errorString);
        }
    }
}
