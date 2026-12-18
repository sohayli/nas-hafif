#!/bin/sh
# nas-hafif'i B yuvasına kurar ve açılış bayrağını B'ye çevirir. Seagate A yuvasına (md4/sda4) DOKUNMAZ.
# Seagate'ten: md5'i biçimler. nas-hafif'ten (güncelleme): sda5'teki ext2'ye yazar (md 1.0 üstverisi sonda, veri 0'da).
# Bizim init kalıcı işaret görmezse bayrağı hemen A'ya geri çevirir → test açılışı tek seferliktir.
# Geri dönüş her durumda: cihazı kapat-aç (init çalıştıysa) ya da Seagate'te `/sbin/nexus_flags.sh --set saved_entry=0`.
set -eu
cd "$(dirname "$0")"
DENE=0; [ "${1:-}" = --dene ] && DENE=1   # nas-hafif'ten güncellemede yeni sürümü bir kez açtır
K=out/uImage; D=out/armada-370-seagate-personal-cloud.dtb
[ -f "$K" ] && [ -f "$D" ] || { echo "Önce derle: sh kur.sh"; exit 1; }
[ "$(date +%H)" -ge 7 ] || { echo "Gece 00-07 NAS'a dokunulmaz (gürültü kuralı)."; exit 1; }

case "$(ssh nas uname -r)" in
  3.10.72*) SG=1; ssh nas 'set -e
    grep -q "^md5 : active" /proc/mdstat || { echo "md5 etkin değil, dur."; exit 1; }
    ! grep -q "/dev/md5 " /proc/mounts || { echo "md5 bağlı, dur."; exit 1; }
    # Seagate kök sistemiyle aynı ext2 özellikleri: U-Boot ext2load bunları okuyabiliyor
    mkfs.ext2 -q -F -L nas-hafif -b 4096 -I 256 -O ^has_journal /dev/md5
    mkdir -p /tmp/m5 && mount /dev/md5 /tmp/m5 && mkdir -p /tmp/m5/boot' ;;
  6.*) SG=0; ssh nas 'set -e; grep -q " /tmp/m5 " /proc/mounts || { mkdir -p /tmp/m5 && mount -t ext2 /dev/sda5 /tmp/m5; }
    [ -f /tmp/m5/boot/uImage ] || { echo "sda5 bizim yuva değil, dur."; umount /tmp/m5; exit 1; }' ;;
  *) echo "Tanımadığım sistem, dur."; exit 1 ;;
esac
ssh nas 'cat > /tmp/m5/boot/uImage.yeni' < "$K"
ssh nas 'cat > /tmp/m5/boot/armada-370-n090103.dtb.yeni' < "$D"   # U-Boot board_dtb adıyla arar
YEREL=$(md5 -q "$K")
ssh nas "set -e; cd /tmp/m5/boot
  [ \"\$(md5sum uImage.yeni | cut -d' ' -f1)\" = '$YEREL' ] || { echo 'uImage bozuk kopyalandı, dur.'; rm -f *.yeni; cd /; umount /tmp/m5; exit 1; }
  mv uImage.yeni uImage; mv armada-370-n090103.dtb.yeni armada-370-n090103.dtb
  ls -la; cd /; sync; umount /tmp/m5
  if [ $SG = 1 ]; then /sbin/nexus_flags.sh --set boot_count=0; /sbin/nexus_flags.sh --set saved_entry=1
    echo \"bayrak: saved_entry=\$(/sbin/nexus_flags.sh --get saved_entry) boot_count=\$(/sbin/nexus_flags.sh --get boot_count)\"
  fi
  # Yeni görüntü en güncel paneli taşır: eski yama kalırsa onu çalıştırırdı
  [ $SG = 1 ] || { rm -f /data/.nas-hafif/yama/nas-panel /data/.nas-hafif/yama/nas-panel.bozuk; sync; }
  if [ $SG = 1 ]; then :
  elif [ $DENE = 1 ]; then mkdir -p /mnt/nv; mount -t ext2 /dev/sda3 /mnt/nv; cp /usr/share/nas-hafif/ubootenv-b0s1.bin /mnt/nv/ubootenv; sync; umount /mnt/nv
    echo 'bayrak: B (bir açılış, --dene)'
  else echo 'bayrak değişmedi (arayüz: kalıcı ayarı belirler)'; fi"
echo "B yuvası hazır. Açılış için: ssh nas reboot  (~2 dk sonra: ssh nas)"
