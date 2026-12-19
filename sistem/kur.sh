#!/bin/sh
# nas-hafif derleme: Alpine armv7 kök sistemi + Linux 6.12 LTS (initramfs gömülü) → out/uImage + out/*.dtb
# Çekirdek ağacı "nasbuild" Docker biriminde kalır: ilk derleme ~10 dk, sonra yalnız değişen kısım (~1-2 dk).
set -eu
export PATH=/opt/homebrew/bin:/usr/local/bin:$PATH  # kuyruk (launchd) ortamında docker yolu yok
# Linux CI sistem Docker'ını, Mac mevcut Colima soketini kullanır.
if [ "$(uname -s)" = Darwin ] && [ -z "${DOCKER_HOST:-}" ]; then
  export DOCKER_HOST="unix://$HOME/.colima/default/docker.sock"
  export DOCKER_CONFIG="$(cd "$(dirname "$0")" && pwd)/.docker"
fi
cd "$(dirname "$0")"
VP=${NAS_INITIAL_PASSWORD:-}
[ -n "$VP" ] || VP=$(cat ../panel/varsayilan-parola 2>/dev/null) || true
[ -n "$VP" ] || { echo "NAS_INITIAL_PASSWORD veya panel/varsayilan-parola gerekli" >&2; exit 1; }
export NAS_KERNEL_VERSION=${NAS_KERNEL_VERSION:-6.12.118}
case "$NAS_KERNEL_VERSION" in 6.12.*) ;; *) echo 'Yalnız 6.12 LTS çekirdek' >&2; exit 1;; esac
docker info >/dev/null
rm -rf out; mkdir -p out
python3 - <<'ENVGEN'
import pathlib, struct, zlib
root = pathlib.Path("ek/paylas")
root.mkdir(exist_ok=True)
for slot in (0, 1):
    data = f"boot_count=0\0saved_entry={slot}\0\0".encode().ljust(28, b"\0")
    (root / f"ubootenv-b0s{slot}.bin").write_bytes(struct.pack("<I", zlib.crc32(data)) + data)
ENVGEN
if [ "${1:-v0}" = v1 ]; then   # panel: shadcn arayüzü gömülü tek Go programı (ARMv7, statik)
  ( cd ../panel/web && npm run build >/dev/null )
  ( cd ../panel && GOOS=linux GOARCH=arm GOARM=7 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.varsayilanParola=$VP -X main.panelSurum=imaj-$(date +%Y%m%d.%H%M)" -o ../sistem/ek/nas-panel . )
fi
SURUM=${1:-v0}   # v0: açılış testi · v1: veri + Samba (Time Machine) + ısı bekçisi
PAKET="alpine-baselayout busybox musl dropbear hdparm"
[ "$SURUM" = v1 ] && PAKET="$PAKET samba-server samba-common-tools iproute2-tc gphoto2"   # gphoto2: foto-aktar (telefon USB, PTP/MTP)

docker run --rm -v "$PWD:/w" -v "$PWD/../panel/ek:/pek:ro" alpine:3.22 sh -c "
  set -e
  apk --arch armv7 --root /w/out/rootfs --initdb --allow-untrusted --no-scripts -U \
      -X http://dl-cdn.alpinelinux.org/alpine/v3.22/main -X http://dl-cdn.alpinelinux.org/alpine/v3.22/community add $PAKET >/w/out/apk.log 2>&1
  if [ $SURUM = v1 ]; then install -m 755 /w/ek/init.v1 /w/out/rootfs/init; install -m 755 /pek/nas-bellek /w/out/rootfs/usr/sbin/nas-bellek; install -m 755 /pek/nas-saglik /w/out/rootfs/usr/sbin/nas-saglik; install -m 755 /pek/isi-bekci /w/out/rootfs/usr/sbin/isi-bekci; install -D -m 644 /w/ek/smb.conf /w/out/rootfs/etc/samba/smb.conf; install -m 755 /w/ek/nas-ayar /w/out/rootfs/usr/sbin/nas-ayar; install -m 755 /w/ek/nas-panel /w/out/rootfs/usr/sbin/nas-panel; install -m 755 /w/ek/foto-aktar /w/out/rootfs/usr/sbin/foto-aktar
    find /w/out/rootfs/usr/lib/libgphoto2 -type f ! -name ptp2.so -delete   # telefon = ptp2 (PTP+MTP); diğer 20 eski kamera sürücüsü RAM yemesin
  else install -m 755 /w/ek/init /w/out/rootfs/init; fi
  echo \"$SURUM-$(date +%Y%m%d.%H%M)\" > /w/out/rootfs/etc/nas-hafif-surum
  install -d /w/out/rootfs/usr/share/nas-hafif && cp /w/ek/paylas/* /w/out/rootfs/usr/share/nas-hafif/
  install -d -m 700 /w/out/rootfs/root/.ssh   # anahtar imajda değil: init /data/.nas-hafif/authorized_keys kopyalar (imaj arkadaşa da gider)
  rm -rf /w/out/rootfs/var/cache/apk/* /w/out/rootfs/usr/share/apk; du -sh /w/out/rootfs"

docker run --rm -e NAS_KERNEL_VERSION -v "$PWD:/w" -v nasbuild:/build debian:bookworm bash -c '
  set -e; export DEBIAN_FRONTEND=noninteractive ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
  apt-get update -qq && apt-get install -y -qq gcc-arm-linux-gnueabihf make bc bison flex libssl-dev u-boot-tools xz-utils wget ca-certificates cpio kmod >/dev/null
  cd /build
  V=$NAS_KERNEL_VERSION
  if [ ! -d "linux-$V" ]; then
    wget -q https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$V.tar.xz && tar xf linux-$V.tar.xz && rm linux-$V.tar.xz
  fi
  echo "çekirdek $V"; cd linux-$V
  [ -f .config ] || make -s mvebu_v7_defconfig
  scripts/config -e SWAP -e COMPACTION -e SATA_MV -e MVNETA -e MD -e BLK_DEV_MD -e MD_RAID1 -e BLK_DEV_DM -e EXT4_FS -e EXT4_USE_FOR_EXT2 \
    -e DEVTMPFS -e BLK_DEV_INITRD --set-str INITRAMFS_SOURCE "/w/out/rootfs /w/ek/dev.list" -e INITRAMFS_COMPRESSION_XZ \
    --set-val PANIC_TIMEOUT 10 -e USB_XHCI_HCD -e USB_STORAGE -e ARMADA_THERMAL -e THERMAL \
    -e NET_SCHED -e NET_SCH_TBF -e NET_SCH_INGRESS -e NET_CLS_U32 -e NET_CLS_ACT -e NET_ACT_POLICE -e BLK_DEV_LOOP -e HWMON -e SENSORS_DRIVETEMP -e CPU_IDLE -e ARM_MVEBU_V7_CPUIDLE
  make -s olddefconfig
  make -s -j$(nproc) LOADADDR=0x00008000 uImage dtbs
  cp arch/arm/boot/uImage arch/arm/boot/dts/marvell/armada-370-seagate-personal-cloud.dtb .config /w/out/
  echo "$V" > /w/out/surum; ls -la /w/out'
