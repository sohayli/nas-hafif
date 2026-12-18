# Seagate Personal Cloud (SRN21C) — NAS OS 4.3.15.1 iç API notu (15.11.2026)

- Adres: http://192.168.2.100 (doğrudan kablo, Mac en0 = 192.168.2.50/24 elle)
- Çağrı: `POST /api/external/8.0/<modül>.<Sınıf>.<yöntem>`, gövde JSON.
- Kimlik: her istek `Authentication: HMAC-SHA1-…` + `Date-Auth` başlığıyla imzalı (GWT istemcisi oturum anahtarıyla hesaplar).
  Çerezle düz fetch → 500 "Not enough rights". Kendi panelimiz için bu imza şeması çözülmeli.
- Görülen yöntemler:
  - `services.ServiceAdministration.modify {"service_name":"upnp|sms|afp", "service":{"__type__":"Service","__version__":8,"__sub_version__":0,"__properties__":{"enabled":false,...}}}`
  - `sdrive.Management.set_remote_access {"enabled":false}` (Seagate Access)
  - `services.SshAccessAdministration.get_enabled / get_port` → SSH panelden açılabilir olabilir
  - `services.ServiceListManager.get_list`, `services.ServiceAdministration.list`
- Panel otomasyonu: ayrı Chrome `--user-data-dir ~/.cache/nas-panel-chrome --remote-debugging-port=9450`; araçlar cdp.py, menu.py, tikla.py.
- 15.11 kapatılanlar (uyku için): UPnP/DLNA, Seagate Media, Seagate Access, AFP. Açık: yalnız SMB. Uyku: "Sabit sürücüyü kapat 20 dakika sonra".
- `powersave.PowersaveAdministration.get_config/set_config`: spindown_wait_time (sn; UI 1200–3600 + kapalı), sleepmode_enabled, schedule_poweroff_enabled, schedule_poweron_enabled (UI'de görünmüyor), wake_on_lan, led'ler.
- İmza gövdeyi de kapsıyor: gövdesi değiştirilen istek → 401 + panel oturumu düşer (15.11 600 sn denemesi reddedildi, ayar 1200'de kaldı).
- Donanım: system.System.get_infos → product_id cumulus, hardware_id n090103, sürüm 4.3.15.1. CPU Marvell ARMADA 370 (88F6707) tek çekirdek ~1,0–1,2 GHz, 512 MB DDR3 (SmallNetBuilder + techinfodepot).
- İmza çözüldü (JS tbd/rkd): imzalanan = "POST <yol>\nDate: <tarih>\n<gövde>", başlık `Authentication: HMAC-SHA1-DATE <b64 kullanıcı>:<b64 hmac_sha1(anahtar, imzalanan)>` + `Date-Auth`. Tuz yok → anahtar büyük ihtimalle şifrenin kendisi (doğrulanmadı). Ayrıca TOKEN-DATE ve INVITE_AUTH kipleri var.
- İstemci: nas_api.py (anahtar Anahtar Zinciri `nas-personalcloud`). Panelde "userblocked" durumu var: hatalı imzayı tekrar tekrar deneme, kilitlenir.
- Modül listesi: ui/moduller_v8.json (v8: 52 modül; v7+v8 = 106 sınıf). Bundle: ui/08244D13….cache.js
- 15.11 13:24 istemci denemesi: 1) Date=Mac saati → "Time is skewed by 146 days" (NAS saati 22.06.2026, NTP yok); 2) Date=NAS Date başlığı + anahtar=şifre → 401 "Failed" (http_authentication_unicorn.py:243). Kör deneme DURDU (kilit riski). Sonraki: panelde b64_hmac_sha1 sarmalayıcısıyla (imzalanan metin, imza) çifti yakala, yerelde karşılaştır.
- 15.11 13:25 ÇÖZÜLDÜ: anahtar = sha1hex(şifre) (panelde b64_hmac_sha1 sarmalanıp (metin, imza) yakalandı, yerelde karşılaştırıldı; anahtar kaydedilmedi). Date = NAS'ın kendi saati (HTTP Date başlığı). nas_api.py çalışıyor (get_config 200).
- spindown_wait_time API ile 60 sn yapıldı (panel en az 1200 veriyordu), cihaz kabul etti, geri okuma 60. TEST İÇİN; sonra 300–600'e çekilecek.
