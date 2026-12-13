#!/usr/bin/env bash
#
# Records race.gif: JeKa, Maven and Gradle building Commons Lang 3, side by side, in real time.
#
# Each build is recorded alone, in a terminal of the same size, so that the three don't compete for the CPU.
# The three recordings are then put side by side, all starting at 0: what you see is the real duration of each build,
# with no speed-up.
#
# Requires: a JDK 25 in JAVA_HOME (used by the three tools), asciinema, agg and ffmpeg (with drawtext).
# Run it on a quiet machine: other running processes skew the race.
#
# Usage: race/record.sh            (from anywhere; writes race/race.mp4, race/race.gif and race/versions.txt)
# Environment:
#   RACE_COLS, RACE_ROWS   size of each terminal (default 70 x 28)
#   RACE_FONT              font file for the titles (default: Menlo on macOS, DejaVu Sans Mono on Linux)
#   RACE_GIF_FPS           frames per second of the GIF (default 2; the MP4 has 10)
#   RACE_GIF_SCALE         size of the GIF relative to the MP4 (default 0.75)
#   RACE_RENDER_ONLY=1     only render the GIF again from the recordings of the last run (race/work/)

set -euo pipefail

RACE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$RACE_DIR")"
WORK="$RACE_DIR/work"
COLS="${RACE_COLS:-70}"
ROWS="${RACE_ROWS:-28}"
FPS=10
FONT_SIZE=14
GIF_FPS="${RACE_GIF_FPS:-2}"
GIF_SCALE="${RACE_GIF_SCALE:-0.75}"

TOOLS=(jeka maven gradle)
title() {
  case "$1" in jeka) echo "JeKa" ;; maven) echo "Maven" ;; gradle) echo "Gradle" ;; esac
}
build_command() {
  case "$1" in
    jeka) echo "./jeka project: test pack --clean" ;;
    maven) echo "./mvnw clean package" ;;
    gradle) echo "./gradlew clean test jar" ;;
  esac
}

for cmd in asciinema agg ffmpeg ffprobe python3; do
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
  echo "-- $(title "$tool")"
  # The prompt line, the build, then the elapsed time measured around the build only
  asciinema rec --overwrite --quiet --cols "$COLS" --rows "$ROWS" \
    --command "bash '$RACE_DIR/run.sh' '$(build_command "$tool")' '$WORK/$tool.seconds'" \
    "$WORK/$tool.cast"
  echo "   $(cat "$WORK/$tool.seconds") s"
done
fi

echo "== Rendering"
for tool in "${TOOLS[@]}"; do
  # No idle time limit and no extra last frame: the GIF lasts as long as the build
  agg --cols "$COLS" --rows "$ROWS" --font-size "$FONT_SIZE" --fps-cap "$FPS" \
    --idle-time-limit 3600 --last-frame-duration 0 --theme monokai \
    "$WORK/$tool.cast" "$WORK/$tool.gif"
done

# Every panel is padded with its last frame up to the end of the slowest build, plus a few seconds
LONGEST=$(for tool in "${TOOLS[@]}"; do
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/$tool.gif"; done | sort -n | tail -1)
END=$(python3 -c "print(round($LONGEST + 4, 2))")

inputs=()
filters=""
i=0
for tool in "${TOOLS[@]}"; do
  inputs+=(-i "$WORK/$tool.gif")
  seconds=$(cat "$WORK/$tool.seconds")
  # Title above the panel; the time appears below it when the build ends
  filters+="[$i:v]fps=$FPS,tpad=stop_mode=clone:stop_duration=$END,trim=duration=$END,setpts=PTS-STARTPTS,"
  filters+="pad=iw+16:ih+72:8:40:color=0x272822,"
  filters+="drawtext=fontfile='$RACE_FONT':text='$(title "$tool")':fontcolor=white:fontsize=24:x=(w-tw)/2:y=8,"
  filters+="drawtext=fontfile='$RACE_FONT':text='${seconds} s':fontcolor=0xa6e22e:fontsize=22:x=(w-tw)/2:y=h-30"
  filters+=":enable='gte(t,$seconds)'[p$i];"
  i=$((i + 1))
done
filters+="[p0][p1][p2]hstack=inputs=3,pad=ceil(iw/2)*2:ceil(ih/2)*2,format=yuv420p"

# The video keeps every frame; the GIF, much heavier, has fewer frames per second and is scaled down
ffmpeg -v error -y "${inputs[@]}" -filter_complex "$filters" -c:v libx264 -crf 26 -movflags +faststart \
  "$RACE_DIR/race.mp4"
ffmpeg -v error -y -i "$RACE_DIR/race.mp4" -filter_complex \
  "fps=$GIF_FPS,scale=iw*$GIF_SCALE:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=32[pal];[b][pal]paletteuse=dither=none:diff_mode=rectangle" \
  -loop 0 "$RACE_DIR/race.gif"

{
  echo "Recorded on $(date -u +%Y-%m-%d)"
  echo "Machine: $(uname -s) $("$JAVA_HOME/bin/java" -XshowSettings:properties -version 2>&1 | sed -n 's/^ *os.arch = //p'), $( (sysctl -n machdep.cpu.brand_string 2>/dev/null || grep -m1 'model name' /proc/cpuinfo | cut -d: -f2) | sed 's/^ *//')"
  echo "JDK: $("$JAVA_HOME/bin/java" -version 2>&1 | head -1)"
  echo "JeKa: $(grep '^jeka.version=' jeka.properties | cut -d= -f2)"
  echo "Maven: $(sed -n 's|.*apache-maven/\([^/]*\)/.*|\1|p' .mvn/wrapper/maven-wrapper.properties)"
  echo "Gradle: $(sed -n 's|.*gradle-\(.*\)-bin.zip|\1|p' gradle/wrapper/gradle-wrapper.properties)"
  for tool in "${TOOLS[@]}"; do echo "$(title "$tool") build: $(cat "$WORK/$tool.seconds") s"; done
} > "$RACE_DIR/versions.txt"

cat "$RACE_DIR/versions.txt"
echo "Written: $RACE_DIR/race.mp4 and $RACE_DIR/race.gif"
