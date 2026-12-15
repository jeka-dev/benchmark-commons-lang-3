#!/usr/bin/env bash
#
# Records race.gif: JeKa, Maven and Gradle building Commons Lang 3, side by side, in real time.
#
# Each build is recorded alone, in a terminal of the same size, so that the three don't compete for the CPU.
# The three recordings are then put side by side, all starting at 0: what you see is the real duration of each build,
# with no speed-up.
#
# Requires: a JDK 25 in JAVA_HOME (used by the three tools), asciinema, agg, ImageMagick 7 (magick) and ffmpeg.
# Run it on a quiet machine: other running processes skew the race.
#
# Usage: race/record.sh            (from anywhere; writes race/race.mp4, race/race.gif and race/versions.txt)
# Environment:
#   RACE_COLS, RACE_ROWS   size of each terminal (default 70 x 28)
#   RACE_FONT              font file for the titles (default: Menlo on macOS, DejaVu Sans Mono on Linux)
#   RACE_GIF_FPS           frames per second of the GIF (default 10, like the MP4)
#   RACE_GIF_SCALE         size of the GIF relative to the MP4 (default 1)
#   RACE_RENDER_ONLY=1     only render the GIF again from the recordings of the last run (race/work/)
#   RACE_JEKA              the JeKa command (default ./jeka, the version of jeka.properties); for instance 'jeka'
#                          for a local JeKa build on the PATH

set -euo pipefail

RACE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$RACE_DIR")"
WORK="$RACE_DIR/work"
COLS="${RACE_COLS:-70}"
ROWS="${RACE_ROWS:-28}"
FPS=10
FONT_SIZE=12
GIF_FPS="${RACE_GIF_FPS:-10}"
GIF_SCALE="${RACE_GIF_SCALE:-1}"
JEKA="${RACE_JEKA:-./jeka}"

TOOLS=(jeka maven gradle)
title() {
  case "$1" in jeka) echo "JeKa" ;; maven) echo "Maven" ;; gradle) echo "Gradle" ;; esac
}
build_command() {
  case "$1" in
    jeka) echo "$JEKA project: test --clean --duration" ;;
    maven) echo "./mvnw clean test" ;;
    gradle) echo "./gradlew clean test" ;;
  esac
}

for cmd in asciinema agg magick ffmpeg ffprobe python3; do
  command -v "$cmd" >/dev/null || { echo "Missing '$cmd' on the PATH." >&2; exit 1; }
done
if [ -z "${JAVA_HOME:-}" ] || ! "$JAVA_HOME/bin/java" -version 2>&1 | grep -q 'version "25'; then
  echo "Set JAVA_HOME to a JDK 25." >&2
  exit 1
fi
if [ -z "${RACE_FONT:-}" ]; then
  for f in /System/Library/Fonts/Menlo.ttc /usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf; do
    [ -f "$f" ] && RACE_FONT="$f" && break
  done
fi
[ -f "${RACE_FONT:-}" ] || { echo "Set RACE_FONT to a .ttf or .ttc font file." >&2; exit 1; }

cd "$ROOT"
mkdir -p "$WORK"
# JeKa runs on the JDK of JAVA_HOME, like Maven and Gradle
export JEKA_JDK_HOME="$JAVA_HOME"

if [ "${RACE_RENDER_ONLY:-}" != "1" ]; then
echo "== Warm-up: one build per tool (downloads, Gradle daemon)"
for tool in "${TOOLS[@]}"; do
  echo "-- $(build_command "$tool")"
  $(build_command "$tool") > "$WORK/warmup-$tool.log" 2>&1 || { echo "Warm-up failed, see $WORK/warmup-$tool.log" >&2; exit 1; }
done

echo "== Recording"
for tool in "${TOOLS[@]}"; do
  # JeKa's test.forkCount=auto picks the fork count from the test durations of the previous run, kept in .jeka-work/
  # (which --clean leaves): without them, each recorded JeKa build starts like a first one, with half the cores
  [ "$tool" = jeka ] && rm -f .jeka-work/test-durations.properties
  echo "-- $(title "$tool")"
  # The prompt line, the build, then the elapsed time measured around the build only
  asciinema rec --overwrite --quiet --cols "$COLS" --rows "$ROWS" \
    --command "bash '$RACE_DIR/run.sh' '$(build_command "$tool")' '$WORK/$tool.seconds'" \
    "$WORK/$tool.cast"
  echo "   $(cat "$WORK/$tool.seconds") s"
done
fi

echo "== Rendering"
# Black terminal with bright ANSI colors, readable on black (the tools print the normal ones, 32 to 36, often bold):
# background, foreground, then the 8 normal and the 8 bright colors
THEME="000000,f0f0f0,000000,ff5c57,5af78e,f3f99d,57c7ff,ff6ac1,9aedfe,f1f1f0,686868,ff5c57,5af78e,f3f99d,57c7ff,ff6ac1,9aedfe,ffffff"
for tool in "${TOOLS[@]}"; do
  # No idle time limit and no extra last frame: each panel lasts as long as its build
  agg --cols "$COLS" --rows "$ROWS" --font-size "$FONT_SIZE" --fps-cap "$FPS" \
    --idle-time-limit 3600 --last-frame-duration 0 --theme "$THEME" \
    "$WORK/$tool.cast" "$WORK/$tool.gif"
done

# Layout, in pixels: terminal windows with a title bar and a shadow, on a white background
PANEL_W=$(ffprobe -v error -show_entries stream=width -of csv=p=0 "$WORK/jeka.gif")
PANEL_H=$(ffprobe -v error -show_entries stream=height -of csv=p=0 "$WORK/jeka.gif")
PAD=8            # around the terminal content
BAR=28           # title bar, with the window buttons
MARGIN=32        # between the windows and around them
TITLE_H=44       # tool name, above each window
TIME_H=48        # build duration, below each window
WIN_W=$((PANEL_W + 2 * PAD))
WIN_H=$((PANEL_H + BAR + PAD))
CANVAS_W=$((3 * WIN_W + 4 * MARGIN))
CANVAS_H=$((TITLE_H + WIN_H + TIME_H))
SHADOW_SIGMA=10
SHADOW_DY=8

magick -size "${WIN_W}x${WIN_H}" xc:none \
  -fill '#000000' -draw "roundrectangle 0,0 $((WIN_W - 1)),$((WIN_H - 1)) 10,10" \
  -fill '#ff453a' -draw "circle 16,14 22,14" \
  -fill '#ffd60a' -draw "circle 36,14 42,14" \
  -fill '#32d74b' -draw "circle 56,14 62,14" \
  \( +clone -background '#000000' -shadow "45x${SHADOW_SIGMA}+0+${SHADOW_DY}" \) +swap \
  -background none -layers merge +repage "$WORK/window.png"
# The shadow extends the window image by 2 sigmas on each side, shifted down
SHADOW_X=$((2 * SHADOW_SIGMA))
SHADOW_Y=$((2 * SHADOW_SIGMA - SHADOW_DY))
composite_args=()
for i in 0 1 2; do
  x=$((MARGIN + i * (WIN_W + MARGIN) - SHADOW_X))
  y=$((TITLE_H - SHADOW_Y))
  composite_args+=("$WORK/window.png" -geometry "+$x+$y" -composite)
done
# The texts are drawn by ImageMagick, centered on each window: ffmpeg's drawtext filter is missing from some builds.
# With -gravity North, the x offset of a text is from the center of the canvas.
text_args() {  # <window index> <y> <color> <text>: sets TEXT_ARGS
  local center=$((MARGIN + $1 * (WIN_W + MARGIN) + WIN_W / 2))
  TEXT_ARGS=(-font "$RACE_FONT" -pointsize 24 -gravity North -fill "$3"
    -annotate "$(printf '%+d%+d' $((center - CANVAS_W / 2)) "$2")" "$4")
}
i=0
for tool in "${TOOLS[@]}"; do
  # The tool name above its window
  text_args "$i" 10 '#333333' "$(title "$tool")"
  composite_args+=("${TEXT_ARGS[@]}")
  # The build duration below it, shown once the build is over
  text_args "$i" $((TITLE_H + WIN_H + 14)) '#1a7f37' "$(cat "$WORK/$tool.seconds") s"
  magick -size "${CANVAS_W}x${CANVAS_H}" xc:none "${TEXT_ARGS[@]}" "$WORK/time-$tool.png"
  i=$((i + 1))
done
magick -size "${CANVAS_W}x${CANVAS_H}" xc:white "${composite_args[@]}" "$WORK/background.png"

# Every panel is padded with its last frame up to the end of the slowest build, plus a few seconds
LONGEST=$(for tool in "${TOOLS[@]}"; do
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/$tool.gif"; done | sort -n | tail -1)
END=$(python3 -c "print(round($LONGEST + 4, 2))")

inputs=(-loop 1 -framerate "$FPS" -i "$WORK/background.png")
filters=""
last="0:v"
i=0
for tool in "${TOOLS[@]}"; do
  inputs+=(-i "$WORK/$tool.gif" -loop 1 -framerate "$FPS" -i "$WORK/time-$tool.png")
  seconds=$(cat "$WORK/$tool.seconds")
  win_x=$((MARGIN + i * (WIN_W + MARGIN)))
  filters+="[$((2 * i + 1)):v]fps=$FPS,tpad=stop_mode=clone:stop_duration=$END,trim=duration=$END,setpts=PTS-STARTPTS[p$i];"
  filters+="[$last][p$i]overlay=$((win_x + PAD)):$((TITLE_H + BAR)):shortest=0[w$i];"
  # The build duration, once the build is over
  filters+="[w$i][$((2 * i + 2)):v]overlay=0:0:shortest=0:enable='gte(t,$seconds)'[b$i];"
  last="b$i"
  i=$((i + 1))
done
filters+="[$last]trim=duration=$END,pad=ceil(iw/2)*2:ceil(ih/2)*2:color=white,format=gbrp"

# The composition is kept lossless, in RGB: both the MP4 and the GIF are made from it. The GIF is not made from the
# MP4, whose chroma subsampling (yuv420p) blurs and dulls the colored text.
ffmpeg -v error -y "${inputs[@]}" -filter_complex "$filters" -t "$END" -c:v libx264rgb -qp 0 -preset ultrafast \
  "$WORK/race.mkv"
ffmpeg -v error -y -i "$WORK/race.mkv" -vf format=yuv420p -c:v libx264 -crf 20 -movflags +faststart \
  "$RACE_DIR/race.mp4"
# GIF palette: the 256 colors that best fit the pixels that change from frame to frame (the terminal text), then each
# frame stores only the rectangle that changed
GIF_FILTERS="fps=$GIF_FPS,scale=iw*$GIF_SCALE:-1:flags=lanczos"
ffmpeg -v error -y -i "$WORK/race.mkv" -vf "$GIF_FILTERS,palettegen=max_colors=256:stats_mode=diff" \
  "$WORK/palette.png"
ffmpeg -v error -y -i "$WORK/race.mkv" -i "$WORK/palette.png" -lavfi \
  "$GIF_FILTERS[v];[v][1:v]paletteuse=dither=none:diff_mode=rectangle" \
  -loop 0 "$RACE_DIR/race.gif"

{
  echo "Recorded on $(date -u +%Y-%m-%d)"
  echo "Machine: $(uname -s) $("$JAVA_HOME/bin/java" -XshowSettings:properties -version 2>&1 | sed -n 's/^ *os.arch = //p'), $( (sysctl -n machdep.cpu.brand_string 2>/dev/null || grep -m1 'model name' /proc/cpuinfo | cut -d: -f2) | sed 's/^ *//')"
  echo "JDK: $("$JAVA_HOME/bin/java" -version 2>&1 | head -1)"
  echo "JeKa: $($JEKA --version 2>/dev/null | tail -1)"
  echo "Maven: $(sed -n 's|.*apache-maven/\([^/]*\)/.*|\1|p' .mvn/wrapper/maven-wrapper.properties)"
  echo "Gradle: $(sed -n 's|.*gradle-\(.*\)-bin.zip|\1|p' gradle/wrapper/gradle-wrapper.properties)"
  for tool in "${TOOLS[@]}"; do echo "$(title "$tool") build: $(cat "$WORK/$tool.seconds") s"; done
} > "$RACE_DIR/versions.txt"

cat "$RACE_DIR/versions.txt"
echo "Written: $RACE_DIR/race.mp4 and $RACE_DIR/race.gif"
