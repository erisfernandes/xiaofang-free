#!/bin/bash
# Builds the release from the sources, in Linux (WSL) with the Bootlin armv5 uClibc toolchain in ~/xf-tc.
#   bash tools/build.sh            -> dist/xiaofang-free-<version>.zip (copy to a FAT32 card)
#                                      dist/xiaofang-free-<version>.tar (Sistema, Atualizar, on the page)
#                                      dist/SHA256SUMS
# The dev bridge (tools/dev/debug.sh) never goes in. Dropbear comes from tools/dev/dropbear.sh (~/xf-db).
set -euo pipefail
X=$(cd "$(dirname "$0")/.." && pwd)
T=~/xf-tc/armv5-eabi--uclibc--stable-2026.08-1/bin/arm-linux
V=$(sed -n "s/^const VERSION = '\([0-9.]*\)';/\1/p" $X/www/app.js)
[ -n "$V" ] || { echo "VERSION not found in www/app.js"; exit 1; }
grep -q "\"version\":\"$V\"" $X/www/cgi-bin/api || { echo "www/cgi-bin/api does not say version $V"; exit 1; }
[ -x ~/xf-db/dropbearmulti ] || bash $X/tools/dev/dropbear.sh

W=$(mktemp -d); trap 'rm -rf $W' EXIT
P=$W/card/xiaofang; mkdir -p $P/bin
$T-gcc -static -Os -std=gnu99 -Wall -Wextra -Wno-unused-parameter -o $P/bin/video $X/src/video.c -lpthread
$T-gcc -static -Os -std=gnu99 -Wall -o $P/bin/settz $X/src/settz.c
# tlsd (HTTPS of the page) with mbedTLS 3.6.2 (Apache-2.0), official release from github.com/Mbed-TLS/mbedtls in ~/xf-mbedtls
M=~/xf-mbedtls/mbedtls-3.6.2
[ -f $M/library/libmbedtls.a ] || { [ -d $M ] || { mkdir -p ~/xf-mbedtls && curl -fsSL https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.2/mbedtls-3.6.2.tar.bz2 | tar -xj -C ~/xf-mbedtls; }
  make -C $M/library -j4 CC=$T-gcc AR=$T-ar CFLAGS=-Os static >/dev/null; }
$T-gcc -static -Os -std=gnu99 -Wall -I$M/include -o $P/bin/tlsd $X/src/tlsd.c -L$M/library -lmbedtls -lmbedx509 -lmbedcrypto
$T-strip $P/bin/video $P/bin/settz $P/bin/tlsd
cp ~/xf-db/dropbearmulti $P/bin/
cp $X/src/start.sh $X/src/ir-led.sh $X/src/md.sh $X/src/rec.sh $X/src/osd-font.bin $P/
cp -r $X/www $P/
mkdir -p $P/licenses; cp $M/LICENSE $P/licenses/mbedtls.txt; cp ~/xf-db/d/LICENSE $P/licenses/dropbear.txt   # Apache-2.0 and MIT ask for the notice to travel with the binaries
cp $X/src/snx_autorun.sh $W/card/
printf 'SSID=\r\nPASSWORD=\r\nIP=\r\n' > $W/card/wifi.txt   # Windows line ends: opens right in Notepad; the camera strips \r
find $W/card -type f \( -name '*.sh' -o -name api -o -name '*.html' -o -name '*.css' -o -name '*.js' \) -exec sed -i 's/\r$//' {} +
sed -i "s/?v=dev/?v=$V/g" $P/www/index.html   # new file names per version, so browsers fetch the new page
chmod +x $W/card/snx_autorun.sh $P/bin/* $P/*.sh $P/www/cgi-bin/api

D=$X/dist; mkdir -p $D; rm -f $D/xiaofang-free-$V.*
tar -C $W/card -cf $D/xiaofang-free-$V.tar snx_autorun.sh xiaofang   # update: no wifi.txt
(cd $W/card && python3 - "$D/xiaofang-free-$V.zip" <<'PY'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk('.'):
        for f in sorted(files):
            p = os.path.join(root, f)[2:]
            i = zipfile.ZipInfo.from_file(p, p)
            i.external_attr = (0o755 if os.access(p, os.X_OK) else 0o644) << 16
            with open(p, 'rb') as fh: z.writestr(i, fh.read(), zipfile.ZIP_DEFLATED)
PY
)
(cd $D && sha256sum xiaofang-free-$V.zip xiaofang-free-$V.tar > SHA256SUMS)
ls -l $D; cat $D/SHA256SUMS
