#!/bin/sh
set -eu
BASE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT HUP INT TERM
mkdir -p "$T/proc/sys/vm" "$T/sys/class/block/sda7" "$T/bin" "$T/data/.nas-hafif"
# Yalnız blok aygıt-varlık testi macOS fixture'ına çevrilir; üretim scripti değişmez.
sed 's/\[ -b "$DEV" \]/[ -f "$NAS_BELLEK_BLOCK_FIXTURE" ]/' "$BASE/../panel/ek/nas-bellek" > "$T/nas-bellek"
export NAS_BELLEK_PROC="$T/proc" NAS_BELLEK_SYS="$T/sys" NAS_BELLEK_BLOCK_FIXTURE="$T/block" NAS_BELLEK_DATA="$T/data"
export PATH="$T/bin:$PATH" TEST_ROOT="$T"
touch "$T/block"
printf 'Filename Type Size Used Priority\n' > "$T/proc/swaps"
echo "/dev/loop0 $T/data ext4 rw,noatime 0 0" > "$T/proc/mounts"
echo 1048576 > "$T/sys/class/block/sda7/size"
for k in min_free_kbytes dirty_background_bytes dirty_bytes swappiness vfs_cache_pressure; do echo 100 > "$T/proc/sys/vm/$k"; done
cat > "$T/bin/blkid" <<'SH'
#!/bin/sh
if [ "$1" = /dev/sda7 ]; then cat "$TEST_ROOT/type"
elif [ -f "$TEST_ROOT/filetype" ]; then cat "$TEST_ROOT/filetype"; fi
SH
cat > "$T/bin/stat" <<'SH'
#!/bin/sh
case "$2" in
 %u) echo 0;;
 %a) echo 700;;
 '%u:%a:%s:%h') if [ -f "$TEST_ROOT/badsize" ]; then echo 0:600:12:1; else echo 0:600:1073741824:1; fi;;
 *) exit 1;;
esac
SH
cat > "$T/bin/df" <<'SH'
#!/bin/sh
printf 'Filesystem 1024-blocks Used Available Capacity Mounted\n'
printf 'fixture 2000000 0 %s 0%% fixture\n' "$(cat "$TEST_ROOT/free")"
SH
cat > "$T/bin/dd" <<'SH'
#!/bin/sh
[ ! -f "$TEST_ROOT/ddfail" ] || exit 1
printf '%s\n' "$*" >> "$TEST_ROOT/ddcalls"
# Fixture allocation only; no actual GiB write.
SH
cat > "$T/bin/mkswap" <<'SH'
#!/bin/sh
[ "$1" = "$NAS_BELLEK_DATA/.nas-hafif/swapfile" ] || exit 55
[ -f "$1" ] && [ ! -L "$1" ] || exit 56
echo "$1" >> "$TEST_ROOT/formatcalls"
echo 'TYPE="swap"' > "$TEST_ROOT/filetype"
SH
cat > "$T/bin/swapon" <<'SH'
#!/bin/sh
[ ! -f "$TEST_ROOT/fail" ] || exit 1
echo "$1" >> "$TEST_ROOT/calls"
echo "$1 partition 524288 0 -2" >> "$NAS_BELLEK_PROC/swaps"
SH
cat > "$T/bin/swapoff" <<'SH'
#!/bin/sh
[ ! -f "$TEST_ROOT/fail" ] || exit 1
awk -v d="$1" '$1!=d' "$NAS_BELLEK_PROC/swaps" > "$TEST_ROOT/new"
mv "$TEST_ROOT/new" "$NAS_BELLEK_PROC/swaps"
SH
chmod +x "$T/bin/"*
echo '/dev/sda7: TYPE="swap"' > "$T/type"
echo 2000000 > "$T/free"
run() { sh "$T/nas-bellek" "$@" >/dev/null; }
reject() { if run "$@" 2>/dev/null; then echo "FAIL expected rejection: $*" >&2; exit 1; fi; }
run uygula --dry-run
[ "$(cat "$T/proc/sys/vm/swappiness")" = 100 ]; [ ! -f "$T/calls" ]
echo '/dev/sda7 /somewhere ext4 rw 0 0' >> "$T/proc/mounts"
reject uygula
sed '$d' "$T/proc/mounts" > "$T/new"; mv "$T/new" "$T/proc/mounts"
echo 99999999 > "$T/sys/class/block/sda7/size"; reject uygula
echo 1048576 > "$T/sys/class/block/sda7/size"
run hazirla; [ ! -f "$T/formatcalls" ]
run uygula; run uygula
[ "$(wc -l < "$T/calls" | tr -d ' ')" = 1 ]
[ "$(cat "$T/proc/sys/vm/swappiness")" = 10 ]
[ "$(cat "$T/proc/sys/vm/vfs_cache_pressure")" = 100 ]
[ "$(cat "$T/proc/sys/vm/dirty_bytes")" = 33554432 ]
touch "$T/fail"; reject kapat; rm "$T/fail"
run kapat; run kapat
# No partition: boot refuses creation, prepare dry-run never allocates.
rm "$T/block"
reject uygula
run hazirla --dry-run; [ ! -e "$T/data/.nas-hafif/swapfile" ]
echo 1200000 > "$T/free"; reject hazirla; echo 2000000 > "$T/free"
ln -s "$T/victim" "$T/data/.nas-hafif/swapfile"; reject hazirla
[ -L "$T/data/.nas-hafif/swapfile" ]; rm "$T/data/.nas-hafif/swapfile"
touch "$T/ddfail"; reject hazirla
[ ! -e "$T/data/.nas-hafif/swapfile" ]; [ ! -e "$T/data/.nas-hafif/.swap-hazirla.lock" ]; [ ! -f "$T/formatcalls" ]
rm "$T/ddfail"
# Non-swap partition must remain untouched and use the file path.
touch "$T/block"; echo 'TYPE="ext4"' > "$T/type"
run hazirla; run hazirla
[ "$(wc -l < "$T/formatcalls" | tr -d ' ')" = 1 ]
grep -q 'bs=1048576 count=1024' "$T/ddcalls"
run uygula; run uygula
[ "$(wc -l < "$T/calls" | tr -d ' ')" = 2 ]
echo '/dev/other partition 123 0 -2' >> "$T/proc/swaps"
run kapat; grep -q '^/dev/other ' "$T/proc/swaps"
touch "$T/badsize"; reject hazirla; rm "$T/badsize"
echo 'TYPE="ext4"' > "$T/filetype"; reject hazirla
[ "$(wc -l < "$T/formatcalls" | tr -d ' ')" = 1 ]
if NAS_BELLEK_SWAP=/dev/sda8 sh "$T/nas-bellek" uygula 2>/dev/null; then exit 1; fi
echo 'PASS: partition guards, file fallback, no boot allocation, dry-run, symlink, space, allocation cleanup, format only new, idempotence, swapoff isolation'
