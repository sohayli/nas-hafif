#!/bin/sh
# nas-panel uçtan uca: Docker'da (localhost), donanım komutları taklit. Parolalar yalnız test değeri.
set -e
VP=${VP:-$(cat /w/panel/varsayilan-parola 2>/dev/null)}; [ -n "$VP" ] || { echo "VP (varsayılan parola) yok"; exit 1; }
apk add -q curl jq >/dev/null
for c in hdparm smbpasswd smbcontrol; do printf '#!/bin/sh\n[ "%s" = hdparm ] && [ "$1" = -C ] && echo " drive state is:  standby"\n[ "%s" = smbpasswd ] && cat > /tmp/smbpw\nexit 0\n' $c $c > /usr/local/bin/$c; chmod +x /usr/local/bin/$c; done
mkdir -p /data/Depo/Filmler /data/afp_db /usr/share/nas-hafif /run; adduser -D -H hayli 2>/dev/null || true
install -m 755 /w/sistem/ek/nas-ayar /usr/sbin/nas-ayar; sed -i 's|bayrak() {.*|bayrak() { :; }|' /usr/sbin/nas-ayar
install -m 755 /w/panel/test/nas-panel-arm64 /usr/sbin/nas-panel
echo "islemci=69C disk=0C hiz=tam" > /run/isi; echo test > /etc/nas-hafif-surum; echo merhaba > /data/Depo/not.txt
nas-ayar uygula
NAS_ADRES=:8088 NAS_TEST=1 nas-panel > /tmp/panel.log 2>&1 &
sleep 2
U=http://127.0.0.1:8088; J="-b /tmp/c -c /tmp/c"; H="X-NAS: 1"
k() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
echo " 1 girişsiz durum: $(k $U/api/durum)"
echo " 2 yanlış parola: $(k -X POST -d '{"parola":"yanlis1"}' $U/api/giris)"
echo " 3 varsayılanla giriş: $(k $J -X POST -d "{\"kullanici\":\"hayli\",\"parola\":\"$VP\"}" $U/api/giris)"
echo " 4 durum: $(curl -s $J $U/api/durum | jq -c '{varsayilan,disk,veri,tm,tv:.tv.acik}')"
echo " 5 X-NAS'sız POST: $(k $J -X POST -d '{"dk":10}' $U/api/uyku)"
echo " 6 kök liste: $(curl -s $J "$U/api/dosya/liste?yol=/" | jq -c '[.[].ad]')"
echo " 7 gizli/dış yol: $(k $J "$U/api/dosya/liste?yol=/.nas-hafif") $(k $J "$U/api/dosya/liste?yol=/afp_db") $(k $J "$U/api/dosya/liste?yol=/../../etc")"
head -c 3000000 /dev/urandom > /tmp/buyuk.bin; printf 'resim' > /tmp/a.jpg
echo " 8 yükle: $(curl -s $J -H "$H" -F dosya=@/tmp/buyuk.bin -F dosya=@/tmp/a.jpg "$U/api/dosya/yukle?yol=/Depo" | jq -c .yuklenen)"
echo " 9 aynı ad yine: $(curl -s $J -H "$H" -F dosya=@/tmp/a.jpg "$U/api/dosya/yukle?yol=/Depo" | jq -c .yuklenen)"
echo "10 sağlama: $( [ "$(sha256sum < /tmp/buyuk.bin)" = "$(sha256sum < /data/Depo/buyuk.bin)" ] && echo aynı || echo FARKLI)"
echo "11 Range: $(k $J -H 'Range: bytes=0-99' "$U/api/dosya/indir?yol=/Depo/buyuk.bin")"
echo "12 klasör+ad: $(k $J -H "$H" -X POST -d '{"yol":"/Depo","ad":"Yeni Klasör"}' $U/api/dosya/klasor) $(k $J -H "$H" -X POST -d '{"yol":"/Depo/Yeni Klasör","yeni":"Müzik"}' $U/api/dosya/ad) $(ls /data/Depo | tr '\n' ',')"
echo "13 kötü ad: $(k $J -H "$H" -X POST -d '{"yol":"/Depo","ad":"../x"}' $U/api/dosya/klasor)"
echo "14 sil→çöp: $(k $J -H "$H" -X POST -d '{"yollar":["/Depo/not.txt","/Depo/Müzik"]}' $U/api/dosya/sil) çöp=$(curl -s $J $U/api/cop | jq -c '[.[].yol]')"
K=$(curl -s $J $U/api/cop | jq -r '.[] | select(.yol=="/Depo/not.txt") | .kimlik')
echo "15 geri al: $(k $J -H "$H" -X POST -d "{\"kimlik\":\"$K\"}" $U/api/cop/geri) $(cat /data/Depo/not.txt)"
echo "16 boşalt: $(k $J -H "$H" -X POST $U/api/cop/bosalt) çöp=$(curl -s $J $U/api/cop | jq -c length)"
echo "17 TM aç: $(k $J -H "$H" -X POST -d '{"acik":true,"kota":500}' $U/api/tm) $(grep -c 'max size = 500G' /run/smb-ek.conf)"
echo "18 TV aç: $(k $J -H "$H" -X POST -d '{"acik":true,"klasor":"/Depo/Filmler"}' $U/api/tv) $(curl -s $J $U/api/durum | jq -c .tv)"
sleep 1; echo "19 DLNA açıklaması: $(curl -s http://127.0.0.1:8200/rootDesc.xml | grep -o '<friendlyName>[^<]*' | head -1)"
echo "19b DLNA klasör listesi (TV Browse): $(curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: text/xml' -H 'SOAPACTION: "urn:schemas-upnp-org:service:ContentDirectory:1#Browse"' -d '<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><u:Browse xmlns:u="urn:schemas-upnp-org:service:ContentDirectory:1"><ObjectID>0</ObjectID><BrowseFlag>BrowseDirectChildren</BrowseFlag><Filter>*</Filter><StartingIndex>0</StartingIndex><RequestedCount>10</RequestedCount><SortCriteria></SortCriteria></u:Browse></s:Body></s:Envelope>' http://127.0.0.1:8200/ctl) (200 olmalı)"
echo "19c plan kalıcısız açma: $(k $J -H "$H" -X POST -d '{"acik":true,"kapan":"23:30","uyan":"07:30","ofset":180}' $U/api/guc-plan) (400 olmalı)"
k $J -H "$H" -X POST -d '{"acik":true}' $U/api/kalici >/dev/null   # API yolu: bellekteki kalıcı bilgisini de tazeler (19.11 önbellek)
echo "19d plan kaydet: $(curl -s $J -H "$H" -X POST -d '{"acik":true,"kapan":"23:30","uyan":"07:30","ofset":180}' $U/api/guc-plan | jq -c '[.plan.acik,.plan.kapan,(.sonraki_uyan-.sonraki_kapan)/3600]') ([true,\"23:30\",8] olmalı)"
k $J -H "$H" -X POST -d '{"acik":false}' $U/api/kalici >/dev/null
# Fotoğraf aktarma: gerçek foto-aktar + gphoto2, telefon yerine "Directory Browse" sahte kamerası (/telefon)
apk add -q gphoto2 >/dev/null; install -m 755 /w/sistem/ek/foto-aktar /usr/sbin/foto-aktar
printf '#!/bin/sh\nexec /usr/bin/gphoto2 --camera "Directory Browse" --port disk:/telefon "$@"\n' > /usr/local/bin/gphoto2; chmod +x /usr/local/bin/gphoto2
mkdir -p /telefon/DCIM/100APPLE; for i in 1 2 3; do head -c ${i}00000 /dev/urandom > /telefon/DCIM/100APPLE/IMG_000$i.JPG; touch -d "2025-06-0$i 12:00" /telefon/DCIM/100APPLE/IMG_000$i.JPG; done
echo "19e foto telefon: $(curl -s $J $U/api/foto | jq -c '[.calisiyor,.telefon]') ([false,\"Mass Storage Camera\"] olmalı)"
echo "19f foto aktar: $(k $J -H "$H" -X POST -d '{"sil":false}' $U/api/foto) X-NAS'sız: $(k $J -X POST -d '{"sil":true}' $U/api/foto)"
sleep 3; echo "19g sonuç: $(curl -s $J $U/api/foto | jq -c '[.calisiyor,.durum.asama,.durum.mesaj]') NAS=$(ls /data/Depo/Fotograflar/2025/2025-06 | tr '\n' ',') telefon=$(ls /telefon/DCIM/100APPLE | wc -l)"
echo "19h aktar+sil: $(k $J -H "$H" -X POST -d '{"sil":true}' $U/api/foto)"; sleep 3
echo "19i sonuç: $(curl -s $J $U/api/foto | jq -c '.durum.mesaj') telefon=$(ls /telefon/DCIM/100APPLE | wc -l) NAS=$(ls /data/Depo/Fotograflar/2025/2025-06 | wc -l) sahip=$(stat -c %U /data/Depo/Fotograflar/2025/2025-06/IMG_0001.JPG)"
echo "20 parola değiştir (test): $(k $J -H "$H" -X POST -d '{"yeni":"Deneme-123"}' $U/api/parola) smb=$(head -1 /tmp/smbpw) varsayilan=$(curl -s $J $U/api/durum | jq .varsayilan)"
echo "21 eski parola: $(k -X POST -d "{\"parola\":\"$VP\"}" $U/api/giris) yeni: $(k -X POST -d '{"parola":"Deneme-123"}' $U/api/giris)"
echo "22 kötü parola kuralı: $(curl -s $J -H "$H" -X POST -d '{"yeni":"çok kısa"}' $U/api/parola | jq -r .hata)"
echo "23 sayfa: $(curl -s -D - -o /dev/null $U/ | grep -iE '^(HTTP|cache-control)' | tr -d '\r' | tr '\n' ' ')"
echo "24 CLI parola: $(printf 'Cli-parola1\nCli-parola1\n' | nas-ayar parola && echo ok) giriş=$(k -X POST -d '{"parola":"Cli-parola1"}' $U/api/giris)"
echo "25 bellek: $(ps -o rss,comm | grep nas-panel)"
grep -iv "dinliyor" /tmp/panel.log | head -5
