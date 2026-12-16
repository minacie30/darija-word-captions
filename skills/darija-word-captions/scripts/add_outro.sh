#!/usr/bin/env bash
# Add a short "Edited by Claude" card to the end (default) or start (--intro) of a video.
# Usage: add_outro.sh [--intro] input.mp4 output.mp4 [seconds] [text]
set -euo pipefail

order='[main][ma][card][sa]'
if [ "${1:-}" = --intro ]; then order='[card][sa][main][ma]'; shift; fi

in=${1:?usage: add_outro.sh [--intro] input.mp4 output.mp4 [seconds] [text]}
out=${2:?usage: add_outro.sh [--intro] input.mp4 output.mp4 [seconds] [text]}
dur=${3:-2.5}
text=${4:-Edited by Claude}

# Match the card to the input so concat needs no guessing.
read -r w h fps < <(ffprobe -v error -select_streams v:0 \
  -show_entries stream=width,height,r_frame_rate -of csv=p=0 "$in" | tr ',' ' ')
[ -n "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$in")" ] \
  || { echo "input has no audio track" >&2; exit 1; }

fs=$(( (w < h ? w : h) / 14 ))   # shorter side, so vertical video fits
fade_out=$(awk "BEGIN{print $dur-0.4}")
safe=${text//\'/\\\'}   # escape quotes for drawtext

ffmpeg -y -hide_banner -loglevel error -i "$in" \
  -f lavfi -i "color=c=0x141413:s=${w}x${h}:r=${fps}:d=${dur}" \
  -f lavfi -i "anullsrc=r=48000:cl=stereo" \
  -filter_complex "
    [1:v]drawtext=text='${safe}':fontcolor=0xF0EEE6:fontsize=${fs}:x=(w-tw)/2:y=(h-th)/2,
         fade=in:st=0:d=0.4,fade=out:st=${fade_out}:d=0.4,setsar=1,format=yuv420p[card];
    [0:v]setsar=1,format=yuv420p[main];
    [0:a]aresample=48000,aformat=channel_layouts=stereo[ma];
    [2:a]atrim=0:${dur}[sa];
    ${order}concat=n=2:v=1:a=1[v][a]" \
  -map '[v]' -map '[a]' -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 192k \
  -movflags +faststart "$out"

echo "wrote $out"
