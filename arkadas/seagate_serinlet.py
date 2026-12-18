#!/usr/bin/env python3
"""Seagate Personal Cloud serinletme betiği (NAS OS 4.x).

Ne yapar:
  1. Cihazın sağlık durumunu, disk ve işlemci sıcaklığını gösterir.
  2. Diski sürekli meşgul edip ısıtan arka plan servislerini kapatır:
     UPnP/DLNA (TV'ye yayın), Seagate Media (telefon uygulaması), iTunes, AFP (eski Apple paylaşımı),
     Seagate Access (uzaktan erişim). Dosya paylaşımı (SMB) açık kalır.
  3. Disk uykusunu açar: boşta 5 dakika sonra disk durur (panel en az 20 dk veriyor).
Dosyalara dokunmaz. Kapatılan her şey panelden (Ayarlar > Hizmetler / Güç) tek tıkla geri açılır.

Çalıştırma:  python3 seagate_serinlet.py          (Windows: py seagate_serinlet.py)
Yalnız bakmak için:  python3 seagate_serinlet.py --kuru
Şifre yalnız bu bilgisayarda imza üretmek için kullanılır, hiçbir yere kaydedilmez ya da gönderilmez.
"""
import base64, getpass, hashlib, hmac, json, socket, sys, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

LI = {"list_info": {"__type__": "ListInfo", "__version__": 0, "__sub_version__": 0,
                    "__properties__": {"offset": 0, "limit": -1, "search_parameters": {}}}}


class GirisHatasi(Exception):
    pass


def anonim(url, yontem, govde=None, sure=15):
    """Girişsiz (cihazın herkese açık) API çağrısı."""
    req = urllib.request.Request(f"{url}/api/external/8.0/{yontem}", data=json.dumps(govde or {}).encode(), method="POST")
    with urllib.request.urlopen(req, timeout=sure) as r:
        return json.loads(r.read())


def personal_cloud_mu(ip):
    try:
        p = anonim("http://" + ip, "system.System.get_infos", sure=2)["infos"]["__properties__"]
        return ip if p.get("vendor_name") == "Seagate" else None
    except Exception:
        return None


def bul_nas():
    """Önce PersonalCloud.local adına, olmazsa ev ağının tamamına bakar."""
    try:
        ip = socket.gethostbyname("PersonalCloud.local")
        if personal_cloud_mu(ip):
            return ip
    except OSError:
        pass
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1)); benim = s.getsockname()[0]  # paket gönderilmez, yalnız kendi IP'mizi öğreniriz
    finally:
        s.close()
    ag = benim.rsplit(".", 1)[0]
    print(f"  {ag}.* ağı taranıyor (~10 sn)...")
    with ThreadPoolExecutor(64) as ex:
        for ip in ex.map(personal_cloud_mu, (f"{ag}.{i}" for i in range(1, 255))):
            if ip:
                return ip
    return None


SERVISLER = [("upnp", "UPnP/DLNA (TV'ye medya yayını)"), ("sms", "Seagate Media (telefon uygulaması)"),
             ("itunes", "iTunes medya sunucusu"), ("afp", "AFP (eski Apple paylaşımı)")]
UYKU_SN = 300  # 5 dakika


class Nas:
    def __init__(self, adres, kullanici, sifre):
        self.url = "http://" + adres
        self.kullanici = kullanici
        self.anahtar = hashlib.sha1(sifre.encode()).hexdigest()  # panelin kullandığı anahtar

    def cagir(self, yontem, govde=None):
        govde = json.dumps(govde or {})
        yol = "/api/external/8.0/" + yontem
        with urllib.request.urlopen(urllib.request.Request(self.url + "/", method="HEAD"), timeout=15) as r:
            tarih = r.headers["Date"]  # imza cihazın kendi saatiyle olmalı
        imza = hmac.new(self.anahtar.encode(), f"POST {yol}\nDate: {tarih}\n{govde}".encode(), hashlib.sha1).digest()
        kimlik = base64.b64encode(self.kullanici.encode()).decode()
        req = urllib.request.Request(self.url + yol, data=govde.encode(), method="POST", headers={
            "Authentication": f"HMAC-SHA1-DATE {kimlik}:{base64.b64encode(imza).decode()}",
            "Date-Auth": tarih, "Content-Type": "text/plain;charset=UTF-8"})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            if e.code == 401:
                raise GirisHatasi()
            raise


def sicakliklar(nas):
    d = nas.cagir("hw_monitoring.Administration.list_temperatures", LI)
    ad = {"DiskSmart#0": "Disk", "Cpu#0": "İşlemci"}
    return ", ".join(f"{ad.get(e['__properties__']['name'], e['__properties__']['name'])} {e['__properties__']['value']}°C"
                     for e in d["temperatures"]["__elements__"])


def main():
    kuru = "--kuru" in sys.argv
    print(__doc__.split("Çalıştırma:")[0])
    print("NAS aranıyor...")
    adres = bul_nas() or input("  Bulunamadı. Panele girerken yazdığın adresi yaz (ör. 192.168.1.45): ").strip()
    kullanicilar = anonim("http://" + adres, "simple_sharing.SimpleSharing.list_users", {"with_parameters": [], **LI})
    yoneticiler = [e["__properties__"]["login"] for e in kullanicilar["user_list"]["__elements__"] if e["__properties__"].get("is_admin")]
    kullanici = yoneticiler[0] if len(yoneticiler) == 1 else input(f"  Hangi kullanıcı? {', '.join(yoneticiler)}: ").strip()
    print(f"  Bulundu: {adres}, kullanıcı: {kullanici}\n")

    for deneme in range(3):
        nas = Nas(adres, kullanici, getpass.getpass("NAS şifresi (yazarken görünmez, sonra Enter): "))
        try:
            saglik = nas.cagir("hw_monitoring.Administration.health_state")["state"]
            break
        except GirisHatasi:
            print("  Şifre yanlış." + (" Tekrar dene." if deneme < 2 else ""))
    else:
        sys.exit("3 kez yanlış girildi, durdum (cihaz hesabı kilitlemesin diye). Şifreyi kontrol edip sonra tekrar çalıştır.")

    print("\nSağlık:", saglik)
    print("Sıcaklık:", sicakliklar(nas))
    servis = {e["__properties__"]["name"]: e["__properties__"] for e in nas.cagir("services.ServiceAdministration.list")["list"]["__elements__"]}
    uzak = nas.cagir("sdrive.Management.get_remote_access")["enabled"]
    guc = nas.cagir("powersave.PowersaveAdministration.get_config")["config"]
    sure = guc["__properties__"]["spindown_wait_time"]["__value__"]
    print(f"Disk uyku: {'açık, ' + str(sure // 60) + ' dk' if guc['__properties__']['spindown_enabled'] else 'KAPALI (disk hiç durmuyor)'}")

    print("\nArka plan servisleri:")
    for ad, aciklama in SERVISLER:
        p = servis.get(ad, {})
        if not p.get("enabled"):
            print(f"  {aciklama}: zaten kapalı"); continue
        if not kuru:
            nas.cagir("services.ServiceAdministration.modify", {"service_name": ad, "service": {
                "__type__": "Service", "__version__": 8, "__sub_version__": 0,
                "__properties__": {"enabled": False, "enabled_by_default_on_share": p.get("enabled_by_default_on_share", False)}}})
        print(f"  {aciklama}: {'kapatılacak' if kuru else 'KAPATILDI'}")
    if not uzak:
        print("  Seagate Access (uzaktan erişim): zaten kapalı")
    else:
        if not kuru:
            nas.cagir("sdrive.Management.set_remote_access", {"enabled": False})
        print(f"  Seagate Access (uzaktan erişim): {'kapatılacak' if kuru else 'KAPATILDI'}")

    if guc["__properties__"]["spindown_enabled"] and sure == UYKU_SN:
        print(f"\nDisk uyku: zaten {UYKU_SN // 60} dk")
    else:
        if not kuru:
            guc["__properties__"]["spindown_enabled"] = True
            guc["__properties__"]["spindown_wait_time"]["__value__"] = UYKU_SN
            nas.cagir("powersave.PowersaveAdministration.set_config", {"config": guc})
            sure = nas.cagir("powersave.PowersaveAdministration.get_config")["config"]["__properties__"]["spindown_wait_time"]["__value__"]
        print(f"\nDisk uyku: {UYKU_SN // 60} dk {'yapılacak' if kuru else 'AÇILDI (cihazdaki değer: ' + str(sure // 60) + ' dk)'}")

    print("\nBitti." + (" (--kuru: hiçbir şey değiştirilmedi)" if kuru else ""))
    print("Cihazda fan yok: dik dursun, etrafı açık olsun, modemin ya da başka bir cihazın üstüne konmasın.")
    print("1 saat sonra betiği --kuru ile tekrar çalıştırıp sıcaklığı karşılaştırabilirsin.")


if __name__ == "__main__":
    main()
