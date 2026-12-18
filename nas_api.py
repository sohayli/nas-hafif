"""Seagate Personal Cloud (NAS OS 4.3) iç API istemcisi.

İmza (panel JS'inden, tbd/rkd fonksiyonları):
  imzalanan = "POST <yol>\nDate: <tarih>\n<gövde>"
  Authentication: HMAC-SHA1-DATE <base64(kullanıcı)>:<base64(hmac_sha1(anahtar, imzalanan))>
  Date-Auth: <tarih>
Anahtar = sha1hex(şifre); şifre macOS Anahtar Zinciri'nden okunur (öğe: nas-personalcloud); şifre bu dosyada ya da ekranda görünmez.
Kullanım: nas_api.py <modül.Sınıf.yöntem> ['<json gövde>']   ör. nas_api.py system.System.get_infos
"""
import base64, hashlib, hmac, json, os, subprocess, sys, urllib.request, urllib.error
from email.utils import formatdate

NAS = "http://192.168.2.100"
KULLANICI = os.environ.get("NAS_KULLANICI", "")  # Seagate hesabının kullanıcı adı


def imza(anahtar: str, yol: str, tarih: str, govde: str) -> str:
    metin = f"POST {yol}\nDate: {tarih}\n{govde}"
    h = hmac.new(anahtar.encode(), metin.encode(), hashlib.sha1).digest()
    return f"HMAC-SHA1-DATE {base64.b64encode(KULLANICI.encode()).decode()}:{base64.b64encode(h).decode()}"


def cagir(yontem: str, govde: str = "{}"):
    anahtar = subprocess.run(["security", "find-generic-password", "-s", "nas-personalcloud", "-w"],
                             capture_output=True, text=True, check=True).stdout.rstrip("\n")
    anahtar = hashlib.sha1(anahtar.encode()).hexdigest()  # panel anahtarı = sha1hex(şifre) (15.11 yerel karşılaştırmayla doğrulandı)
    yol = f"/api/external/8.0/{yontem}"
    # NAS saati internetsiz kaldığı için kayık; sunucu imzada kendi saatini bekliyor → saati NAS'ın Date başlığından al
    with urllib.request.urlopen(urllib.request.Request(NAS + "/", method="HEAD"), timeout=10) as r:
        tarih = r.headers.get("Date") or formatdate(usegmt=True)
    req = urllib.request.Request(NAS + yol, data=govde.encode(), method="POST", headers={
        "Authentication": imza(anahtar, yol, tarih, govde), "Date-Auth": tarih,
        "Content-Type": "text/plain;charset=UTF-8"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="ignore")[:300]


if __name__ == "__main__":
    if sys.argv[1:] == ["--test"]:
        # imza biçimi sabit girdide deterministik olmalı
        a = imza("k", "/api/x", "Sun, 15 Nov 2026 10:00:00 GMT", "{}")
        assert a.startswith("HMAC-SHA1-DATE c2FsaWhvemNhbmhheWxp:") and a == imza("k", "/api/x", "Sun, 15 Nov 2026 10:00:00 GMT", "{}")
        print("test ok"); sys.exit()
    kod, yanit = cagir(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "{}")
    print(kod); print(json.dumps(yanit, ensure_ascii=False, indent=1) if isinstance(yanit, dict) else yanit)
