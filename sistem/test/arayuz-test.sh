set -e
VP=${VP:-$(cat /w/../panel/varsayilan-parola 2>/dev/null)}; [ -n "$VP" ] || { echo "VP (varsayılan parola) yok"; exit 1; }
apk add -q busybox-extras jq curl >/dev/null
# taklitler: donanım komutları
for c in hdparm smbcontrol smbpasswd; do printf '#!/bin/sh\necho "%s $*" >> /tmp/cagri\n[ "%s" = hdparm ] && [ "$1" = -C ] && echo " drive state is:  standby"\n[ "%s" = smbpasswd ] && cat > /tmp/smbpw\nexit 0\n' $c $c $c > /usr/local/bin/$c; chmod +x /usr/local/bin/$c; done
printf '#!/bin/sh\n[ "$1 $2" = "-x smbd" ] && exit 0\nexec /usr/bin/pgrep "$@"\n' > /usr/local/bin/pgrep; chmod +x /usr/local/bin/pgrep
mkdir -p /data/.nas-hafif /usr/share/nas-hafif /run; adduser -D -H hayli 2>/dev/null || true
install -m 755 /w/ek/nas-ayar /usr/sbin/nas-ayar; cp -r /w/ek/www /www; chmod 755 /www/cgi-bin/api
sed -i 's|bayrak() {.*|bayrak() { echo "bayrak $1" >> /tmp/cagri; }|' /usr/sbin/nas-ayar
echo "islemci=71C disk=46C hiz=tam" > /run/isi; echo test-surum > /etc/nas-hafif-surum
nas-ayar varsayilan; cp /data/.nas-hafif/httpd.conf /run/httpd.conf
busybox-extras httpd -p 8088 -h /www -c /run/httpd.conf
U=http://127.0.0.1:8088/cgi-bin/api; H="Content-Type: application/x-nas"
echo "0 parolasız (varsayılan açık): $(curl -s -o /dev/null -w '%{http_code}' "$U?k=durum")"
echo "1 durum (varsayılan): $(curl -s -u hayli:$VP "$U?k=durum" | jq -c '{parola,varsayilan}')"
U2=$U; U="http://hayli:$VP@127.0.0.1:8088/cgi-bin/api"
echo "2 csrf (form türü):"; curl -s -d 'k=uyku&dk=10' "$U"
echo "3 tm aç 500:"; curl -s -H "$H" -d 'k=tm&a=1&kota=500' "$U"; cat /run/smb-ek.conf | grep -E "TimeMachine|max size"
echo "4 kötü değer:"; curl -s -H "$H" -d 'k=uyku&dk=5;reboot' "$U"
echo "5 uyku 30:"; curl -s -H "$H" -d 'k=uyku&dk=30' "$U"; grep hdparm /tmp/cagri | tail -1
echo "6 kalıcı:"; curl -s -H "$H" -d 'k=kalici&a=1' "$U"; ls /data/.nas-hafif/kalici
echo "7 parola (test değeri):"; curl -s -H "$H" --data-urlencode 'p1=Dene me&1%' --data-urlencode 'p2=Dene me&1%' -d 'k=parola' "$U"; echo "smbpw: $(head -1 /tmp/smbpw)"
sleep 1
U=$U2
echo "8 parolasız erişim: $(curl -s -o /dev/null -w '%{http_code}' "$U?k=durum")"
echo "9 parolalı: $(curl -s -u 'hayli:Dene me&1%' "$U?k=durum" | jq -c '{tm,tm_kota,uyku_dk,kalici,parola,varsayilan,disk}')"
echo "9b eski varsayılan artık geçmez: $(curl -s -o /dev/null -w '%{http_code}' -u hayli:$VP "$U?k=durum")"
echo "10 sayfa: $(curl -s -u 'hayli:Dene me&1%' -o /dev/null -w '%{http_code} %{size_download}B' http://127.0.0.1:8088/)"
