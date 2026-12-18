# Personal Cloud SRN21C — sistem yapısı (15.11.2026 SSH ölçümü)

- Çekirdek: Linux 3.10.72 (9 May 2017), armv7l. Konsol ttyS0 115200 (seri kurtarma yolu).
- Açılış: U-Boot SPI flash'ta (mtd0, 1 MB). Çekirdek ve kök dizin DİSKTEN: cmdline `boot=UUID=d08bd7b7… root=UUID=b528492f…`.
- U-Boot ortamı Linux'tan okunur/yazılır: /etc/fw_env.config + /usr/sbin/fw_printenv (fw_setenv).
- Disk bölümleri (sda, hepsi md RAID1 tek disk):
  sda2 192 MB (açılış?) · sda4→md4 1,5 GB kök (ext2, salt-okunur, ŞU AN ETKİN) · sda5→md5 1,5 GB İKİNCİ kök yuvası (A/B güncelleme)
  sda6→md6 1 GB /rw (/etc /var /root, ext3) · sda7→md7 512 MB (takas?) · sda8→md8→LVM vg-lv 3,9 TB veri (ext4)
- /shares, /tmp, /media, /lacie = tmpfs (RAM). Kullanıcı ev dizini /shares (1777) → SSH anahtarı reddediliyor.
- Yetki: kullanıcı <seagate-kullanıcısı> `sudo (ALL) ALL` → tam root (Seagate resmi uyarıyla izin veriyor).
- SONUÇ: sistem değiştirilebilir. En güvenli yol: kendi sistemimizi boş md5 yuvasına koyup U-Boot ortamıyla oradan açmak; Seagate sistemi md4'te yedek kalır.

## U-Boot açılış mantığı (fw_printenv, 15.11)
- bootcmd = nexus_boot. sda3 (1 MB ext2) içindeki `/ubootenv` dosyası: `saved_entry` (0→kök sda4, 1→kök sda5) ve `boot_count`.
- Her açılışta boot_count artar; ≥3 olursa (sistem açılınca sıfırlamadıysa) ya da çekirdek yüklenemezse → KURTARMA sistemi: sda2 `/rescue/uImage`.
- Yüklenen: kök bölümden (ext2load → ext2 olmalı) `/boot/uImage` + `/boot/armada-370-n090103.dtb` (board_dtb).
- bootargs: `console=ttyS0,115200 boot=UUID=<sda2> root=UUID=<kök>` → kök UUID ile bağlanıyor (initramfs gerekir).
- Flash'taki U-Boot'a dokunmadan kendi sistemimiz: sda5'e ext2 + /boot/uImage (+ gömülü initramfs = RAM'de sistem) + dtb, sonra sda3:/ubootenv saved_entry=1. Geri dönüş: saved_entry=0. Açılmazsa 3 denemede otomatik kurtarma.
- SSH: sshd_config `PermitRootLogin no`, `AllowUsers <seagate-kullanıcısı>`. Root anahtarı /root/.ssh'a eklendi (15.11).

## Güvenlik ağı (15.11 doğrulandı, `ssh nas` = root anahtarla)
- sda3:/ubootenv şu an `boot_count=0 saved_entry=0` (Seagate sistemi sda4/md4'ten açılıyor).
- md5 (B yuvası) = Seagate sisteminin kopyası (uImage-3.10.72 + dtb). Kendi sistemimiz buraya yazılacak; A yuvası (md4) dokunulmaz.
- Kurtarma: sda2:/rescue/uImage_1.5.16-arm (16 MB) + product_image.tar.lzma (90 MB tam yazılım görüntüsü).
- md üst verisi 1.0 (bölüm SONUNDA) → U-Boot ext2'yi bölümden doğrudan okur; /dev/md5 üzerinden yazılırsa md düzeni korunur.
- RAM 512 MB; Seagate sistemi çalışırken ~262 MB boş.
- sshd_config yedeği: /etc/ssh/sshd_config.bak-20261115 (PermitRootLogin prohibit-password, AllowUsers + root).

## Tasarım ilkesi: ısı verimliliği (15.11 kullanıcı: "ağda çalışırken de ısınıp kapanıyor, sistem verimli olmalı")
Fan yok; kapanma = sıcaklık koruması. Bizim sistemde kapanma yerine YAVAŞLAMA:
1. Isı bekçisi (sistemin parçası): işlemci (armada_thermal) + disk (smartctl -n standby, diski uyandırmadan) 30 sn'de bir.
   Eşik aşılınca ağ hızı kısılır (tc, ör. 80°C/50°C → 30 MB/s, 85°C/55°C → 10 MB/s), soğuyunca açılır. Kapanma son çare.
2. Aktarımda az işlemci: SMB imzalama/şifreleme yerel kabloda kapalı, sendfile/aio açık; arka planda dizinleme, küçük resim, sağlama YOK (bunlar Mac'te yapılır).
3. Boşta disk uyur, kayıtlar RAM'de; dönen disk = ısı.
4. Kanıt: aynı 10 dk sürekli aktarım testi önce Seagate'te, sonra bizim sistemde; sıcaklık eğrisi + MB/s yan yana.

## Veri birimi doğrudan bağlama (mdadm/lvm2 gerekmez, 15.11 ölçüldü)
- `dmsetup table`: `vg-lv: 0 7804190720 linear 9:8 2048` → LV, md8 üzerinde 2048. sektörden (1 MiB) başlıyor.
- md8 üst verisi 1.0, Data Offset 0 → sda8'in başı = md8'in başı.
- Sonuç: ext4 = /dev/sda8 + 1048576 bayt. `losetup -o 1048576 /dev/loop0 /dev/sda8 && mount /dev/loop0 /data`. mdadm (4,6 MB) ve lvm2 (6,8 MB) atlanır.
- Paket boyları (armv7, kurulu): samba-server 44,8 MB · ksmbd-tools 9,3 MB · lvm2 6,8 · smartmontools 6,2 · iproute2-tc 4,0 · mdadm 4,6. Disk sıcaklığı için çekirdek drivetemp (paket yok).
- ksmbd Time Machine desteği Linux 7.3'te geldi (Phoronix 26.08.2026) → v2 adayı (çekirdek içi SMB, daha az işlemci = daha az ısı). v1: Samba (kanıtlanmış vfs_fruit).

## Fotoğraf aktarma (21.11.2026, fikir #422)
- Kullanıcı kararı 15.11: bekçi YOK, elle tetik. Panel → **Fotoğraflar** (Aktar / Aktar ve telefondan sil) ya da Mac'te `nas foto [--sil]` (gece 00–07 reddeder).
- Betik `sistem/ek/foto-aktar` → NAS `/usr/sbin/foto-aktar`. gphoto2 (PTP/MTP, yalnız ptp2 sürücüsü imajda). Çekirdekte USB hazırdı (EHCI orion + xHCI PCI, 3 veriyolu).
- Yerleşim `/data/Depo/Fotograflar/YYYY/YYYY-AA/<ad>` (telefon dosya zamanı); aynı ad varsa atlanır, sahibi panel kullanıcısı.
- Silme yalnız NAS kopyası bayt bayt aynı boyuttaysa ve aynı hedefe düşen ikinci dosya yoksa; ad ile silinir (sıra kayması yok), 100'lük gruplar.
- Durum RAM'de `/run/foto/{durum,log}`; panel `GET/POST /api/foto`.
- Sınama: `sistem/test/foto-test.sh` (18 kontrol, gphoto2 "Directory Browse" sahte telefon) + `panel/test/uctan-uca.sh` 19e–19i + Playwright `panel/test/kare-foto.mjs`.
- SINANMADI: gerçek iPhone/Android (PTP silme iOS'ta destekleniyor mu, "Güven" akışı, HEIC/MOV boyutu).

## YouTube ana kopya arşivi (fikir #421, 21.11)
- Mac `~/calisma/nas/yt_arsiv.py`: yükle-sil hattı silmeden önce mp4'ü `/data/Depo/YouTube/<kanal>/<video_id>__<ad>.mp4` yapar, dizin `/data/Depo/YouTube/dizin.jsonl` (boyut+md5).
- Aktarım ham TCP: NAS'ta `nc -l -p 5xxxx > hedef.yarim`, Mac Python soketi yollar, md5 iki uçta → `mv`. ssh (dropbear chacha20) 2,0 MB/sn, ham TCP 5,8 MB/sn (Wi-Fi sınırı).
- Gece 00–07 dokunmaz. Bakım günde 1 (çizgi hat_bekci 12): erişim, boş alan, dizindeki dosyaların boyutu, 1 sa'ten eski `.yarim` + asılı nc temizliği.
