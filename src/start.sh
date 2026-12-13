#!/bin/sh
# xiaofang-free services. Usage: start.sh all | video | image | osd | clock | lights | motion | rec | ssh | web [port]
# The system clock runs in local time: the chip draws it on the video as is and has no time zone setting.
XF=$(cd "$(dirname "$0")" && pwd)
CONF=$XF/config.txt
RUN=/tmp/xf
mkdir -p $RUN
get() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tr -d '\r' | head -n 1; }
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
  ( $XF/bin/video -a "$(get USER):$ha1" -l ${low%x*} ${low#*x} </dev/null >>$RUN/log 2>&1 & )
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
      echo 0x0 > $d/bgd-color; echo 0x80 > $d/bgd-transparent
      echo 3 > $d/size   # one step larger than the chip default (2)
      echo 1 > $d/timestamp; echo 1 > $d/enable
    else echo 0 > $d/enable; fi
  done
}

clock() { # NTP gives UTC; shift it to the chosen zone. Repeats every 6 hours.
  pkill_clock
  $XF/bin/settz 0   # the chip would subtract this offset again from the local clock
  ( while :; do
      ntp=$(get NTP); tz=$(get TZ)
      if ntpd -q -n -p "${ntp:-pool.ntp.org}" >/dev/null 2>&1; then   # sets the clock to UTC
        TZ=UTC0 date -s "$(TZ=${tz:-UTC0} date '+%Y-%m-%d %H:%M:%S')" >/dev/null && log "clock synced (${tz:-UTC0})"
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
  $XF/bin/dropbearmulti dropbear -r $XF/ssh/host_ed25519 -p 22 -j -k </dev/null >>$RUN/log 2>&1
  pidof dropbearmulti >/dev/null && log "ssh on port 22" || log "ssh did not start"
}

web() { # boa from the stock firmware with our page. This boa only reads /tmp/boa.conf, so ours replaces the stock one.
  port=${1:-80}
  stop boa; sleep 1; for p in $(pidof boa); do kill -9 $p; done   # the stock boa ignores TERM
  sed -e "s|^Port .*|Port $port|" -e "s|^User .*|User root|" -e "s|^Group .*|Group root|" \
      -e "s|^DocumentRoot .*|DocumentRoot $XF/www|" -e "s|^ScriptAlias .*|ScriptAlias /cgi-bin/ $XF/www/cgi-bin/|" \
      -e "s|^ErrorLog .*|ErrorLog $RUN/boa-error.log|" -e "s|^AccessLog .*|# AccessLog|" \
      /usr/boa/boa.conf > /tmp/boa.conf.new && mv /tmp/boa.conf.new /tmp/boa.conf
  ( /usr/boa/boa -c /tmp </dev/null >>$RUN/log 2>&1 & )
  log "web on port $port"
}

case "$1" in
  all) clock; image; osd; lights; video; motion; rec; ssh; web ;;
  video|image|osd|clock|lights|motion|rec|ssh) $1 ;;
  web) web "$2" ;;
  *) echo "usage: start.sh all | video | image | osd | clock | lights | motion | rec | ssh | web [port]"; exit 2 ;;
esac
