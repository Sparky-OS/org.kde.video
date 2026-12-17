import QtQuick
import QtTest

import "../contents/ui/Playlist.js" as Playlist

TestCase {
    name: "Playlist"

    function test_isPlaylist() {
        verify(Playlist.isPlaylist("file:///v/list.m3u"));
        verify(Playlist.isPlaylist("file:///v/LIST.M3U8"));
        verify(!Playlist.isPlaylist("file:///v/clip.mp4"));
        verify(!Playlist.isPlaylist("file:///v/m3u.mkv"));
        verify(!Playlist.isPlaylist(""));
    }

    function test_toLocalPath() {
        compare(Playlist.toLocalPath("file:///home/me/my%20clip.mp4"), "/home/me/my clip.mp4");
        compare(Playlist.toLocalPath("/already/a/path"), "/already/a/path");
        compare(Playlist.toLocalPath("file:///v/100% fun.mp4"), "/v/100% fun.mp4");
    }

    function test_parseM3u() {
        const text = "#EXTM3U\n#EXTINF:10,First\nfirst clip.mp4\r\n\n  \n/abs/second.mkv\nhttps://example.com/third.webm\n";
        compare(Playlist.parseM3u(text, "file:///home/me/vids/list.m3u"), [
            "file:///home/me/vids/first%20clip.mp4",
            "file:///abs/second.mkv",
            "https://example.com/third.webm"
        ]);
    }

    function test_parseM3uWithDecodedBaseAndAwkwardNames() {
        // FileDialog URLs end up in the config decoded, with literal spaces.
        const text = "clip #2.mp4\nwhat?.mkv\n";
        compare(Playlist.parseM3u(text, "file:///home/me/my vids/list.m3u"), [
            "file:///home/me/my%20vids/clip%20%232.mp4",
            "file:///home/me/my%20vids/what%3F.mkv"
        ]);
    }

    function test_parseEmpty() {
        compare(Playlist.parseM3u("", "file:///x/list.m3u"), []);
        compare(Playlist.parseM3u("#EXTM3U\n", "file:///x/list.m3u"), []);
    }

    function test_shuffledKeepsEveryItem() {
        const list = ["a", "b", "c", "d", "e"];
        const out = Playlist.shuffled(list);
        compare(out.length, list.length);
        compare(out.slice().sort(), list);
        compare(list, ["a", "b", "c", "d", "e"]); // input untouched
    }

    function test_shuffledIsDeterministicWithInjectedRandom() {
        compare(Playlist.shuffled(["a", "b", "c"], () => 0), ["b", "c", "a"]);
    }

    function test_followingWrapsInOrder() {
        const q = ["a", "b", "c"];
        compare(Playlist.following(q, 0, false), { queue: q, index: 1 });
        compare(Playlist.following(q, 2, false), { queue: q, index: 0 });
        compare(Playlist.following(["a"], 0, true), { queue: ["a"], index: 0 });
    }

    function test_followingReshufflesAtTheEnd() {
        const q = ["a", "b", "c"];
        // mid-queue: no new order
        compare(Playlist.following(q, 0, true, () => 0), { queue: q, index: 1 });
        compare(Playlist.following(q, 2, true, () => 0), { queue: ["b", "c", "a"], index: 0 });
    }

    function test_followingNeverRepeatsAcrossTheReshuffle() {
        // This draw puts "c", which just played, first; it moves to the end instead.
        const draws = [0, 0.9];
        const random = () => draws.shift();
        compare(Playlist.following(["a", "b", "c"], 2, true, random), { queue: ["a", "b", "c"], index: 0 });
    }

    function test_followingAvoidsTheVideoOnScreen() {
        // The entry before the wrap (c) failed to open; a (on screen) must not come first.
        const draws = [0, 0.9]; // shuffled(["a", "b", "c"]) -> ["c", "b", "a"] -> with the swap ["a", "b", "c"]
        const random = () => draws.shift();
        const next = Playlist.following(["a", "b", "c"], 2, true, random, "a");
        verify(next.queue[0] !== "a", JSON.stringify(next));
        compare(next.index, 0);
    }

    function test_shellQuote() {
        compare(Playlist.shellQuote("it's here"), "'it'\\''s here'");
        compare(Playlist.shellQuote("$(rm -rf ~)"), "'$(rm -rf ~)'");
    }

    function test_shippedVideosCommand() {
        const command = Playlist.shippedVideosCommand(["file:///usr/share/wallpapers", "/home/me/it's mine/wallpapers"]);
        verify(command.startsWith("find -L '/usr/share/wallpapers' '/home/me/it'\\''s mine/wallpapers' -mindepth 2 -maxdepth 2 -type f \\( "), command);
        verify(command.indexOf("-iname '*.mkv' -o ") > 0, command);
        verify(command.endsWith(" \\) 2>/dev/null; true"), command);
    }

    function test_parseShippedVideos() {
        const text = "/usr/share/wallpapers/set/waves-sbs.mkv\n/usr/share/wallpapers/set/particles-sbs.mkv\n"
            + "find: '/home/me/.local/share/wallpapers': No such file or directory\n\n"
            + "/usr/share/wallpapers/set/particles-sbs.mkv\n/v/100% #1?.webm\n";
        compare(Playlist.parseShippedVideos(text), [
            "file:///usr/share/wallpapers/set/particles-sbs.mkv",
            "file:///usr/share/wallpapers/set/waves-sbs.mkv",
            "file:///v/100%25 %231%3F.webm"
        ]);
        compare(Playlist.parseShippedVideos(""), []);
        // the stored form reads back as the path, as the file dialog's does
        compare(Playlist.toLocalPath("file:///v/100%25 %231%3F.webm"), "/v/100% #1?.webm");
    }

    function test_parseShippedVideosListsEachWallpaperOnce() {
        // the user's copy (found first) hides the system's copy of the same NAME/file
        const text = "/home/me/.local/share/wallpapers/set/a.mkv\n/usr/share/wallpapers/set/a.mkv\n/usr/share/wallpapers/other/a.mkv\n";
        compare(Playlist.parseShippedVideos(text), [
            "file:///home/me/.local/share/wallpapers/set/a.mkv",
            "file:///usr/share/wallpapers/other/a.mkv"
        ]);
    }

    function test_indexOfFileMatchesTheDialogsForm() {
        // Qt escapes brackets where fileUrl() keeps them: the same file all the same
        const urls = [Playlist.fileUrl("/w/set/a.mkv"), Playlist.fileUrl("/w/set/clip [4K] #2.mkv")];
        compare(Playlist.indexOfFile(urls, "file:///w/set/clip%20%5B4K%5D%20%232.mkv"), 1);
        compare(Playlist.indexOfFile(urls, "file:///w/set/clip [4K] %232.mkv"), 1);
        compare(Playlist.indexOfFile(urls, "file:///w/set/b.mkv"), -1);
        compare(Playlist.indexOfFile([], ""), -1);
    }

    function test_shippedVideoName() {
        compare(Playlist.shippedVideoName("file:///usr/share/wallpapers/stereo-wallpapers/particles-sbs.mkv"),
                "particles-sbs.mkv (stereo-wallpapers)");
    }
}
