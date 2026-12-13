#!/bin/sh
# Recording to the card. Every 5 s this decides whether to record and tells the video server through
# /tmp/xf/rec ("high|low <folder>"); the server writes MP4 pieces of 5 minutes (src/mp4.h).
# REC: always | schedule (REC_FROM to REC_TO, whole hours, may cross midnight) | motion (until 30 s after the last one).
# The oldest pieces go first when the card has less than 10% free.
CONF=${CONF:-$(cd "$(dirname "$0")" && pwd)/config.txt}
XF=$(cd "$(dirname "$0")" && pwd)
DIR=${XF%/*}/recordings
RUN=/tmp/xf
get() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tr -d '\r' | head -n 1; }
log() { echo "$(TZ=UTC0 date '+%Y-%m-%d %H:%M:%S') $*" >> $RUN/log; }
up() { cut -d. -f1 /proc/uptime; }

want() {
  case $(get REC) in
    always) return 0 ;;
    schedule)
      h=$(date +%H); h=${h#0}; a=$(get REC_FROM); b=$(get REC_TO); a=${a:-0}; b=${b:-0}
      if [ $a -le $b ]; then [ $h -ge $a ] && [ $h -lt $b ]; else [ $h -ge $a ] || [ $h -lt $b ]; fi ;;
    motion) s=$(cat $RUN/md_seen 2>/dev/null); [ -n "$s" ] && [ $(( $(up) - s )) -lt 30 ] ;;
    *) return 1 ;;
  esac
}

room() { # removes the oldest pieces while less than 10% of the card is free
  while :; do
    set -- $(df -k "$DIR" 2>/dev/null | tail -n 1)
    [ -n "$4" ] && [ "$2" -gt 0 ] && [ $(( $4 * 10 )) -lt $2 ] || return 0
    old=$(ls "$DIR"/*.mp4 2>/dev/null | head -n 1)
    [ -n "$old" ] || return 0
    rm -f "$old" && log "recording: removed $old to free space"
  done
}

trap 'rm -f $RUN/rec; exit 0' TERM INT
mkdir -p "$DIR" || { log "recording off: no card"; exit 0; }
on=
while :; do
  if want; then
    q=$(get REC_Q); [ "$q" = low ] || q=high
    echo "$q $DIR" > $RUN/rec.new && mv $RUN/rec.new $RUN/rec
    [ -n "$on" ] || { log "recording on ($q)"; on=1; }
    room
  elif [ -n "$on" ]; then rm -f $RUN/rec; log "recording off"; on=; fi
  sleep 5
done
