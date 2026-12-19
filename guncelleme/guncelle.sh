#!/bin/sh
# nas-hafif güncelleme kurucusu (Mac/Linux). NAS'ta kurulu nas-hafif'in panelini SSH ile günceller.
# Biçimlendirme, çekirdek, açılış bölümü ve yeniden başlatma YOK. Sorun çıkarsa önceki panele kendiliğinden döner.
#   sh guncelle.sh --kontrol [nas-adresi]   yalnız sınar, kurmaz
#   sh guncelle.sh --kur     [nas-adresi]   sınar, kurar, sonucu ölçer
#   sh guncelle.sh --geri-al [nas-adresi]   önceki panele döner
# Adres verilmezse nas-hafif.local. Anahtar: ~/.ssh/nas-hafif (Kur.command üretir), yoksa SSH varsayılanı.
set -eu
SURUM=@SURUM@
OZET=@OZET@
KAYNAK=https://github.com/sohayli/nas-hafif/releases/download/v$SURUM
dur() { echo "DURDU: $*" >&2; exit 1; }
IS=${1:-}; NAS=${2:-nas-hafif.local}
case "$IS" in --kontrol|--kur|--geri-al) ;; *) sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 2 ;; esac
[ "$#" -le 2 ] || dur "fazla değer"
case "$NAS" in ''|-*|*[!a-zA-Z0-9_.:-]*) dur "geçersiz adres: $NAS" ;; esac

# NAS'ın sunucu anahtarı her açılışta yenilenir (kök RAM'de) ve Seagate'inkinden farklıdır: known_hosts'a yazılmaz.
# Parola ya da gizli veri gönderilmez; yalnız kendi ev ağında çalıştır.
n() {
  if [ -f "$HOME/.ssh/nas-hafif" ]; then set -- -i "$HOME/.ssh/nas-hafif" "$@"; fi
  ssh -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -l root "$@"
}
n "$NAS" true || dur "NAS'a SSH ile bağlanılamadı ($NAS). Aynı ağda mısın, ~/.ssh/nas-hafif anahtarı bu bilgisayarda mı? IP adresini ikinci değer olarak ver."

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
UZAK=-
if [ "$IS" != --geri-al ]; then
  P=nas-hafif-$SURUM.nhp
  if [ -f "$(dirname "$0")/$P" ]; then cp "$(dirname "$0")/$P" "$T/p"
  else echo "İndiriliyor: $P"; curl -fsSL --retry 3 -o "$T/p" "$KAYNAK/$P" || dur "paket indirilemedi"; fi
  if command -v sha256sum >/dev/null 2>&1; then O=$(sha256sum < "$T/p"); else O=$(shasum -a 256 < "$T/p"); fi
  [ "${O%% *}" = "$OZET" ] || dur "paketin sağlaması tutmadı; dosyayı yeniden indir"
  UZAK=$(n "$NAS" 'D=/data/.nas-hafif; [ -d $D ] && [ ! -L $D ] && awk "\$2==\"/data\" && \$3==\"ext4\"{k=1} END{exit !k}" /proc/mounts && umask 077 && mkdir -p $D/guncelleme && mktemp -d $D/guncelleme/ssh-XXXXXX') \
    || dur "NAS'ın veri diski bağlı değil ya da bu sistem nas-hafif değil"
  n "$NAS" "cat > '$UZAK/p'" < "$T/p" || dur "paket NAS'a aktarılamadı"
fi

n "$NAS" "sh -s -- '$IS' '$UZAK' '$OZET' '$SURUM'" <<'NASTA'
set -u
IS=$1 D=$2 OZET=$3 SURUM=$4
Y=/data/.nas-hafif/yama; H=$Y/nas-panel
[ "$D" = - ] || trap 'rm -rf "$D"' EXIT
dur() { echo "DURDU: $*" >&2; exit 1; }
tr '\000' '\n' < /proc/device-tree/compatible | grep -qx 'seagate,cumulus' || dur "model desteklenmiyor"
[ -s /etc/nas-hafif-surum ] || dur "bu sistem nas-hafif değil"
grep -q 'yama/nas-panel' /init || dur "bu nas-hafif sürümü panel güncellemesini desteklemiyor"
[ -s /data/.nas-hafif/panel-parola ] || dur "panel parolası kayıtlı değil; önce paneli bir kez aç"

# calisiyor <yol>: panel o dosyadan 12 sn kesintisiz çalışıyor ve cevap veriyor mu (init 10 sn altını bozuk sayar)
pid() { for q in $(pidof nas-panel); do [ "$(readlink /proc/$q/exe)" = "$1" ] && echo "$q"; done | head -1; }
calisiyor() {
  son=''; n=0; t=0
  while [ $t -lt 60 ]; do
    p=$(pid "$1")
    if [ -n "$p" ] && [ "$p" = "$son" ]; then n=$((n+1)); else n=0; fi
    son=$p
    [ $n -ge 12 ] && [ ! -f "$H.bozuk" ] && wget -q -T 5 -O /dev/null http://127.0.0.1/ && return 0
    sleep 1; t=$((t+1))
  done; return 1
}
baslat() { sync; killall nas-panel 2>/dev/null; if [ -f "$H" ]; then calisiyor "$H"; else calisiyor /usr/sbin/nas-panel; fi; }
geri() { rm -f "$H" "$H.bozuk"; [ ! -f "$H.onceki" ] || mv "$H.onceki" "$H"; baslat; }

if [ "$IS" = --geri-al ]; then
  [ -f "$H" ] || dur "geri alınacak güncelleme yok"
  geri || dur "önceki panel cevap vermedi; kayıt: logread | grep nas-panel"
  echo "GERİ ALINDI: önceki panel çalışıyor. Eski ısı/bellek betikleri NAS yeniden başlayınca döner."; exit 0
fi
[ "$(df -Pk /data | awk 'END{print $4}')" -ge 65536 ] || dur "veri diskinde 64 MB boş yer yok"
[ "$(sha256sum < "$D/p" | cut -d' ' -f1)" = "$OZET" ] || dur "paket NAS'a bozuk ulaştı"
tail -c +65 "$D/p" | tar -xzf - -C "$D" VERSION nas-panel || dur "paket açılamadı"
chown root:root "$D/nas-panel"; chmod 755 "$D/nas-panel"
[ "$("$D/nas-panel" surum 2>/dev/null)" = "$SURUM" ] || dur "yeni panel bu cihazda çalışmadı"
echo "KONTROL TAMAM: cihaz uygun, paket sağlam, yeni panel bu cihazda çalışıyor (şu an: $(cat /etc/nas-hafif-surum))."
[ "$IS" = --kur ] || { echo "Hiçbir şey değiştirilmedi."; exit 0; }

mkdir -p "$Y"; rm -f "$H.bozuk" "$H.onceki"
[ ! -f "$H" ] || mv "$H" "$H.onceki"
mv "$D/nas-panel" "$H"
if ! baslat; then
  echo "Yeni panel sağlıklı başlamadı, önceki panele dönülüyor." >&2
  geri && dur "güncelleme kurulmadı; önceki panel çalışıyor"
  dur "önceki panel de cevap vermedi; dosya paylaşımı bundan etkilenmez. Kayıt: logread | grep nas-panel"
fi
echo "KURULDU: nas-hafif panel $SURUM çalışıyor. NAS yeniden başlatılmadı."
v() { cat "/proc/sys/vm/$1"; }
[ "$(v dirty_bytes)" = 33554432 ] && [ "$(v min_free_kbytes)" = 16384 ] && echo "Bellek sınırları: etkin" || echo "UYARI: bellek sınırları uygulanmadı"
[ "$(awk 'NR>1' /proc/swaps | wc -l)" -ge 1 ] && echo "Takas: etkin" || echo "UYARI: takas alanı yok (panel ve bellek sınırları yine de çalışır)"
pidof isi-bekci >/dev/null && grep -q 500mbit /usr/sbin/isi-bekci && echo "Isı bekçisi: yeni sürüm çalışıyor ($(cat /run/isi))" || echo "UYARI: yeni ısı bekçisi çalışmıyor"
pidof crond >/dev/null && grep -q nas-saglik /etc/crontabs/root && echo "Günlük sağlık kontrolü: etkin" || echo "UYARI: zamanlayıcı çalışmıyor"
pidof smbd >/dev/null && echo "Dosya paylaşımı: çalışıyor" || echo "UYARI: dosya paylaşımı (smbd) çalışmıyor"
NASTA
