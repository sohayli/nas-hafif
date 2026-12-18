#!/bin/zsh
# NAS uyudu mu? Bağlan + dosya oku süresini ölçer. Disk uyuyorsa ilk erişim dönme gecikmesiyle birkaç sn sürer.
M=/tmp/nas_olc; mkdir -p $M
t0=$(perl -MTime::HiRes=time -e 'print time')
mount_smbfs -N //guest@192.168.2.100/Public $M 2>&1 && f=$(ls $M | head -1) && head -c 1000 "$M/$f" >/dev/null && ls -la $M >/dev/null
t1=$(perl -MTime::HiRes=time -e 'print time')
umount $M 2>/dev/null
printf "%s ilk erişim: %.2f sn\n" "$(date +%H:%M:%S)" $((t1-t0))
