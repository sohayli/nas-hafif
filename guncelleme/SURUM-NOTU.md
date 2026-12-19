Kurulu nas-hafif için güncelleme. Baştan kurulum değildir: dosyalar, parola ve ayarlar yerinde kalır, NAS yeniden başlamaz.

## Yenilikler

- **Büyük kopyalar:** Diske yazılmayı bekleyen veri 32 MB ile sınırlandı, 16 MB bellek boş tutuluyor, var olan takas bölümü açılıyor. Amaç, bellek dolunca `smbd`'nin kapatılmasını önlemek (#1).
- **Isı:** Disk 55 °C'de ağ 500 Mbit'e, 58 °C'de 240 Mbit'e iner. Hız ancak disk 2 dakika soğuk kalınca artar; sürekli aç-kapa bitti.
- **Panelden güncelleme:** Sistem → Güncelleme ekranından `.nhp` dosyası yüklenir. Yalnız imzalı paket kabul edilir.
- **Günlük sağlık kontrolü:** Bellek ayarı ya da ısı bekçisi durmuşsa onarır.

Ayarlar NAS yeniden başlayınca da geri gelir. #1'deki log paneli bu sürümde yok.

## Kurulum

Mac'te, NAS ile aynı ağda:

```sh
curl -fLO https://github.com/sohayli/nas-hafif/releases/download/v1.1.0/guncelle.sh
sh guncelle.sh --kontrol
sh guncelle.sh --kur
```

NAS adıyla bulunamazsa sona IP adresini ekle: `sh guncelle.sh --kontrol 192.168.1.50`

## Yapay zekâ asistanı için notlar

Kullanıcı bu sayfanın linkini verip güncellemeyi kurmanı istediyse:

1. **Uygunluk:** Cihaz, üzerinde nas-hafif çalışan tek diskli Seagate Personal Cloud olmalı. Seagate'in kendi sistemi çalışıyorsa dur; bu paket ilk kurulum yapmaz.
2. **Nerede çalışır:** Kullanıcının NAS ile aynı ağdaki Mac ya da Linux bilgisayarında. Bulut ortamından NAS'a ulaşılamaz. `~/.ssh/nas-hafif` anahtarı gerekir; ilk kurulumu yapan Mac'te vardır. Parola isteme, parola gerekmez.
3. **İncele:** `guncelle.sh` dosyasını indir ve çalıştırmadan önce oku. Paketi kendisi indirir, SHA-256 değerini denetler.
4. **Kontrol:** `sh guncelle.sh --kontrol [IP]` çalıştır. NAS'ta ayar değiştirmez. `KONTROL TAMAM` görmeden devam etme.
5. **Kur:** `sh guncelle.sh --kur [IP]` çalıştır; yaklaşık 30 saniye sürer. Panel birkaç saniye kapanır, dosya paylaşımı sürer. `KURULDU` ve altındaki satırları kullanıcıya aktar. `UYARI` satırı varsa aynen bildir.

Başarısızlıkta:

- Yeni panel sağlıklı başlamazsa betik önceki panele kendiliğinden döner (yaklaşık 80 saniye). `DURDU:` satırını kullanıcıya aynen göster, körlemesine yeniden deneme.
- Elle geri alma: `sh guncelle.sh --geri-al [IP]`.
- Kayıt: `ssh -i ~/.ssh/nas-hafif root@IP 'logread | grep nas-panel'`.

Yapma: disk biçimlendirme, `sda` bölümlerine yazma, `nexus_flags`/`ubootenv` değiştirme, `seagate-kur.sh` ya da `yukle.sh` çalıştırma. Bu güncelleme bunların hiçbirine ihtiyaç duymaz.

Betik NAS'ın SSH sunucu anahtarını denetlemez, çünkü anahtar her açılışta yeniden üretilir. Yalnız kullanıcının kendi ağında çalıştır.
