#!/bin/sh
# Motion notice. The image chip counts the blocks that changed (/proc/isp/md/0/counts, about 0 to 8 when still,
# up to 196 with a hand in front, measured 13/12/2026). Above the chosen level: one notice to MD_URL, then 60 s quiet.
# The camera has no HTTPS, so MD_URL is plain HTTP: an ntfy on the home network (the API accepts only http://).
# Each detection also goes to /tmp/xf/md_seen (uptime) for recording by motion (rec.sh), with or without notice.
# Usage: md.sh (watch, started by start.sh) | md.sh test (one notice now)
CONF=${CONF:-$(cd "$(dirname "$0")" && pwd)/config.txt}
RUN=/tmp/xf
D=/proc/isp/md
get() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tr -d '\r' | head -n 1; }
log() { echo "$(TZ=UTC0 date '+%Y-%m-%d %H:%M:%S') $*" >> $RUN/log; }
up() { cut -d. -f1 /proc/uptime; }

get_url() { # get_url URL: busybox wget has no timeout option, so it is stopped after 10 s
  wget -q -O /dev/null "$1" 2>/dev/null & p=$!
  n=0; while kill -0 $p 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n + 1)); done
  kill $p 2>/dev/null && { log "motion: notice timed out (${1%%\?*})"; return 1; }
  wait $p
}

notify() { # ntfy and/or a Home Assistant webhook (HA accepts GET once the webhook trigger allows it); ok if one went out
  r=1; ha=$(get MD_HA)
  [ -n "$ha" ] && get_url "$ha" && r=0
  url=$(get MD_URL); [ -n "$url" ] || return $r
  name=$(get HOSTNAME); name=${name:-xiaofang}
  case $(get MD_LANG) in pt) m="Movimento%20na%20c%C3%A2mera%20$name" ;; *) m="Motion%20on%20camera%20$name" ;; esac
  get_url "${url%/}/publish?message=$m&tags=rotating_light" && r=0   # ntfy publishes on GET to <topic>/publish
  return $r
}

if [ "$1" = test ]; then notify; exit $?; fi

[ -w $D/enable ] || { log "motion: this camera has no motion detector"; exit 0; }
trap 'echo 0 > $D/enable; exit 0' TERM INT
echo 1 > $D/enable
log "motion on"
start=$(( $(up) + 15 ))   # the image settles for a few seconds after start (exposure): not motion
[ $(up) -lt 60 ] && start=60
quiet=$start
while :; do
  case $(get MD_LEVEL) in high) min=5 ;; low) min=60 ;; *) min=20 ;; esac
  n=$(printf '%d' "$(cat $D/0/counts 2>/dev/null)" 2>/dev/null) || n=0
  [ "${n:-0}" -ge $min ] && [ "$(up)" -ge $start ] && up > $RUN/md_seen
  if [ "${n:-0}" -ge $min ] && [ "$(get MD)" = 1 ] && [ "$(up)" -ge $quiet ]; then
    TZ=UTC0 date '+%Y-%m-%d %H:%M' > $RUN/md_last
    if notify; then log "motion: $n blocks, notice sent"; else log "motion: $n blocks"; fi
    quiet=$(( $(up) + 60 ))
  fi
  sleep 1
done
