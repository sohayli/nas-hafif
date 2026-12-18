#!/bin/sh
# NAS yük testi (15.11 kullanıcı: "izlerken donacak mı, 4K ile kaç dakika sonra donacak"):
# A) 30 dk 4K izleme yükü: DLNA (TV'nin yolu) üzerinden 100 Mbit/sn okuma
# B) 15 dk en kötü durum: tam hız okuma (büyük kopya / çok akış)
# 30 sn'de bir: işlemci/disk °C, ısı kısıtı, NAS yükü, gerçek akış hızı, NAS cevap süresi. Kayıt: test/yuk-testi.log
NAS=192.168.2.100; LOG="$(dirname "$0")/yuk-testi.log"; : > "$LOG"
A_DK=${A_DK:-30}; B_DK=${B_DK:-15}
yaz() { echo "$(date +%T) $*" | tee -a "$LOG"; }

# hazırlık: 8 GB test dosyası (sıfır veri; NAS için içerik fark etmez, okunan bayt eder) + TV akışı /Depo
ssh nas 'export PATH=/usr/sbin:/usr/bin:/sbin:/bin
  [ -f /data/Depo/yuk-testi.ts ] || dd if=/dev/zero of=/data/Depo/yuk-testi.ts bs=1M count=8192 2>/dev/null
  echo "{\"acik\":true,\"klasor\":\"/Depo\"}" > /data/.nas-hafif/tv.json; sync
  P=/data/.nas-hafif/yama/nas-panel; [ -x $P ] || P=nas-panel
  killall nas-panel; sleep 1; (setsid sh -c "$P 2>&1 | logger -t nas-panel" </dev/null >/dev/null 2>&1 &); sleep 3; ls -la /data/Depo/yuk-testi.ts' | tee -a "$LOG"
URL=""; for p in yuk-testi.ts /yuk-testi.ts; do
  [ "$(curl -s -o /dev/null -w '%{http_code}' -r 0-0 "http://$NAS:8200/res?path=$p")" = 206 ] && URL="http://$NAS:8200/res?path=$p" && break; done
[ -n "$URL" ] || { yaz "DLNA adresi bulunamadı, dur"; exit 1; }
yaz "DLNA: $URL"

olc() { # NAS tarafı: gönderilen bayt, işlemci boş/toplam, sıcaklık
  ssh -o ConnectTimeout=10 -o BatchMode=yes nas 'awk "/eth0/{print \$10}" /proc/net/dev; head -1 /proc/stat; cat /run/isi; cut -d" " -f1 /proc/loadavg' 2>/dev/null | tr '\n' ' '; }

asama() { # $1 ad, $2 dakika, $3 curl hız sınırı ("" = sınırsız)
  AD=$1
  yaz "== $1 başladı ($2 dk) =="
  ( while :; do curl -s -o /dev/null ${3:+--limit-rate $3} "$URL" || sleep 1; done ) & OKU=$!
  son=$(( $(date +%s) + $2 * 60 )); onceki=""; dur=0; enc=0; maxc=0; maxd=0; kisit=""
  while [ "$(date +%s)" -lt $son ]; do
    sleep 30; t0=$(date +%s); o=$(olc); gec=$(( $(date +%s) - t0 ))
    if [ -z "$o" ]; then yaz "!! NAS CEVAP VERMİYOR (ssh 10 sn)"; dur=$((dur+1)); continue; fi
    set -- $o   # tx cpu u n s i ... islemci= disk= hiz= yuk
    tx=$1; bos=$6; top=0; for x in $3 $4 $5 $6 $7 $8 $9; do top=$((top+x)); done
    isl=$(echo "$o" | sed -n 's/.*islemci=\([0-9]*\)C.*/\1/p'); dsk=$(echo "$o" | sed -n 's/.*disk=\([0-9]*\)C.*/\1/p')
    hiz=$(echo "$o" | sed -n 's/.*hiz=\([a-z0-9]*\).*/\1/p'); yuk=$(echo "$o" | awk '{print $NF}')
    if [ -n "$onceki" ]; then
      set -- $onceki; mbit=$(( (tx - $1) * 8 / 30 / 1000000 )); mesgul=$(( 100 - 100 * (bos - $2) / (top - $3 + 1) ))
      [ $mbit -lt 5 ] && { yaz "!! AKIŞ DURDU/ÇOK YAVAŞ: ${mbit} Mbit"; dur=$((dur+1)); }
      yaz "akış ${mbit} Mbit/sn | işlemci ${isl}°C %${mesgul} meşgul | disk ${dsk}°C | kısıt ${hiz} | yük ${yuk} | ssh ${gec} sn"
      [ "${isl:-0}" -gt $maxc ] && maxc=$isl; [ "${dsk:-0}" -gt $maxd ] && maxd=$dsk; [ "$hiz" != tam ] && kisit="$kisit $hiz"
    fi
    onceki="$tx $bos $top"
  done
  kill $OKU 2>/dev/null; pkill -f "curl -s -o /dev/null.*$NAS:8200" 2>/dev/null
  yaz "== $AD bitti: en yüksek işlemci ${maxc}°C, disk ${maxd}°C, kısıt:${kisit:- yok}, donma/durma: $dur =="
}
asama "A: 4K izleme (100 Mbit)" $A_DK 12500k
asama "B: en kötü durum (tam hız)" $B_DK ""
ssh nas 'rm -f /data/Depo/yuk-testi.ts; cat /run/isi' | tee -a "$LOG"
yaz "TEST BİTTİ"
