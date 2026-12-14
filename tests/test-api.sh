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
echo "== senha e ligar o SSH juntos chamam o start.sh ssh"
printf '#!/bin/sh\necho "$1" >> %s/chamadas\n' "$XF" > $XF/start.sh; chmod +x $XF/start.sh; : > $XF/chamadas
req POST set 'SSH_HASH=$1$ab$QWFA6Su5OdOKEStlksytC/
SSH=1
' >/dev/null
grep -qx ssh $XF/chamadas && echo "ok: ssh" || { echo "FALHOU: start.sh ssh nao foi chamado"; exit 1; }
echo "== nonce velho ainda vale depois de outros pedidos recusados"
export HTTP_COOKIE=; n=$(req GET state "" | sed -n 's/.*"nonce":"\([0-9a-f]*\)".*/\1/p')
req GET state "" >/dev/null; req GET state "" >/dev/null
P=$(printf '%s:%s' "$H" "$n" | md5sum | cut -c1-32)
req POST login "user=eu
proof=$P
" | grep -q '200 OK' && echo "ok: login com nonce velho" || { echo "FALHOU: nonce velho recusado"; exit 1; }
req POST login "user=eu
proof=$P
" | grep -q '401' && echo "ok: nonce queimado" || { echo "FALHOU: nonce aceito duas vezes"; exit 1; }
echo "== movimento: valores bons gravam, ruins recusam, MD chama o start.sh motion"
export HTTP_COOKIE="xf=$tok"; : > $XF/chamadas
req POST set 'MD=1
MD_LEVEL=high
MD_LANG=pt
MD_URL=http://192.168.1.3/camera
' | tail -n 1 | grep -q '"MD_URL":"http://192.168.1.3/camera"' && echo "ok: movimento gravado" || { echo "FALHOU: movimento nao gravou"; exit 1; }
grep -qx motion $XF/chamadas && echo "ok: motion" || { echo "FALHOU: start.sh motion nao foi chamado"; exit 1; }
for b in 'MD=2' 'MD_LEVEL=max' 'MD_LANG=fr' 'MD_URL=https://ntfy.sh/x' 'MD_URL=http://a/b;reboot' 'MD_URL=http://a/b c' 'MD_URL=http://a/$(id)'; do
  req POST set "$b
" | tail -n 1 | grep -q 'Invalid' || { echo "FALHOU: aceitou $b"; exit 1; }
done; echo "ok: valores ruins recusados"
echo "== gravacao: chaves, lista e download so de nome valido"
req POST set 'REC=schedule
REC_Q=low
REC_FROM=22
REC_TO=6
' | tail -n 1 | grep -q '"REC":"schedule","REC_Q":"low","REC_FROM":"22","REC_TO":"6"' && echo "ok: gravacao gravada" || { echo "FALHOU: gravacao nao gravou"; exit 1; }
grep -qx rec $XF/chamadas && echo "ok: rec" || { echo "FALHOU: start.sh rec nao foi chamado"; exit 1; }
for b in 'REC=sempre' 'REC_Q=max' 'REC_FROM=24' 'REC_TO=-1' 'REC_FROM=07'; do
  req POST set "$b
" | tail -n 1 | grep -q 'Invalid' || { echo "FALHOU: aceitou $b"; exit 1; }
done; echo "ok: valores ruins recusados"
R=${XF%/*}/recordings; mkdir -p $R; printf 'abc' > $R/2026-12-13_14-20-00.mp4; printf 'x' > $R/segredo.txt
req GET recs | tail -n 1 | grep -q '"recs":\[{"n":"2026-12-13_14-20-00.mp4","s":3}\]' && echo "ok: lista" || { echo "FALHOU: lista"; req GET recs; exit 1; }
req GET 'rec&f=2026-12-13_14-20-00.mp4' | grep -q '^abc' && echo "ok: download" || { echo "FALHOU: download"; exit 1; }
for f in segredo.txt '../xiaofang/config.txt' '2026-12-13_14-20-00.mp4/../../x'; do
  req GET "rec&f=$f" | grep -q 'Invalid' || { echo "FALHOU: entregou $f"; exit 1; }
done; echo "ok: download recusa outro nome"
HTTP_COOKIE= req GET 'rec&f=2026-12-13_14-20-00.mp4' | grep -q '401' && echo "ok: download pede login" || { echo "FALHOU: download sem login"; exit 1; }
rm -r $R
echo "== webhook do Home Assistant"
req POST set 'MD_HA=http://192.168.1.3:8123/api/webhook/camera-sala
' | tail -n 1 | grep -q '"MD_HA":"http://192.168.1.3:8123/api/webhook/camera-sala"' && echo "ok: webhook gravado" || { echo "FALHOU: webhook"; exit 1; }
for b in 'MD_HA=http://a/outra/coisa' 'MD_HA=https://a/api/webhook/x' 'MD_HA=http://a/api/webhook/x;id'; do
  req POST set "$b
" | tail -n 1 | grep -q 'Invalid' || { echo "FALHOU: aceitou $b"; exit 1; }
done; echo "ok: webhook ruim recusado"
echo "== dois salvamentos ao mesmo tempo nao apagam um ao outro"
for i in 1 2 3 4 5 6 7 8; do
  req POST set 'TZ=<-03>3
' >/dev/null & req POST set "REC_FROM=$i
" >/dev/null & req POST set 'NTP=pool.ntp.org
' >/dev/null & wait
  grep -q '^TZ=<-03>3$' $XF/config.txt && grep -q "^REC_FROM=$i$" $XF/config.txt && grep -q '^NTP=pool.ntp.org$' $XF/config.txt || { echo "FALHOU: chave perdida na rodada $i"; cat $XF/config.txt; exit 1; }
done; echo "ok: nenhuma chave perdida"
echo "== dias a manter e espaco livre"
req POST set 'REC_DAYS=7
REC_FREE=20
' | tail -n 1 | grep -q '"REC_DAYS":"7","REC_FREE":"20"' && echo "ok: retencao gravada" || { echo "FALHOU: retencao"; exit 1; }
for b in 'REC_DAYS=8' 'REC_DAYS=-1' 'REC_FREE=50' 'REC_FREE=0'; do
  req POST set "$b
" | tail -n 1 | grep -q 'Invalid' || { echo "FALHOU: aceitou $b"; exit 1; }
done; echo "ok: retencao ruim recusada"
echo "== microfone"
: > $XF/chamadas
req POST set 'MIC=low
' | tail -n 1 | grep -q '"MIC":"low"' && echo "ok: microfone gravado" || { echo "FALHOU: microfone"; exit 1; }
sleep 1; grep -qx video $XF/chamadas && echo "ok: video reinicia" || { echo "FALHOU: video nao reiniciou"; exit 1; }
req POST set 'MIC=max
' | tail -n 1 | grep -q 'Invalid' && echo "ok: microfone ruim recusado" || { echo "FALHOU: aceitou MIC=max"; exit 1; }
