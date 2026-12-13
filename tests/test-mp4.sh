#!/bin/sh
# The MP4 writer: 10 s of test video in, a file ffprobe reads back with the same frames and length.
set -e; cd "$(dirname "$0")"; T=$(mktemp -d)
ffmpeg -loglevel error -f lavfi -i testsrc=size=320x240:rate=30 -t 10 -c:v libx264 -g 30 -bf 0 -pix_fmt yuv420p -profile:v baseline -f h264 $T/in.h264
gcc -O1 -Wall -o $T/t test-mp4.c
$T/t $T/in.h264 $T/out.mp4
[ ! -e $T/out.mp4.part ] || { echo "FALHOU: sobrou o .part"; exit 1; }
f=$(ffprobe -v error -count_frames -select_streams v -show_entries stream=nb_read_frames,width,codec_name -of csv=p=0 $T/out.mp4)
d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 $T/out.mp4)
[ "$f" = "h264,320,300" ] && echo "ok: mp4 com 300 quadros ($f)" || { echo "FALHOU: $f"; exit 1; }
case $d in 10.0*) echo "ok: duracao $d" ;; *) echo "FALHOU: duracao $d"; exit 1 ;; esac
ffmpeg -v error -i $T/out.mp4 -f null - && echo "ok: decodifica sem erro"
rm -r $T
