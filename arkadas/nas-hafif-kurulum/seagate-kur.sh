#!/bin/sh
# nas-hafif kurulumu — Seagate Personal Cloud (tek diskli, NAS OS 4) üstünde root olarak çalışır; Kur.command çağırır.
# Seagate sistemi (çalışan yuva md4) ve dosyalar SİLİNMEZ. Yalnız Seagate'in boştaki yedek güncelleme yuvası (md5) biçimlenir.
# İlk açılış tek seferlik: fişi çekip takınca Seagate geri gelir. nas-hafif panelinde "kalıcı" açılınca nas-hafif kalır.
# Kullanım: sh seagate-kur.sh <kullanıcı>   (önce kontrol eder, onay ister, sonra yazar)
set -eu
cd "$(dirname "$0")"
PATH=/sbin:/usr/sbin:/bin:/usr/bin:$PATH
K=$1
dur() { echo; echo "DURDU: $*"; echo "Cihazda hiçbir şey değiştirilmedi."; exit 1; }
ok() { echo "  tamam: $*"; }

echo "Kontroller (hiçbir şey değişmez):"
[ "$(id -u)" = 0 ] || dur "root yetkisi yok"
case "$(uname -r)" in 3.10.*) ;; *) dur "Seagate NAS OS 4 değil (çekirdek $(uname -r))" ;; esac
tr '\0' '\n' < /proc/device-tree/compatible | grep -qx 'seagate,cumulus' || dur "bu model desteklenmiyor: yalnız TEK diskli Personal Cloud"
ok "model tek diskli Personal Cloud"
R=$(sed -n 's/.*root=UUID=\([^ ]*\).*/\1/p' /proc/cmdline)
[ -n "$R" ] && blkid /dev/md4 | grep -q "$R" || dur "Seagate şu an yedek yuvadan çalışıyor; bu durumda kurulum güvenli değil"
[ "$(nexus_flags.sh --get saved_entry)" = 0 ] || dur "açılış bayrağı beklenmedik ($(nexus_flags.sh --get saved_entry))"
ok "Seagate ana yuvadan çalışıyor (md4), yedek yuva md5 boş kullanılacak"
grep -q "^md5 : active" /proc/mdstat || dur "yedek yuva (md5) etkin değil"
! grep -q "^/dev/md5 " /proc/mounts || dur "yedek yuva (md5) kullanımda (Seagate güncellemesi sürüyor olabilir)"
mkdir -p /tmp/nhnv; mount -o ro -t ext2 /dev/sda3 /tmp/nhnv || dur "açılış ayarı bölümü (sda3) okunamadı"
FAZLA=$(tr -c '[:print:]' '\n' < /tmp/nhnv/ubootenv | grep = | grep -v '^boot_count=\|^saved_entry=' || true); umount /tmp/nhnv
[ -z "$FAZLA" ] || dur "açılış ayarında beklenmeyen değer: $FAZLA"
ok "açılış ayarı bilinen biçimde"
# nas-hafif veriyi sda8 + 1 MiB'den ext4 olarak bağlar: Seagate'in düzeni tam bu olmalı
mdadm --detail /dev/md8 | grep -q "Version : 1.0" || dur "veri diski düzeni farklı (md8 sürümü)"
[ "$(lvs --noheadings -o lv_name 2>/dev/null | wc -l | tr -d ' ')" = 1 ] || dur "veri diski düzeni farklı (birden çok mantıksal birim)"
lvs --noheadings -o seg_pe_ranges 2>/dev/null | grep -q ':0-' || dur "veri diski düzeni farklı (bölüt)"
[ "$(lvs --noheadings -o seg_count | tr -d ' ')" = 1 ] || dur "veri diski düzeni farklı (parçalı birim)"
[ "$(pvs --noheadings --units b --nosuffix -o pe_start /dev/md8 | tr -d ' ')" = 1048576 ] || dur "veri diski düzeni farklı (başlangıç)"
[ "$(dd if=/dev/sda8 bs=1 skip=1049656 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 53ef ] || dur "veri diski düzeni farklı (ext4 bulunamadı)"
M=$(awk '$1 ~ /^\/dev\/(mapper\/|dm-)/ && $3 == "ext4" {print $2; exit}' /proc/mounts)
[ -n "$M" ] && [ -d "$M" ] || dur "veri birimi bağlı değil"
ok "veri diski nas-hafif ile uyumlu ($M)"
md5sum -c md5 >/dev/null 2>&1 || dur "gönderilen dosyalar bozuk geldi, yeniden dene"
ok "kurulum dosyaları sağlam"

printf "\nKontroller tamam. Kuruluma başlansın mı? (e/h) "; read -r E < /dev/tty
[ "$E" = e ] || [ "$E" = E ] || dur "vazgeçildi"

echo "Yazılıyor (1 dakika)…"
mkfs.ext2 -q -F -L nas-hafif -b 4096 -I 256 -O ^has_journal /dev/md5
mkdir -p /tmp/nhm5 && mount -t ext2 /dev/md5 /tmp/nhm5 && mkdir -p /tmp/nhm5/boot
cp uImage /tmp/nhm5/boot/uImage; cp armada-370-n090103.dtb /tmp/nhm5/boot/armada-370-n090103.dtb; sync
( cd /tmp/nhm5/boot && md5sum -c "$OLDPWD/md5" >/dev/null 2>&1 ) || { umount /tmp/nhm5; echo "DURDU: yazılan dosya doğrulanamadı. Açılış değiştirilmedi, Seagate açılmaya devam eder."; exit 1; }
umount /tmp/nhm5; ok "nas-hafif yedek yuvaya yazıldı"
mkdir -p "$M/.nas-hafif"
printf '%s\n' "$K" > "$M/.nas-hafif/kullanici"
[ -s nh.pub ] && { cat nh.pub >> "$M/.nas-hafif/authorized_keys"; chmod 600 "$M/.nas-hafif/authorized_keys"; }
# Seagate paylaşımları (shares/<no>/data → Finder'daki adı): nas-hafif Samba'da aynı adla açar
awk '$4 ~ /^\/shares\/[0-9]+\/data$/ { split($4, a, "/"); n = split($5, b, "/"); print a[3], b[n] }' /proc/self/mountinfo \
  | sed 's/\\040/ /g; s/[][\\/]//g' | sort -u > "$M/.nas-hafif/seagate-paylasimlar"
[ -s "$M/.nas-hafif/seagate-paylasimlar" ] || for d in "$M"/shares/*/data; do
  [ -d "$d" ] && n=$(basename "$(dirname "$d")") && echo "$n Seagate-$n"; done > "$M/.nas-hafif/seagate-paylasimlar"
sync; ok "kullanıcı adı ($K) ve paylaşımlar ($(wc -l < "$M/.nas-hafif/seagate-paylasimlar") adet) kaydedildi"
nexus_flags.sh --set boot_count=0; nexus_flags.sh --set saved_entry=1
ok "sonraki açılış nas-hafif (tek seferlik)"
echo "NAS yeniden başlıyor (Seagate 1–2 dakika sonra kapanır)…"
( sleep 2; reboot ) >/dev/null 2>&1 &
