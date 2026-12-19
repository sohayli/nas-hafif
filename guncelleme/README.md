# nas-hafif güncellemesi

Kurulu nas-hafif'i günceller; baştan kurulum, biçimlendirme ya da yeniden başlatma yoktur. Kullanıcı ve yapay zekâ asistanı için adımlar: [son sürümün sayfası](https://github.com/sohayli/nas-hafif/releases/latest).

- `guncelle.sh`: SSH ile kontrol, kurulum, geri alma (sürüm numarası ve SHA-256 paketlenirken yazılır).
- `paketle.sh 1.2.3`: imzalı `.nhp` paketini ve `guncelle.sh`'i `cikti/` altına üretir.
- `SURUM-NOTU.md`: son sürümün notu.

Yeni panel `/data/.nas-hafif/yama/nas-panel` dosyasıdır; bellek, ısı ve sağlık betikleri (`panel/ek/`) içine gömülüdür. 10 saniye içinde düşerse NAS gömülü eski panele döner.

Panelden yükleme ekranı yalnız `panel/guncelle.go` içindeki açık anahtarla imzalanmış paketi kabul eder. Kendi paketini üretecek olan `cd panel && go run ./imzala anahtar` çıktısını oraya yazar.
