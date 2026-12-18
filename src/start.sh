#!/bin/sh
# xiaofang-free services. Usage: start.sh all | video | image | osd | clock | lights | motion | rec | ssh | web [port]
# The system clock runs in local time: the chip draws it on the video as is and has no time zone setting.
XF=$(cd "$(dirname "$0")" && pwd)
CONF=$XF/config.txt
RUN=/tmp/xf
mkdir -p $RUN
CR=$(printf '\r')
get() { # the shell's own read: each sed, tr or head costs about 60 ms on this camera
  [ -f "$CONF" ] || return 0
  while IFS= read -r l || [ -n "$l" ]; do case $l in "$1="*) l=${l#*=}; printf '%s\n' "${l%"$CR"}"; return ;; esac; done < "$CONF"
}
log() { echo "$(TZ=UTC0 date '+%Y-%m-%d %H:%M:%S') $*" >> $RUN/log; }
stop() { for p in $(pidof "$1"); do kill $p; done; }
px=$(get PROXY); [ -n "$px" ] && { case $px in http*) ;; *) px=http://$px ;; esac; export http_proxy=$px https_proxy=$px; }

video() {
  stop video; sleep 1
  ha1=$(get HA1)
  if [ -z "$ha1" ]; then log "video off: no password yet (open the camera page)"; return; fi
  low=$(get LOW); low=${low:-960x540}
  log "video start, low ${low}"
  echo 1048576 > /proc/sys/net/core/wmem_max   # lets the video server hold about 2 s of high definition per client
  case $(get MIC) in   # analog gain and digital boost; the old fixed 100 and x8 turned board noise into a whistle
    off) mic="-n" ;; low) mic="-g 40 -b 1" ;; high) mic="-g 100 -b 8" ;; *) mic="-g 70 -b 2" ;;
  esac
  ( $XF/bin/video -a "$(get USER):$ha1" -l ${low%x*} ${low#*x} $mic </dev/null >>$RUN/log 2>&1 & )
}

image() { # /proc/isp takes decimal values
  for k in BRIGHTNESS:filter/brightness CONTRAST:filter/contrast SATURATION:filter/saturation SHARPNESS:filter/sharpness MIRROR:sensor/mirror FLIP:sensor/flip; do
    v=$(get ${k%%:*}); [ -n "$v" ] && [ -w /proc/isp/${k#*:} ] && echo "$v" > /proc/isp/${k#*:}
  done
}

osd() { # date and time drawn on the video by the chip; the glyphs come from osd-font.bin (tools/osd-font.py)
  on=$(get OSD)
  for n in 0 1; do
    d=/proc/isp/osd/$n; [ -d $d ] || continue
    if [ "${on:-1}" = 1 ]; then
      printf '%s' ' 0123456789:/.' > $d/template; cat $XF/osd-font.bin > $d/font
      echo 0x0 > $d/edg-color; echo 0xff > $d/edg-transparent   # black outline and dark band: white alone vanishes on bright scenes
      echo 0x0 > $d/bgd-color; echo 0x80 > $d/bgd-transparent   # keep the band: without it this chip erases parts of the digits (recorded 18/12/2026)
      echo 3 > $d/size   # one step larger than the chip default (2)
      echo 1 > $d/timestamp; echo 1 > $d/enable
    else echo 0 > $d/enable; fi
  done
}

# Lines written before the first sync carry 1970 (no clock battery). Rewritten with the real time: $1 is the 1970
# clock minus the uptime, taken before ntpd moved the clock.
# shortcut: a line whose real time falls before midnight of the sync day stays 1970, rare and only at midnight boots.
fixlog() {
  up=$(cut -d. -f1 /proc/uptime); now=$(TZ=UTC0 date '+%Y-%m-%d %H %M %S')
  awk -v up="$up" -v k="$1" -v now="$now" 'BEGIN { split(now, a, " "); n = a[2] * 3600 + a[3] * 60 + a[4] }
    /^1970-01-01 [0-9][0-9]:[0-9][0-9]:[0-9][0-9] / { split($2, t, ":"); s = n - (up - (t[1] * 3600 + t[2] * 60 + t[3] - k))
      if (s >= 0) $0 = sprintf("%s %02d:%02d:%02d%s", a[1], int(s / 3600), int(s % 3600 / 60), s % 60, substr($0, 20)) }
    { print }' $RUN/log > $RUN/log.new && cat $RUN/log.new > $RUN/log; rm -f $RUN/log.new
}

clock() { # NTP gives UTC; shift it to the chosen zone. Repeats every 6 hours.
  pkill_clock
  $XF/bin/settz 0   # the chip would subtract this offset again from the local clock
  ( while :; do
      ntp=$(get NTP); tz=$(get TZ); old=$(date +%s); k=$((old - $(cut -d. -f1 /proc/uptime)))
      if ntpd -q -n -p "${ntp:-pool.ntp.org}" >/dev/null 2>&1; then   # sets the clock to UTC
        TZ=UTC0 date -s "$(TZ=${tz:-UTC0} date '+%Y-%m-%d %H:%M:%S')" >/dev/null && log "clock synced (${tz:-UTC0})" && [ $old -lt 1700000000 ] && fixlog $k
      fi
      sleep 21600
    done ) </dev/null >/dev/null 2>&1 &
  echo $! > $RUN/clock.pid
}
pkill_clock() { [ -f $RUN/clock.pid ] && kill $(cat $RUN/clock.pid) 2>/dev/null; rm -f $RUN/clock.pid; }

lights() {
  for p in $(ps | grep '[i]r-led.sh' | sed 's/^ *\([0-9]*\).*/\1/'); do kill $p; done
  # its stderr is only "write error: busy" while the stock app still holds the light pins: it filled the log
  ( CONF=$CONF sh $XF/ir-led.sh </dev/null >>$RUN/log 2>/dev/null & )
}

motion() { # md.sh watches the chip's motion counter; off by default
  for p in $(ps | grep '[m]d.sh' | sed 's/^ *\([0-9]*\).*/\1/'); do kill $p; done
  [ "$(get MD)" = 1 ] || [ "$(get REC)" = motion ] || { [ -w /proc/isp/md/enable ] && echo 0 > /proc/isp/md/enable; return; }
  ( CONF=$CONF sh $XF/md.sh </dev/null >/dev/null 2>&1 & )
}

rec() { # rec.sh decides when the video server records to the card; off by default
  for p in $(ps | grep '[r]ec.sh' | sed 's/^ *\([0-9]*\).*/\1/'); do kill $p; done
  rm -f $RUN/rec
  case $(get REC) in always|schedule|motion) ( CONF=$CONF sh $XF/rec.sh </dev/null >/dev/null 2>&1 & ) ;; esac
}

ssh() { # dropbear (MIT) on port 22, user root, password set on the page; off by default
  stop dropbearmulti; sleep 1
  [ "$(get SSH)" = 1 ] || { log "ssh off"; return; }
  hash=$(get SSH_HASH); [ -n "$hash" ] || { log "ssh off: no password yet"; return; }
  # root's password lives only in memory: a copy of passwd or shadow mounted over the stock one
  f=passwd; grep -q '^root:x:' /etc/passwd && [ -f /etc/shadow ] && f=shadow
  umount /etc/$f 2>/dev/null
  sed "s|^root:[^:]*:|root:$hash:|" /etc/$f > $RUN/$f && chmod 600 $RUN/$f
  mount --bind $RUN/$f /etc/$f || { log "ssh off: could not set the password"; return; }
  mkdir -p $XF/ssh   # host key kept on the card so the fingerprint survives restarts
  [ -s $XF/ssh/host_ed25519 ] || $XF/bin/dropbearmulti dropbearkey -t ed25519 -f $XF/ssh/host_ed25519 >/dev/null 2>&1
  # Keys in $XF/ssh/authorized_keys also log in. /root is read-only: a small tmpfs over it holds the .ssh folder.
  if [ -s $XF/ssh/authorized_keys ]; then
    grep -q ' /root tmpfs' /proc/mounts || mount -t tmpfs -o size=64k,mode=755 none /root
    mkdir -p /root/.ssh && chmod 700 /root/.ssh && cp $XF/ssh/authorized_keys /root/.ssh/ && chmod 600 /root/.ssh/authorized_keys
  fi
  $XF/bin/dropbearmulti dropbear -r $XF/ssh/host_ed25519 -p 22 -j -k </dev/null >>$RUN/log 2>&1
  pidof dropbearmulti >/dev/null && log "ssh on port 22" || log "ssh did not start"
}

web() { # boa from the stock firmware with our page, only on 127.0.0.1:8080; tlsd serves it as HTTPS (443) and, when the owner chose no HTTPS, as it is (80).
  # This boa only reads /tmp/boa.conf, so ours replaces the stock one.
  port=${1:-8080}
  listen="#Listen"; [ "$port" = 8080 ] && listen="Listen 127.0.0.1"   # 8080 is behind tlsd; 80 (fallback) is for everyone
  stop boa; sleep 1; for p in $(pidof boa); do kill -9 $p; done   # the stock boa ignores TERM
  sed -e "s|^Port .*|Port $port|" -e "s|^User .*|User root|" -e "s|^Group .*|Group root|" \
      -e "s|^DocumentRoot .*|DocumentRoot $XF/www|" -e "s|^ScriptAlias .*|ScriptAlias /cgi-bin/ $XF/www/cgi-bin/|" \
      -e "s|^ErrorLog .*|ErrorLog $RUN/boa-error.log|" -e "s|^AccessLog .*|# AccessLog|" -e "s|^#*Listen .*|$listen|" \
      /usr/boa/boa.conf > /tmp/boa.conf.new &&
    printf '\nSinglePostLimit 4194304\n' >> /tmp/boa.conf.new &&   # boa refuses more than 1 MB otherwise, and the update package is bigger (17/12/2026)
    mv /tmp/boa.conf.new /tmp/boa.conf
  ( /usr/boa/boa -c /tmp </dev/null >>$RUN/log 2>&1 & )
  log "web on port $port"
  [ "$port" = 8080 ] || return 0
  stop tlsd; ( $XF/bin/tlsd $XF/tls xiaofang-free 8080 $XF/config.txt </dev/null >>$RUN/log 2>&1 & )
  # no HTTPS after 60 s (key not written, binary missing): boa on plain port 80 for everyone, so nobody is locked out
  ( sleep 60; grep -q ':01BB 00000000:0000 0A' /proc/net/tcp || { log "no https: page on port 80"; web 80; } ) &
}

case "$1" in
  all) clock; image; osd; lights; video; motion; rec; ssh; web ;;
  video|image|osd|clock|lights|motion|rec|ssh) $1 ;;
  web) web "$2" ;;
  *) echo "usage: start.sh all | video | image | osd | clock | lights | motion | rec | ssh | web [port]"; exit 2 ;;
esac
