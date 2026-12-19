#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' 0
export T
mkdir -p "$T/bin" "$T/run" "$T/proc/sys/vm" "$T/usr/sbin"
# Üretimde kök yolu override yok; test kopyasının yalnız sabit yolları değiştirilir.
sed "s|/run/|$T/run/|g; s|/proc/|$T/proc/|g; s|/usr/sbin/|$T/usr/sbin/|g" "$ROOT/../panel/ek/nas-saglik" > "$T/check"
cat > "$T/bin/nas-bellek" <<'MOCK'
#!/bin/sh
echo repair >> "$T/calls"
[ ! -f "$T/fail" ] || exit 1
for pair in min_free_kbytes:16384 dirty_background_bytes:8388608 dirty_bytes:33554432 swappiness:10; do
 echo "${pair#*:}" > "$T/proc/sys/vm/${pair%:*}"
done
printf 'Filename Type Size Used Priority\n/dev/sda7 partition 524272 0 -2\n' > "$T/proc/swaps"
MOCK
cat > "$T/bin/pidof" <<'MOCK'
#!/bin/sh
[ -f "$T/alive" ]
MOCK
cat > "$T/bin/stat" <<'MOCK'
#!/bin/sh
[ ! -f "$T/stale" ] || { echo 0; exit; }
date +%s
MOCK
cat > "$T/bin/logger" <<'MOCK'
#!/bin/sh
echo "$*" >> "$T/log"
MOCK
cat > "$T/usr/sbin/isi-bekci" <<'MOCK'
#!/bin/sh
touch "$T/alive"
rm -f "$T/stale"
echo 'islemci=60C disk=38C hiz=tam' > "$T/run/isi"
echo start >> "$T/starts"
MOCK
chmod +x "$T/bin/"* "$T/usr/sbin/isi-bekci"
PATH="$T/bin:$PATH"; export PATH
touch "$T/alive"
echo 'islemci=60C disk=38C hiz=tam' > "$T/run/isi"
sh "$T/check"
[ "$(wc -l < "$T/calls" | tr -d ' ')" = 1 ]
sh "$T/check"
[ "$(wc -l < "$T/calls" | tr -d ' ')" = 1 ]
touch "$T/fail"; echo 0 > "$T/proc/sys/vm/swappiness"
if sh "$T/check"; then echo 'HATA: başarısız onarım saklandı'; exit 1; fi
rm "$T/fail"; sh "$T/check"
rm "$T/alive"; touch "$T/stale"
sh "$T/check"
[ "$(wc -l < "$T/starts" | tr -d ' ')" = 1 ]
sh "$T/check"
[ "$(wc -l < "$T/starts" | tr -d ' ')" = 1 ]
echo 'OK: onarım, geri okuma, idempotence, hata, bekçi yeniden başlatma'
