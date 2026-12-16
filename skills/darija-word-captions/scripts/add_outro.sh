#!/usr/bin/env bash
# Add an animated "Edited by Claude" card to the end (default) or start (--intro) of a video.
# Usage: add_outro.sh [--intro] input.mp4 output.mp4 [seconds] [label] [name]
set -euo pipefail

usage='usage: add_outro.sh [--intro] input.mp4 output.mp4 [seconds] [label] [name]'
order='[main][ma][card][sa]'
if [ "${1:-}" = --intro ]; then order='[card][sa][main][ma]'; shift; fi

in=${1:?$usage}
out=${2:?$usage}
dur=${3:-3}
label=${4:-Edited by}
name=${5:-Claude}

# Match the card to the input so concat needs no guessing.
read -r w h fps < <(ffprobe -v error -select_streams v:0 \
  -show_entries stream=width,height,r_frame_rate -of csv=p=0 "$in" | tr ',' ' ')
[ -n "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$in")" ] \
  || { echo "input has no audio track" >&2; exit 1; }

u=$(( (w < h ? w : h) / 100 ))   # 1% of the shorter side, so vertical and horizontal both fit
fade_out=$(awk "BEGIN{print $dur-0.5}")
esc() { local s=${1//\\/\\\\}; s=${s//\'/\\\'}; s=${s//:/\\:}; printf '%s' "${s//%/\\%}"; }

# Fade-in alpha starting at $1 s; ease-out upward slide over the same window.
a() { echo "alpha='clip((t-$1)/0.5,0,1)'"; }
rise() { echo "pow(1-clip((t-$1)/0.6,0,1),3)*$((u*4))"; }

coral=0xD97757
cream=0xF0EEE6
grey=0xA8A49A

ffmpeg -y -hide_banner -loglevel error -i "$in" \
  -f lavfi -i "gradients=s=${w}x${h}:r=${fps}:d=${dur}:c0=0x2A2826:c1=0x121211:n=2:x0=$((w/2)):y0=$((h/2)):x1=0:y1=0:speed=0.00001:type=radial" \
  -f lavfi -i "anullsrc=r=48000:cl=stereo" \
  -filter_complex "
    [1:v]vignette=PI/5,
      drawtext=font='DejaVu Sans':text='✻':fontcolor=${coral}:fontsize=$((u*9)):x=(w-tw)/2:y=h/2-$((u*20))-th/2:$(a 0.0),
      drawtext=font='Inter Light':text='$(esc "$label")':fontcolor=${grey}:fontsize=$((u*5)):x=(w-tw)/2:y='h/2-$((u*9))+$(rise 0.25)':$(a 0.25),
      drawtext=font='serif':text='$(esc "$name")':fontcolor=${cream}:fontsize=$((u*15)):x=(w-tw)/2:y='h/2-$((u*3))+$(rise 0.45)':$(a 0.45),
      drawbox=x='(iw-$((u*30))*clip((t-0.8)/0.5,0,1))/2':y=ih/2+$((u*15)):w='$((u*30))*clip((t-0.8)/0.5,0,1)+1':h=$(( u/3 > 1 ? u/3 : 2 )):color=${coral}:t=fill,
      fade=in:st=0:d=0.3,fade=out:st=${fade_out}:d=0.5,setsar=1,format=yuv420p[card];
    [0:v]setsar=1,format=yuv420p[main];
    [0:a]aresample=48000,aformat=channel_layouts=stereo[ma];
    [2:a]atrim=0:${dur}[sa];
    ${order}concat=n=2:v=1:a=1[v][a]" \
  -map '[v]' -map '[a]' -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 192k \
  -movflags +faststart "$out"

echo "wrote $out"
