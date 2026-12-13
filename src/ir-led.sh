#!/bin/sh
# xiaofang-free: night vision (IR) and status lights. Reads settings from $CONF every loop.
#   IR_MODE  = auto | on | off       (auto uses the light sensor)
#   LED_MODE = auto | blue | orange | off
#              auto: orange blinking while starting, blue blinking while connecting, blue when connected,
#                    orange when something failed (no Wi-Fi set, or 1 minute without connecting)
# Uses the camera's own tools: gpio_aud (light sensor, IR LEDs), gpio_ms1 (IR-cut filter),
# gpio_led (orange light) and GPIO4 in sysfs (blue light, active low).
CONF=${CONF:-$(cd "$(dirname "$0")" && pwd)/config.txt}
G=/sys/class/gpio
RUN=/tmp/xf; mkdir -p $RUN
setting() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | tr -d '\r' | head -n 1; }

ir_init() {
  gpio_aud write 1 1 0   # output, low (as the stock firmware leaves it)
  gpio_aud write 0 2 1   # pin 2 is the light sensor (input)
  gpio_aud write 1 0 0   # pin 0 drives the IR LEDs: off
}
# The IR-cut filter moves while gpio_ms1 pin 2 pulses; the IR LED pin sets the direction.
ir_day()   { gpio_ms1 -n 2 -m 1 -v 1; gpio_aud write 1 0 0; gpio_ms1 -n 2 -m 1 -v 0; s=$(setting SATURATION); echo ${s:-64} > /proc/isp/filter/saturation; }
ir_night() { echo 0x0 > /proc/isp/filter/saturation; gpio_ms1 -n 2 -m 1 -v 0; gpio_aud write 1 0 1; gpio_ms1 -n 2 -m 1 -v 1; }

led_init() { [ -d $G/gpio4 ] || echo 4 > $G/export 2>/dev/null; echo out > $G/gpio4/direction 2>/dev/null; }
led() { # $1 = blue | orange | off
  case $1 in
    blue)   gpio_led -n 3 -m 1 -v 0; echo 0 > $G/gpio4/value 2>/dev/null ;;   # old color off first: both on reads as white
    orange) echo 1 > $G/gpio4/value 2>/dev/null; gpio_led -n 3 -m 1 -v 1 ;;
    *)      echo 1 > $G/gpio4/value 2>/dev/null; gpio_led -n 3 -m 1 -v 0 ;;
  esac
}
# a fixed address is set before Wi-Fi joins: also require the access point, or blue lies (12/12/2026)
online() { iwconfig wlan0 2>/dev/null | grep -q 'Access Point: [0-9A-Fa-f][0-9A-Fa-f]:' && ifconfig wlan0 2>/dev/null | grep -q 'inet addr' && route -n | grep -q '^0\.0\.0\.0'; }

ir_init; led_init; led off   # clear whatever the stock app left on (white = both)
ir_now=; led_now=; addr=; dark=0; bright=0; tick=0; trying=0
while :; do
  tick=$(( (tick + 1) % 4 ))   # blink: on 1.5 s, off 0.5 s
  # IR: auto needs 3 equal readings in a row so a passing shadow does not flip it
  case $(setting IR_MODE) in
    on)  want=night ;;
    off) want=day ;;
    *)   if [ "$(gpio_aud read 2)" = 1 ]; then bright=$((bright + 1)); dark=0; else dark=$((dark + 1)); bright=0; fi
         want=$ir_now
         [ $bright -ge 6 ] && want=day     # 6 half-second readings: 3 seconds, as before
         [ $dark -ge 6 ] && want=night
         [ -z "$want" ] && want=day ;;
  esac
  if [ "$want" != "$ir_now" ]; then ir_$want; ir_now=$want; echo $want > $RUN/ir; fi

  case $(setting LED_MODE) in
    blue|orange|off) l=$(setting LED_MODE) ;;
    *) if online; then l=blue; trying=0
         a=$(ifconfig wlan0 | sed -n 's/.*inet addr:\([0-9.]*\).*/\1/p')   # the address on the card, to find the page
         [ "$a" != "$addr" ] && printf 'http://%s\r\n' "$a" > "$(dirname "$CONF")/../endereco.txt" && addr=$a
       elif [ -f $RUN/nowifi ]; then l=orange
       elif [ -f $RUN/wifi ]; then
         trying=$((trying + 1)); if [ $trying -ge 120 ]; then l=orange; else l=blue-blink; fi   # 120 half seconds
       else l=orange-blink; fi ;;
  esac
  case $l in
    *-blink) if [ $tick != 0 ]; then want_led=${l%-blink}; else want_led=off; fi ;;
    *) want_led=$l ;;
  esac
  # only on a change: gpio_led flickers the light when told the same thing again
  if [ "$want_led" != "$led_now" ]; then led $want_led; led_now=$want_led; fi
  echo ${l%-blink} > $RUN/led
  usleep 500000 2>/dev/null || sleep 1
done
