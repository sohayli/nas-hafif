#!/bin/sh
# foto-aktar sınaması: gphoto2'nin "Directory Browse" sahte kamerası (disk:/telefon) ile, Docker alpine:3.22 içinde.
# Çalıştır: DOCKER_HOST=unix://$HOME/.colima/default/docker.sock docker run --rm -v ~/calisma/nas/sistem:/w alpine:3.22 sh /w/test/foto-test.sh
set -u
apk add -q gphoto2 >/dev/null 2>&1
adduser -D hayli 2>/dev/null
mkdir -p /data/.nas-hafif /data/Depo /yol; echo hayli > /data/.nas-hafif/kullanici
cat > /yol/gphoto2 <<'G'
#!/bin/sh
[ -f /tmp/telefon-yok ] && { [ "$1" = --auto-detect ] && printf 'Model  Port\n-----\n'; exit 0; }
exec /usr/bin/gphoto2 --camera "Directory Browse" --port disk:/telefon "$@"
G
chmod +x /yol/gphoto2; export PATH=/yol:$PATH
B=0; H=0
ok() { if eval "$2"; then B=$((B+1)); echo "  ✓ $1"; else H=$((H+1)); echo "  ✗ $1"; fi; }
T=/telefon/DCIM; F=/data/Depo/Fotograflar
yap() { d=$1/$2; mkdir -p $1; head -c $3 /dev/urandom > $d; touch -d "$4" $d; }
yap $T/100APPLE IMG_0001.JPG 300000 "2025-03-04 10:00"
yap $T/100APPLE IMG_0001.MOV 900000 "2025-03-04 10:00"     # Live Photo çifti
yap $T/100APPLE IMG_0002.JPG 200000 "2025-12-31 12:00"
yap $T/101APPLE IMG_0003.JPG 100000 "2026-01-02 09:00"
yap $T/101APPLE IMG_0002.JPG 250000 "2025-12-30 08:00"     # aynı ay+ad, farklı dosya → ikisi de silinmez
mkdir -p $F/2025/2025-03; head -c 5 /dev/urandom > $F/2025/2025-03/IMG_0009.JPG
yap $T/100APPLE IMG_0009.JPG 400000 "2025-03-05 10:00"     # NAS'ta aynı ad farklı boyut → silinmez

echo "1) telefon yok"
touch /tmp/telefon-yok; sh /w/ek/foto-aktar; rc=$?; rm /tmp/telefon-yok
ok "hata kodu 1" '[ $rc = 1 ]'
ok "durum hata + mesaj" 'grep -q "asama=hata" /run/foto/durum && grep -q "Telefon bulunamadı" /run/foto/durum'
ok "kilit bırakıldı" '[ ! -d /run/foto/kilit ]'

echo "2) önizleme (silmeden)"
sh /w/ek/foto-aktar; rc=$?; cat /run/foto/durum | sed 's/^/     /'
ok "bitti" '[ $rc = 0 ] && grep -q asama=bitti /run/foto/durum'
ok "YYYY/YYYY-AA yerleşim" '[ -f $F/2025/2025-03/IMG_0001.JPG ] && [ -f $F/2026/2026-01/IMG_0003.JPG ]'
ok "Live Photo çifti yan yana" '[ -f $F/2025/2025-03/IMG_0001.MOV ]'
ok "içerik aynı" 'cmp -s $T/100APPLE/IMG_0001.MOV $F/2025/2025-03/IMG_0001.MOV'
ok "telefonda hiçbir şey silinmedi" '[ $(find $T -type f | wc -l) = 6 ]'
ok "NAS eski dosyası ezilmedi" '[ $(stat -c %s $F/2025/2025-03/IMG_0009.JPG) = 5 ]'
ok "sahibi hayli" '[ "$(stat -c %U $F/2025/2025-03/IMG_0001.JPG)" = hayli ]'
ok "toplam=6 dogru=3 cakisma=3" 'grep -q toplam=6 /run/foto/durum && grep -q dogru=3 /run/foto/durum && grep -q cakisma=3 /run/foto/durum'

echo "3) kilit"
mkdir /run/foto/kilit; sh /w/ek/foto-aktar 2>/dev/null; rc=$?; rmdir /run/foto/kilit
ok "ikinci çalıştırma reddedildi" '[ $rc = 3 ]'

echo "4) --sil"
sh /w/ek/foto-aktar --sil; rc=$?; cat /run/foto/durum | sed 's/^/     /'
ok "bitti" '[ $rc = 0 ] && grep -q asama=bitti /run/foto/durum'
ok "doğrulananlar telefondan silindi" '[ ! -f $T/100APPLE/IMG_0001.JPG ] && [ ! -f $T/100APPLE/IMG_0001.MOV ] && [ ! -f $T/101APPLE/IMG_0003.JPG ]'
ok "çakışanlar telefonda kaldı" '[ -f $T/100APPLE/IMG_0009.JPG ] && [ -f $T/100APPLE/IMG_0002.JPG ] && [ -f $T/101APPLE/IMG_0002.JPG ]'
ok "NAS kopyaları yerinde" '[ -f $F/2025/2025-03/IMG_0001.JPG ] && [ -f $F/2026/2026-01/IMG_0003.JPG ]'
ok "silinen=3, 0 yeni 3 vardı" 'grep -q silinen=3 /run/foto/durum && grep -q "aktarilan=0" /run/foto/durum && grep -q "atlanan=6" /run/foto/durum'

echo "5) 250 dosya --sil (100'lük gruplar)"
i=0; while [ $i -lt 250 ]; do yap $T/102APPLE IMG_5$(printf %03d $i).JPG 1000 "2026-02-01 10:00"; i=$((i+1)); done
sh /w/ek/foto-aktar --sil >/dev/null; grep mesaj /run/foto/durum | sed 's/^/     /'
ok "250 aktarıldı + silindi" '[ $(ls $F/2026/2026-02 | wc -l) = 250 ] && [ ! -d $T/102APPLE ] || [ $(ls $T/102APPLE 2>/dev/null | wc -l) = 0 ]'
echo "SONUÇ: $B geçti, $H kaldı"; [ $H = 0 ]
