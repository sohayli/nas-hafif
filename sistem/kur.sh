#!/bin/sh
# nas-hafif derleme: Alpine armv7 kök sistemi + Linux 6.12 LTS (initramfs gömülü) → out/uImage + out/*.dtb
# Çekirdek ağacı "nasbuild" Docker biriminde kalır: ilk derleme ~10 dk, sonra yalnız değişen kısım (~1-2 dk).
set -eu
export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH  # kuyruk (launchd) ortamında docker yolu yok
export DOCKER_CONFIG="$(cd "$(dirname "$0")" && pwd)/.docker"  # credsStore=desktop yardımcısı yok; herkese açık imajlar için kimlik gerekmez
export DOCKER_HOST="unix://$HOME/.colima/default/docker.sock"  # temiz yapılandırmada colima bağlamı yok
cd "$(dirname "$0")"; rm -rf out; mkdir -p out
VP=$(cat ../panel/varsayilan-parola 2>/dev/null) && [ -n "$VP" ] || { echo "panel/varsayilan-parola yok: varsayılan parolayı tek satır yaz" >&2; exit 1; }
if [ "${1:-v0}" = v1 ]; then   # panel: shadcn arayüzü gömülü tek Go programı (ARMv7, statik)
  ( cd ../panel/web && npm run build >/dev/null )
  ( cd ../panel && GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.varsayilanParola=$VP" -o ../sistem/ek/nas-panel . )
fi
SURUM=${1:-v0}   # v0: açılış testi · v1: veri + Samba (Time Machine) + ısı bekçisi
PAKET="alpine-baselayout busybox musl dropbear hdparm"
[ "$SURUM" = v1 ] && PAKET="$PAKET samba-server samba-common-tools iproute2-tc gphoto2"   # gphoto2: foto-aktar (telefon USB, PTP/MTP)

docker run --rm -v "$PWD:/w" alpine:3.22 sh -c "
  set -e
  apk --arch armv7 --root /w/out/rootfs --initdb --allow-untrusted --no-scripts -U \
      -X http://dl-cdn.alpinelinux.org/alpine/v3.22/main -X http://dl-cdn.alpinelinux.org/alpine/v3.22/community add $PAKET >/w/out/apk.log 2>&1
  if [ $SURUM = v1 ]; then install -m 755 /w/ek/init.v1 /w/out/rootfs/init; install -m 755 /w/ek/isi-bekci /w/out/rootfs/usr/sbin/isi-bekci; install -D -m 644 /w/ek/smb.conf /w/out/rootfs/etc/samba/smb.conf; install -m 755 /w/ek/nas-ayar /w/out/rootfs/usr/sbin/nas-ayar; install -m 755 /w/ek/nas-panel /w/out/rootfs/usr/sbin/nas-panel; install -m 755 /w/ek/foto-aktar /w/out/rootfs/usr/sbin/foto-aktar
    find /w/out/rootfs/usr/lib/libgphoto2 -type f ! -name ptp2.so -delete   # telefon = ptp2 (PTP+MTP); diğer 20 eski kamera sürücüsü RAM yemesin
  else install -m 755 /w/ek/init /w/out/rootfs/init; fi
  echo \"$SURUM-$(date +%Y%m%d.%H%M)\" > /w/out/rootfs/etc/nas-hafif-surum
  install -d /w/out/rootfs/usr/share/nas-hafif && cp /w/ek/paylas/* /w/out/rootfs/usr/share/nas-hafif/
  install -d -m 700 /w/out/rootfs/root/.ssh   # anahtar imajda değil: init /data/.nas-hafif/authorized_keys kopyalar (imaj arkadaşa da gider)
  rm -rf /w/out/rootfs/var/cache/apk/* /w/out/rootfs/usr/share/apk; du -sh /w/out/rootfs"

docker run --rm -v "$PWD:/w" -v nasbuild:/build debian:bookworm bash -c '
  set -e; export DEBIAN_FRONTEND=noninteractive ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
  apt-get update -qq && apt-get install -y -qq gcc-arm-linux-gnueabihf make bc bison flex libssl-dev u-boot-tools xz-utils wget ca-certificates cpio kmod >/dev/null
  cd /build
  if [ ! -f surum ]; then
    V=$(wget -qO- https://www.kernel.org/releases.json | grep -o "\"version\": \"6\.12\.[0-9]*\"" | head -1 | cut -d\" -f4)
    wget -q https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$V.tar.xz && tar xf linux-$V.tar.xz && rm linux-$V.tar.xz && echo $V > surum
  fi
  V=$(cat surum); echo "çekirdek $V"; cd linux-$V
  [ -f .config ] || make -s mvebu_v7_defconfig
  scripts/config -e SATA_MV -e MVNETA -e MD -e BLK_DEV_MD -e MD_RAID1 -e BLK_DEV_DM -e EXT4_FS -e EXT4_USE_FOR_EXT2 \
    -e DEVTMPFS -e BLK_DEV_INITRD --set-str INITRAMFS_SOURCE "/w/out/rootfs /w/ek/dev.list" -e INITRAMFS_COMPRESSION_XZ \
    --set-val PANIC_TIMEOUT 10 -e USB_XHCI_HCD -e USB_STORAGE -e ARMADA_THERMAL -e THERMAL \
    -e NET_SCHED -e NET_SCH_TBF -e NET_SCH_INGRESS -e NET_CLS_U32 -e NET_CLS_ACT -e NET_ACT_POLICE -e BLK_DEV_LOOP -e HWMON -e SENSORS_DRIVETEMP -e CPU_IDLE -e ARM_MVEBU_V7_CPUIDLE
  make -s olddefconfig
  make -s -j$(nproc) LOADADDR=0x00008000 uImage dtbs
  cp arch/arm/boot/uImage arch/arm/boot/dts/marvell/armada-370-seagate-personal-cloud.dtb .config /w/out/
  echo "$V" > /w/out/surum; ls -la /w/out'
