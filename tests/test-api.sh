# Run in Linux with busybox installed: bash tests/test-api.sh. Runs the CGI in WSL against a scratch config: setup, login with a proof, set, bad values.
set -u
A=$(cd "$(dirname "$0")/.." && pwd)/www/cgi-bin/api
export XF=$(mktemp -d); export REQUEST_METHOD=GET HTTP_X_XF=1 HTTP_COOKIE=
B=$(mktemp -d); for a in hexdump sed grep tr dd md5sum cut date head tail; do ln -s /usr/bin/busybox $B/$a; done; export PATH=$B:$PATH
req() { # req METHOD ACTION BODY
  export REQUEST_METHOD=$1 QUERY_STRING=$2 CONTENT_LENGTH=$(printf '%s' "$3" | wc -c)
  printf "%s" "$3" | busybox sh $A
}
echo "== state sem sessao"; r=$(req GET state ""); echo "$r" | head -n 1; echo "$r" | tail -n 1
H=$(printf 'eu:xiaofang-free:senha123' | md5sum | cut -c1-32)
echo "== setup"; r=$(req POST setup "user=eu
ha1=$H
"); echo "$r" | grep -E 'Status|Set-Cookie'
tok=$(echo "$r" | sed -n 's/.*xf=\([0-9a-f]*\);.*/\1/p'); export HTTP_COOKIE="xf=$tok"
echo "== setup de novo (tem que negar)"; req POST setup "user=x
ha1=$H
" | head -n 1
echo "== set ok"; req POST set "IR_MODE=on
LOW=480x270
BRIGHTNESS=100
" | tail -n 1 | grep -o '"cfg":.*'
echo "== set ruim"; req POST set 'IR_MODE=on;reboot
' | tail -n 1
req POST set 'BRIGHTNESS=999
' | tail -n 1
req POST set 'TZ=$(id)
' | tail -n 1
echo "== sem cabecalho X-XF"; HTTP_X_XF= req POST set 'IR_MODE=off
' | tail -n 1
echo "== login"; export HTTP_COOKIE=; r=$(req GET state ""); n=$(echo "$r" | sed -n 's/.*"nonce":"\([0-9a-f]*\)".*/\1/p')
P=$(printf '%s:%s' "$H" "$n" | md5sum | cut -c1-32)
req POST login "user=eu
proof=$P
" | grep -E 'Status|Set-Cookie' | sed 's/xf=[0-9a-f]*/xf=.../'
echo "== mesmo nonce de novo (tem que negar)"; req POST login "user=eu
proof=$P
" | head -n 1
echo "== config"; cat $XF/config.txt | sed 's/HA1=.*/HA1=.../'
echo "== rede e ssh ok"; export HTTP_COOKIE="xf=$tok"; req POST set 'NET_MODE=manual
NET_IP=192.168.1.50
NET_MASK=255.255.255.0
NET_GW=192.168.1.1
NET_DNS=
PROXY=http://192.168.1.2:3128
SSH=1
SSH_HASH=$1$ab$QWFA6Su5OdOKEStlksytC/
' | tail -n 1 | grep -oE '"ssh_pass":[a-z]+|"NET_IP":"[^"]*"|"PROXY":"[^"]*"' | tr '\n' ' '; echo
echo "== rede e ssh ruins (todos Invalid)"
for b in 'NET_IP=192.168.1.300' 'NET_IP=1.2.3.4;reboot' 'NET_MODE=static' 'PROXY=$(id):80' 'SSH=2' 'SSH_HASH=abc' 'SSH_HASH=$1$ab$x:0:0:root'; do req POST set "$b
" | tail -n 1; done
