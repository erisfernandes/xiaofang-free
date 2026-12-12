#!/bin/sh
# xiaofang-free boot. The stock firmware runs this file from the card every time the card is mounted, also at power on.
# Nothing is written to the camera's internal memory: remove the card and the camera is stock again.
CARD=$(cd "$(dirname "$0")" && pwd)   # /media/mmcblk0p1, or /media/mmcblk0 on a card without partitions
XF=$CARD/xiaofang
CONF=$XF/config.txt
RUN=/tmp/xf
export PATH=/bin:/sbin:/usr/bin:/usr/sbin
mkdir -p $RUN
[ -f $RUN/booted ] && exit 0   # mounted again (card reinserted): already running
touch $RUN/booted

boot() {
  log() { echo "$(TZ=UTC0 date '+%Y-%m-%d %H:%M:%S') $*" | tee -a $RUN/log >> $XF/boot.log; }
  get() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tr -d '\r' | head -n 1; }
  put() { { grep -v "^$1=" "$CONF" 2>/dev/null; printf '%s=%s\n' "$1" "$2"; } > "$CONF.new" && mv "$CONF.new" "$CONF"; }
  : > $XF/boot.log
  log "xiaofang-free boot"

  # 1. wifi.txt on the card (SSID= and PASSWORD= lines) becomes the camera's Wi-Fi, then is removed
  if [ -f $CARD/wifi.txt ]; then
    s=$(sed -n 's/^SSID=//p' $CARD/wifi.txt | tr -d '\r' | head -n 1)
    p=$(sed -n 's/^PASSWORD=//p' $CARD/wifi.txt | tr -d '\r' | head -n 1)
    if printf '%s' "$s" | grep -Eq '^[^"\\]{1,32}$' && printf '%s' "$p" | grep -Eq '^([^"\\]{8,63})?$'; then
      put WIFI_SSID "$s"; put WIFI_PASS "$p"; log "wifi.txt read: $s"
      # optional IP= line: fixed address, gateway and DNS at .1 of the same network
      ip=$(sed -n 's/^IP=//p' $CARD/wifi.txt | tr -d '\r ' | head -n 1)
      o='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
      if printf '%s' "$ip" | grep -Eq "^$o\.$o\.$o\.$o$"; then
        g=${ip%.*}.1; put NET_MODE manual; put NET_IP "$ip"; put NET_MASK 255.255.255.0; put NET_GW "$g"; put NET_DNS "$g"
        log "wifi.txt: fixed address $ip"
      elif [ -n "$ip" ]; then log "wifi.txt: IP ignored, not an address: $ip"; fi
      rm -f $CARD/wifi.txt
    else
      log "wifi.txt ignored: SSID 1 to 32 characters, PASSWORD empty or 8 to 63, no \" or \\"
    fi
  fi

  # 2. stop the Xiaomi cloud apps (they start a little after the card) and the watchdog that only they feed
  # ends 8 quiet seconds after the last one was seen (it used to wait the whole 40 s), or at 40 s
  n=0; seen=; quiet=0
  while [ $n -lt 40 ]; do
    found=
    for a in test_UP iSC3S iCamera miio_client; do
      for p in $(pidof $a); do kill -9 $p; found=1; log "stopped $a"; done
    done
    # the stock app drives both lights: ours takes over as soon as it is gone
    [ -n "$found" ] && [ -z "$seen" ] && sh $XF/start.sh lights
    [ -n "$found" ] && seen=1
    if [ -n "$found" ]; then quiet=0; elif [ -n "$seen" ]; then quiet=$((quiet + 1)); fi
    [ $quiet -ge 8 ] && break
    n=$((n + 1)); sleep 1
  done
  [ -z "$seen" ] && sh $XF/start.sh lights   # no stock app was running
  # keep this order: Wi-Fi started while the stock apps are still coming up got dropped (12/12/2026)
  if lsmod | grep -q '^snx_wdt'; then
    n=0; until modprobe -rf snx_wdt 2>/dev/null || [ $n -ge 30 ]; do n=$((n + 1)); sleep 2; done
    lsmod | grep -q '^snx_wdt' && log "watchdog still loaded: the camera may restart" || log "watchdog off"
  fi

  # 3. Wi-Fi client
  ssid=$(get WIFI_SSID); pass=$(get WIFI_PASS); name=$(get HOSTNAME)
  [ -n "$name" ] && hostname "$name"
  if [ -n "$ssid" ]; then
    for p in $(pidof wpa_supplicant udhcpc); do kill $p; done
    if printf '%s' "$pass" | grep -Eq '^[0-9a-f]{64}$'; then   # already hashed by wpa_passphrase
      printf 'network={\n\tssid="%s"\n\tscan_ssid=1\n\tpsk=%s\n}\n' "$ssid" "$pass" > $RUN/wpa.conf
    elif [ -n "$pass" ]; then
      printf 'network={\n\tssid="%s"\n\tscan_ssid=1\n\tpsk="%s"\n}\n' "$ssid" "$pass" > $RUN/wpa.conf
    else
      printf 'network={\n\tssid="%s"\n\tscan_ssid=1\n\tkey_mgmt=NONE\n}\n' "$ssid" > $RUN/wpa.conf
    fi
    chmod 600 $RUN/wpa.conf
    touch $RUN/wifi   # status light: blue blinking until connected
    ifconfig wlan0 up
    wpa_supplicant -B -i wlan0 -c $RUN/wpa.conf >/dev/null 2>&1
    if [ "$(get NET_MODE)" = manual ] && [ -n "$(get NET_IP)" ]; then   # values checked by the page API
      ifconfig wlan0 "$(get NET_IP)" netmask "$(get NET_MASK)" up
      gw=$(get NET_GW); [ -n "$gw" ] && route add default gw "$gw" wlan0
      dns=$(get NET_DNS); [ -n "$dns" ] && echo "nameserver $dns" > /etc/resolv.conf
      log "wifi: $ssid, fixed address $(get NET_IP)"
    else
      udhcpc -i wlan0 -b -p /var/run/udhcpc.pid ${name:+-x hostname:$name} >/dev/null 2>&1
      log "wifi: $ssid"
    fi
  else
    touch $RUN/nowifi   # status light: orange
    log "no Wi-Fi set: put wifi.txt on the card"
  fi

  # 4. services: clock, image, date on video, lights, video, page
  sh $XF/start.sh all
  log "services started"
  [ -f $XF/debug.sh ] && sh $XF/debug.sh &   # optional, for development only
}

( boot ) </dev/null >/dev/null 2>&1 &
