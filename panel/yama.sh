#!/bin/sh
# Panel yaması: derleme/yeniden açılış yok. Arayüz + Go → ARMv7 → NAS /data/.nas-hafif/yama/nas-panel → panel 2 sn'de yeniden başlar.
# Yama 10 sn içinde çökerse NAS gömülü sağlam panele döner (init bekçisi). Geri almak: ssh nas rm /data/.nas-hafif/yama/nas-panel
set -eu
export PATH=/opt/homebrew/bin:$PATH
cd "$(dirname "$0")"
VP=$(cat varsayilan-parola 2>/dev/null) && [ -n "$VP" ] || { echo "panel/varsayilan-parola yok: varsayılan parolayı tek satır yaz" >&2; exit 1; }
( cd web && npm run build >/dev/null )
GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.varsayilanParola=$VP" -o nas-panel-armv7 .
ssh nas 'mkdir -p /data/.nas-hafif/yama && cat > /data/.nas-hafif/yama/nas-panel.yeni && chmod 755 /data/.nas-hafif/yama/nas-panel.yeni &&
  mv /data/.nas-hafif/yama/nas-panel.yeni /data/.nas-hafif/yama/nas-panel && rm -f /data/.nas-hafif/yama/nas-panel.bozuk && sync && killall nas-panel' < nas-panel-armv7
sleep 4; curl -4 -s -m 5 -o /dev/null -w "panel %{http_code}\n" http://nas-hafif.local/
