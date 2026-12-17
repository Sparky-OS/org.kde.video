#!/bin/bash
# Measures the switch between playlist videos (#19): plays a playlist of solid red, lime
# and blue clips in a headless nested Plasma session and screenshots it as fast as KWin
# allows, counting black frames. Needs a GPU render node, so it runs locally, not in CI:
#   podman run --rm --device /dev/dri -v $PWD:/src:Z -w /src IMAGE ci/playlist-gap.sh OUT
# The image is the one check.yml's session job installs, plus python3-pillow.
# LIST (printf format) replaces the playlist, SHUFFLE=true shuffles it, GAP_SECONDS
# sets how long to watch. Before the fix every switch showed ~40 ms of black.
set -euo pipefail
out=$(realpath "$1"); mkdir -p "$out"
work=$(mktemp -d)
export HOME="$work/home" XDG_RUNTIME_DIR="$work/run"
mkdir -p "$HOME" "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
vids="$work/vids"; mkdir -p "$vids"
for c in red lime blue; do
  ffmpeg -loglevel error -f lavfi -i "color=c=$c:s=640x360:d=2:r=25" -c:v libvpx-vp9 -b:v 200k "$vids/$c.webm"
done
printf '%b' "${LIST:-#EXTM3U\nred.webm\nlime.webm\nblue.webm\n}" > "$vids/list.m3u"
d="${SHUFFLE:-false}"
kpackagetool6 --type Plasma/Wallpaper --install . >/dev/null
cat > "$work/session.sh" <<EOF
#!/bin/bash
exec > "$out/session.log" 2>&1
/usr/libexec/kactivitymanagerd &
plasmashell --no-respawn > "$out/plasmashell.log" 2>&1 &
for i in \$(seq 60); do qdbus-qt6 org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && break; sleep 0.5; done
sleep 3
qdbus-qt6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
  desktops().forEach(d => { d.wallpaperPlugin = "org.kde.video";
    d.currentConfigGroup = ["Wallpaper", "org.kde.video", "General"];
    d.writeConfig("Video", "file://$vids/list.m3u"); d.writeConfig("Muted", true); d.writeConfig("Shuffle", $d); });'
sleep 3
python3 "$PWD/ci/gapprobe.py" ${GAP_SECONDS:-14} "$out/probe.tsv" > "$out/probe.txt" 2>&1
EOF
chmod +x "$work/session.sh"
cp "$(command -v kwin_wayland)" "$work/kwin_wayland"
KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 dbus-run-session -- "$work/kwin_wayland" --virtual --no-lockscreen \
  --width 640 --height 360 --exit-with-session "$work/session.sh" > "$out/kwin.log" 2>&1 || true
grep "org.kde.video" "$out/plasmashell.log" || true
cat "$out/probe.txt"
grep -q "^black_frames 0 " "$out/probe.txt"
