# nas-hafif

Seagate Personal Cloud (tek diskli, Marvell Armada 370, 512 MB RAM) için hafif Linux sistemi ve web paneli.

**Kurulu NAS'ı güncellemek için:** [son sürüm](https://github.com/sohayli/nas-hafif/releases/latest). Yapay zekâ asistanına bu linki vermen yeterli; kurulum notları sayfadadır.

- `sistem/` — çekirdek + rootfs derleme (`kur.sh`), cihaza yükleme (`yukle.sh`), açılış betiği ve araçlar (`ek/`)
- `panel/` — Go web paneli (`nas-panel`) ve React arayüzü (`web/`); uçtan uca testler `panel/test/`
- `arkadas/` — başka bir Personal Cloud'a kurulum paketi (Mac: `Kur.command` → `seagate-kur.sh`) ve Seagate'i serinletme betiği
- `nas` — Mac'ten yönetim komutu; `nas_api.py`, `API.md` — Seagate yerel API notları
- Ayrıntılar: [SISTEM.md](SISTEM.md)

Varsayılan panel parolası kurulumdan sonra panelden değiştirilmelidir.
