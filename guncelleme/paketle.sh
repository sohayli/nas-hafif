#!/bin/sh
# Sürüm dosyalarını üretir → guncelleme/cikti/: imzalı nas-hafif-<sürüm>.nhp (panelden de yüklenir) + guncelle.sh
#   sh guncelleme/paketle.sh 1.1.0
# Paket herkese açık: varsayılan parola İÇİNE KONMAZ (kurulu NAS'ta parola zaten kayıtlı).
set -eu
export PATH=/opt/homebrew/bin:$PATH
V=${1:-}; case "$V" in ''|*[!0-9.]*) echo "kullanım: sh paketle.sh 1.2.3" >&2; exit 2 ;; esac
cd "$(dirname "$0")/.."; KOK=$PWD; C=$KOK/guncelleme/cikti
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
( cd panel/web && npm run build >/dev/null )
( cd panel && go vet . && go test . >/dev/null && GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.panelSurum=$V" -o "$T/nas-panel" . )
if [ -f panel/varsayilan-parola ] && grep -qaF "$(cat panel/varsayilan-parola)" "$T/nas-panel"; then echo "varsayılan parola pakete sızmış" >&2; exit 1; fi
echo "$V" > "$T/VERSION"
COPYFILE_DISABLE=1 tar --no-xattrs -czf "$T/p.tgz" -C "$T" VERSION nas-panel
mkdir -p "$C"
( cd panel && go run ./imzala "$T/p.tgz" "$C/nas-hafif-$V.nhp" )
sed "s/@SURUM@/$V/; s/@OZET@/$(shasum -a 256 < "$C/nas-hafif-$V.nhp" | cut -d' ' -f1)/" guncelleme/guncelle.sh > "$C/guncelle.sh"
ls -lh "$C"
