#!/usr/bin/env python3
"""Mac tarafındaki NAS ucu: kontrol + acil depolama. Seagate sisteminde de, kendi hafif sistemimizde de çalışır.

  nas durum              erişim, sistem türü, disk uyuyor mu (diski uyandırmadan), sıcaklık, boş alan
  nas uyku [dk]          disk uyku süresini göster / ayarla
  nas bagla | ayir       NAS'ı ~/NAS altına bağla / ayır (Finder'da da görünür)
  nas tasi <yol>... [-y] [--acil]   Mac'ten NAS'a TAŞI: kopyala → sağlama ile doğrula → kaynağı sil
  nas geri <yol>         taşınanı Mac'e geri getir (orijinal yerine)
  nas foto [--sil]       USB'deki telefondan fotoğrafları NAS'a aktar (Depo/Fotograflar/YIL/YIL-AY); --sil: doğrulananı telefondan sil
  nas parola             nas-hafif parolası (sen yazarsın; arayüz + Depo + Time Machine girişi)
Kural (kullanıcı 15.11): NAS gürültülü → 00–07 arası işlem yok, yalnız --acil ile.
"""
import datetime, json, os, shlex, subprocess, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
IP = "nas-hafif.local"   # 15.11: modemde DHCP; ad mDNS ile çözülür (doğrudan kabloda da)
BAG = Path.home() / "NAS"
HEDEF = "mac-tasinan"            # NAS Public paylaşımı içindeki klasör
KAYIT = Path(__file__).resolve().parent / "tasinan.jsonl"


def sh(*a, **k):
    return subprocess.run(a, capture_output=True, text=True, **k)


def ssh(komut):
    return sh("ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5", "nas", komut)


def seagate_mi():
    r = sh("curl", "-s", "-m", "3", "-X", "POST", f"http://{IP}/api/external/8.0/system.System.get_infos", "-d", "{}")
    return '"Seagate"' in r.stdout


def gece_kontrol(acil):
    if 0 <= datetime.datetime.now().hour < 7 and not acil:
        sys.exit("Gece 00–07 arası NAS'a dokunmuyorum (gürültü kuralı). Gerçekten acilse --acil ekle.")


def bagli():
    return str(BAG) in sh("mount").stdout


def bagla():
    if bagli():
        return
    BAG.mkdir(exist_ok=True)
    # Seagate: misafir Public · nas-hafif: hayli/Depo (parola Anahtar Zinciri'nden ya da sorulur)
    r = sh("mount_smbfs", "-N", f"//guest@{IP}/Public", str(BAG)) if seagate_mi() else \
        subprocess.run(["mount_smbfs", f"//hayli@{IP}/Depo", str(BAG)], text=True, stderr=subprocess.PIPE)
    if r.returncode:
        sys.exit(f"Bağlanamadı: {r.stderr.strip()} (kablo takılı mı? `nas durum`)")


def durum():
    if sh("ping", "-c", "1", "-t", "2", IP).returncode:
        sys.exit(f"NAS'a ulaşılamıyor ({IP}). Kablo/güç kontrol et; Mac Ethernet 192.168.2.50 olmalı.")
    sg = seagate_mi()
    print("Sistem:", "Seagate NAS OS" if sg else "nas-hafif (kendi sistemimiz)")
    r = ssh("hdparm -C /dev/sda | awk '/state/{print $NF}'; for d in /media/internal_1 /data; do grep -q \" $d \" /proc/mounts && df -h $d | tail -1 && break; done; true")
    print("Disk:", r.stdout.strip().replace("\n", " | ") if r.returncode == 0 else f"SSH yok ({r.stderr.strip()[:80]})")
    if sg:
        from nas_api import cagir
        li = {"list_info": {"__type__": "ListInfo", "__version__": 0, "__sub_version__": 0,
                            "__properties__": {"offset": 0, "limit": -1, "search_parameters": {}}}}
        kod, d = cagir("hw_monitoring.Administration.list_temperatures", json.dumps(li))
        if kod == 200:
            print("Sıcaklık:", ", ".join(f"{e['__properties__']['name']} {e['__properties__']['value']}°C" for e in d["temperatures"]["__elements__"]))
    else:
        print("Isı:", ssh("cat /run/isi").stdout.strip() or "?")
    print("Mac'te bağlı:", BAG if bagli() else "hayır (nas bagla)")


def uyku(dk=None):
    if not seagate_mi():
        if dk is None:
            sys.exit("nas-hafif: süre ayarı hdparm ile, `nas uyku <dk>`")
        r = ssh(f"hdparm -S {min(int(dk) * 12, 240)} /dev/sda")  # 1–240 → 5 sn katları (en çok 20 dk)
        print(r.stdout or r.stderr); return
    from nas_api import cagir
    kod, d = cagir("powersave.PowersaveAdministration.get_config")
    p = d["config"]["__properties__"]
    if dk is not None:
        p["spindown_enabled"] = True
        p["spindown_wait_time"]["__value__"] = int(float(dk) * 60)
        cagir("powersave.PowersaveAdministration.set_config", json.dumps({"config": d["config"]}))
        kod, d = cagir("powersave.PowersaveAdministration.get_config"); p = d["config"]["__properties__"]
    print(f"Disk uyku: {'açık' if p['spindown_enabled'] else 'KAPALI'}, {p['spindown_wait_time']['__value__'] // 60} dk")


def parola():
    if seagate_mi():
        sys.exit("Seagate sisteminde parola panelden değişir; bu komut nas-hafif içindir.")
    import getpass
    p1 = getpass.getpass("NAS parolası (hayli): "); p2 = getpass.getpass("Tekrar: ")
    if not p1 or p1 != p2:
        sys.exit("Parolalar aynı değil, değişmedi.")
    r = subprocess.run(["ssh", "-o", "BatchMode=yes", "nas", "nas-ayar parola"], input=f"{p1}\n{p1}\n",
                       capture_output=True, text=True)
    print("Parola ayarlandı." if r.returncode == 0 else f"Hata: {r.stderr.strip()}")
    print(f"Arayüz: http://{IP} (kullanıcı hayli)")


def tasi(yollar, evet, acil):
    gece_kontrol(acil)
    yollar = [Path(y).expanduser().resolve() for y in yollar]
    eksik = [str(y) for y in yollar if not y.exists()]
    if eksik:
        sys.exit("Yok: " + ", ".join(eksik))
    boyut = sh("du", "-sch", *map(str, yollar)).stdout.strip().splitlines()[-1]
    print(f"NAS'a taşınacak ({boyut}):", *yollar, sep="\n  ")
    if not evet and input("Kopyalanıp doğrulandıktan sonra Mac'ten SİLİNECEK. Devam? [e/H] ").lower() != "e":
        sys.exit("Vazgeçildi.")
    bagla()
    for y in yollar:
        hedef = BAG / HEDEF / datetime.date.today().isoformat() / str(y.parent).lstrip("/")
        hedef.mkdir(parents=True, exist_ok=True)
        if sh("rsync", "-a", str(y), str(hedef) + "/").returncode:
            sys.exit(f"Kopyalama hatası, hiçbir şey silinmedi: {y}")
        # doğrulama: içerik sağlamasıyla ikinci geçiş fark göstermemeli
        fark = sh("rsync", "-anc", "--out-format=%n", str(y), str(hedef) + "/").stdout.strip()
        if fark:
            sys.exit(f"Doğrulama farkı, kaynak SİLİNMEDİ: {y}\n{fark[:500]}")
        sh("rm", "-rf", str(y))
        with open(KAYIT, "a") as f:
            f.write(json.dumps({"kaynak": str(y), "nas": str(hedef / y.name), "tarih": datetime.datetime.now().isoformat(timespec="seconds")}, ensure_ascii=False) + "\n")
        print(f"  taşındı: {y} → {hedef / y.name}")


def geri(yol):
    yol = str(Path(yol).expanduser().resolve())
    kayitlar = [json.loads(s) for s in KAYIT.read_text().splitlines()] if KAYIT.exists() else []
    k = next((k for k in reversed(kayitlar) if k["kaynak"] == yol), None)
    if not k:
        sys.exit("Bu yol için taşıma kaydı yok. Kayıtlar: " + str(KAYIT))
    bagla()
    if sh("rsync", "-a", k["nas"], str(Path(yol).parent) + "/").returncode:
        sys.exit("Geri kopyalama hatası.")
    print(f"Geri geldi: {yol} (NAS'taki kopya duruyor: {k['nas']})")


def foto(sil, acil):
    gece_kontrol(acil)
    if sil and input("NAS'taki kopyası doğrulananlar TELEFONDAN silinecek (iCloud Fotoğrafları açıksa her yerden). Devam? [e/H] ").lower() != "e":
        sys.exit("Vazgeçildi.")
    r = ssh("foto-aktar" + (" --sil" if sil else "") + "; k=$?; sed -n 's/^mesaj=//p' /run/foto/durum; exit $k")
    print((r.stdout + r.stderr).strip())
    sys.exit(r.returncode)


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help", "yardim"):
        print(__doc__); sys.exit()
    if a[0] == "durum": durum()
    elif a[0] == "uyku": uyku(a[1] if len(a) > 1 else None)
    elif a[0] == "bagla": bagla(); print("Bağlı:", BAG)
    elif a[0] == "ayir": print(sh("umount", str(BAG)).stderr or "Ayrıldı.")
    elif a[0] == "tasi": tasi([x for x in a[1:] if not x.startswith("-")], "-y" in a, "--acil" in a)
    elif a[0] == "geri": geri(a[1])
    elif a[0] == "foto": foto("--sil" in a, "--acil" in a)
    elif a[0] == "parola": parola()
    else: sys.exit(__doc__)
