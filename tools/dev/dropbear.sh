#!/bin/bash
# Builds dropbear (SSH server, MIT license) for the camera with the Bootlin compiler in WSL (~/xf-tc).
# Source: matt.ucc.asn.au/dropbear, checked against the published SHA-256. Output: ~/xf-db/dropbearmulti.
set -e
V=2025.88; SUM=783f50ea27b17c16da89578fafdb6decfa44bb8f6590e5698a4e4d3672dc53d4
X=$(cd "$(dirname "$0")/../.." && pwd)
export PATH=~/xf-tc/armv5-eabi--uclibc--stable-2026.08-1/bin:$PATH
mkdir -p ~/xf-db && cd ~/xf-db
[ -f dropbear-$V.tar.bz2 ] || curl -sSfLO https://matt.ucc.asn.au/dropbear/releases/dropbear-$V.tar.bz2
echo "$SUM  dropbear-$V.tar.bz2" | sha256sum -c -
rm -rf d && mkdir d && python3 -c "import bz2,sys;sys.stdout.buffer.write(bz2.open(sys.argv[1]).read())" dropbear-$V.tar.bz2 | tar x -C d --strip-components=1 && cd d
cp $X/src/dropbear/localoptions.h .
# its raw clock_gettime syscall fills a 64-bit timespec with 32-bit fields; use the wrapped libc call instead
sed -i "s/defined(__linux__) && defined(SYS_clock_gettime)/0/" src/dbutil.c
# time32.c replaces the libc time calls that use syscalls kernel 2.6.35 lacks (see ESTUDO-FANG-HACKS.md)
W="-Wl,--wrap=select,--wrap=clock_gettime,--wrap=gettimeofday,--wrap=time,--wrap=nanosleep,--wrap=ttyname,--wrap=stat,--wrap=stat64"
./configure --host=arm-linux --enable-static --disable-zlib --disable-syslog --disable-lastlog --disable-utmp \
  --disable-utmpx --disable-wtmp --disable-wtmpx --disable-pututline --disable-pututxline \
  CC=arm-linux-gcc LDFLAGS="$W" >/dev/null
arm-linux-gcc -Os -c -o time32.o $X/src/dropbear/time32.c
make -j8 PROGRAMS="dropbear dropbearkey" MULTI=1 LIBS="time32.o" >../build.log 2>&1 || { tail -20 ../build.log; exit 1; }
arm-linux-strip -o ../dropbearmulti dropbearmulti
ls -l ../dropbearmulti
# any time64 syscall left (403 to 422 on ARM) would fail on the camera
arm-linux-objdump -d ../dropbearmulti | grep -oE 'mov(w|)\s+r7, #(40[3-9]|41[0-9]|42[0-2])\b' | sort | uniq -c || true
