#!/bin/bash
# nas-hafif kurulumu (Mac): Seagate Personal Cloud'a hafif sistemi kurar. Çift tıkla (ilk sefer: sağ tık → Aç).
# Seagate sistemi ve dosyaların silinmez; ilk açılış tek seferlik, fişi çekip takınca Seagate geri gelir.
cd "$(dirname "$0")" || exit 1
CP="/tmp/nh-ssh-$$"; D=/tmp/nh-kur
trap 'ssh -S "$CP" -O exit x >/dev/null 2>&1' EXIT
dur() { printf '\n❌ %s\n\n' "$*"; read -r -p "Kapatmak için Enter'a bas…" _; exit 1; }
printf '\n== nas-hafif kurulumu ==\nNAS ile Mac Ethernet kablosuyla bağlı ve NAS açık olsun. Süre: ~10 dakika.\n\n'
shasum -a 256 -c SHA256SUMS >/dev/null 2>&1 || dur "Kurulum dosyaları bozuk. Zip'i yeniden indir."

seagate_mi() { curl -s -m 2 -X POST -d '{}' "http://$1/api/external/8.0/system.System.get_infos" 2>/dev/null | grep -Eq '"vendor_name" *: *"Seagate"'; }
bul() {
  local ad ip ag
  # 1) Bonjour adları (doğrudan kabloda NAS 169.254.x.x alır; adıyla bulunur)
  for ad in PersonalCloud $( (dns-sd -B _smb._tcp local. & p=$!; sleep 4; kill $p) 2>/dev/null | awk '/ Add /{ $1=$2=$3=$4=$5=$6=""; sub(/^ +/, ""); print }' | tr ' ' '-' | sort -u); do
    ip=$(ping -c1 -t2 "$ad.local" 2>/dev/null | sed -n 's/^PING [^(]*(\([0-9.]*\)).*/\1/p')
    [ -n "$ip" ] && seagate_mi "$ip" && { echo "$ip"; return; }
  done
  # 2) Mac'in bağlı olduğu ağlar (NAS modeme takılıysa)
  for ag in $(ifconfig | awk '/inet / && $2 !~ /^(127|169\.254)\./ {split($2, a, "."); print a[1]"."a[2]"."a[3]}' | sort -u); do
    ip=$(seq 1 254 | xargs -P 64 -I{} sh -c 'curl -s -m 2 -X POST -d "{}" "http://$0.{}/api/external/8.0/system.System.get_infos" 2>/dev/null | grep -Eq "\"vendor_name\" *: *\"Seagate\"" && echo $0.{}' "$ag" | head -1)
    [ -n "$ip" ] && { echo "$ip"; return; }
  done
}

echo "1/4 NAS aranıyor (en çok 1 dakika)…"
IP=$(bul)
while [ -z "$IP" ]; do
  echo "NAS bulunamadı. Kablo takılı ve NAS'ın ışığı sabit mi? 1 dakika bekleyip Enter'a bas,"
  read -r -p "ya da NAS'ın IP adresini yaz: " IP
  [ -z "$IP" ] && IP=$(bul)
  [ -n "$IP" ] && ! seagate_mi "$IP" && { echo "$IP Seagate NAS değil."; IP=""; }
done
echo "   bulundu: $IP"
nc -z -G 3 "$IP" 22 2>/dev/null || dur "NAS'ta SSH kapalı. Tarayıcıda http://$IP aç, Seagate ayarlarından SSH'yi aç, sonra bu dosyayı yeniden çalıştır."

echo; read -r -p "2/4 Seagate kullanıcı adın (Seagate'e girerken yazdığın): " KU
KU=$(printf '%s' "$KU" | tr 'A-Z' 'a-z' | tr -d ' ')
case "$KU" in ''|*[!a-z0-9_-]*) dur "Kullanıcı adında yalnız harf, rakam, - ve _ olabilir." ;; esac
echo "   Seagate parolanı soracak (yazarken ekranda görünmez)."
ssh -fNM -S "$CP" -o ControlPersist=1800 -o StrictHostKeyChecking=accept-new -o PubkeyAuthentication=no "$KU@$IP" \
  || dur "Giriş olmadı: kullanıcı adı ya da parola yanlış."
R() { ssh -S "$CP" x "$@"; }

echo "3/4 Dosyalar gönderiliyor (25 MB)…"
[ -f ~/.ssh/nas-hafif ] || { mkdir -p ~/.ssh && ssh-keygen -q -t ed25519 -N "" -C nas-hafif -f ~/.ssh/nas-hafif; }   # sonraki güncellemeler için
R "rm -rf $D && mkdir -p $D" || dur "NAS'a yazılamadı."
for f in uImage armada-370-n090103.dtb seagate-kur.sh; do R "cat > $D/$f" < "$f" || dur "$f gönderilemedi."; done
R "cat > $D/nh.pub" < ~/.ssh/nas-hafif.pub
md5 -r uImage armada-370-n090103.dtb | awk '{print $1"  "$2}' | R "cat > $D/md5"

echo "4/4 Kurulum: önce kontrol eder, onayını ister. Parolanı bir kez daha soracak."
ssh -S "$CP" -t x "sudo sh $D/seagate-kur.sh $KU" || dur "Kurulum durdu. Yukarıdaki DURDU satırının ekran görüntüsünü gönder. Seagate aynen çalışıyor."

echo; echo "NAS yeniden başlıyor: 2–5 dakika bekle…"
sleep 60
for i in $(seq 60); do curl -s -m 3 -o /dev/null http://nas-hafif.local/ && break; sleep 5; done
curl -s -m 3 -o /dev/null http://nas-hafif.local/ || dur "nas-hafif 6 dakikada açılmadı. NAS'ı güç düğmesiyle kapatıp aç: Seagate geri gelir."
open http://nas-hafif.local
printf '\n✅ Kuruldu: http://nas-hafif.local\n'
printf '   Panel parolası: %s\n   1) Sistem → parolayı değiştir (Finder bağlantısı da bu parolayla)\n' "$(cat varsayilan-parola)"
printf '   2) Sistem → "nas-hafif kalıcı olsun" aç (açmazsan sonraki açılışta Seagate döner)\n'
printf '   Finder: Git → Sunucuya Bağlan → smb://nas-hafif.local   kullanıcı: %s\n\n' "$KU"
read -r -p "Kapatmak için Enter'a bas…" _
