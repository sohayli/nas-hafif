package main

import (
	"bufio"
	"crypto/hmac"
	"crypto/pbkdf2"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

// 15.11 kullanıcı: "parolayı default belirle, panelden değiştirelim". Değişene dek panel kırmızı uyarı gösterir.
var varsayilanParola = "" // derlemede -ldflags "-X main.varsayilanParola=…" (panel/varsayilan-parola, repoda yok)
var kullanici = "hayli" // kullaniciOku: arkadaş kurulumu /data/.nas-hafif/kullanici'ya Seagate adını yazar

func kullaniciOku() {
	b, _ := os.ReadFile(filepath.Join(ayarDiz, "kullanici"))
	k := strings.TrimSpace(string(b))
	if k != "" && strings.Trim(k, "abcdefghijklmnopqrstuvwxyz0123456789_-") == "" { // init/nas-ayar ile aynı kural
		kullanici = k
	}
}
const turSayisi = 20000 // PBKDF2-SHA256; Armada 370'te ~0,3 sn

// Oturum = imzalı çerez (bitiş zamanı + rastgele + HMAC). Sunucuda durum yok: panel yeniden başlasa ya da NAS
// yeniden açılsa da çıkış olmaz (15.11: yama sonrası kullanıcı çıkışa düştü). Parola değişince anahtar yenilenir.
var anahtar struct {
	sync.Mutex
	b []byte
}

func anahtarDosya() string { return filepath.Join(ayarDiz, "oturum-anahtari") }

func oturumAnahtari(yeni bool) []byte {
	anahtar.Lock()
	defer anahtar.Unlock()
	if anahtar.b == nil && !yeni {
		if b, err := os.ReadFile(anahtarDosya()); err == nil && len(b) == 32 {
			anahtar.b = b
		}
	}
	if anahtar.b == nil || yeni {
		b := make([]byte, 32)
		rand.Read(b)
		atomikYaz(anahtarDosya(), b, 0o600)
		anahtar.b = b
	}
	return anahtar.b
}

func imza(govde string) string {
	m := hmac.New(sha256.New, oturumAnahtari(false))
	m.Write([]byte(govde))
	return hex.EncodeToString(m.Sum(nil))
}

func parolaDosya() string    { return filepath.Join(ayarDiz, "panel-parola") }
func varsayilanDosya() string { return filepath.Join(ayarDiz, "parola-varsayilan") }

func parolaGecerli(p string) error {
	if len(p) < 6 {
		return errors.New("parola en az 6 karakter olsun")
	}
	for _, c := range p {
		if c < 0x21 || c > 0x7e {
			return errors.New("boşluk ve Türkçe harf (ğ ş ı ö ü ç) kullanma")
		}
	}
	return nil
}

// parolaAyarla: panel girişi + Samba (Depo/Time Machine) aynı parola.
func parolaAyarla(p string, varsayilan bool) error {
	if err := parolaGecerli(p); err != nil {
		return err
	}
	tuz := make([]byte, 16)
	rand.Read(tuz)
	k, err := pbkdf2.Key(sha256.New, p, tuz, turSayisi, 32)
	if err != nil {
		return err
	}
	os.MkdirAll(ayarDiz, 0o755)
	satir := fmt.Sprintf("pbkdf2-sha256$%d$%x$%x\n", turSayisi, tuz, k)
	if err := atomikYaz(parolaDosya(), []byte(satir), 0o600); err != nil {
		return err
	}
	smb := exec.Command("smbpasswd", "-s", "-a", kullanici)
	smb.Stdin = strings.NewReader(p + "\n" + p + "\n")
	if out, err := smb.CombinedOutput(); err != nil {
		return fmt.Errorf("Samba parolası: %v %s", err, out)
	}
	if varsayilan {
		os.WriteFile(varsayilanDosya(), nil, 0o644)
	} else {
		os.Remove(varsayilanDosya())
	}
	return nil
}

func parolaDogru(p string) bool {
	b, err := os.ReadFile(parolaDosya())
	if err != nil {
		return false
	}
	f := strings.Split(strings.TrimSpace(string(b)), "$")
	if len(f) != 4 || f[0] != "pbkdf2-sha256" {
		return false
	}
	tur, _ := strconv.Atoi(f[1])
	tuz, e1 := hex.DecodeString(f[2])
	beklenen, e2 := hex.DecodeString(f[3])
	if e1 != nil || e2 != nil || tur < 1000 {
		return false
	}
	k, err := pbkdf2.Key(sha256.New, p, tuz, tur, len(beklenen))
	return err == nil && hmac.Equal(k, beklenen)
}

func parolaStdin() {
	s := bufio.NewScanner(os.Stdin)
	var p [2]string
	for i := range p {
		if s.Scan() {
			p[i] = s.Text()
		}
	}
	if p[0] == "" || p[0] != p[1] {
		fmt.Fprintln(os.Stderr, "parolalar aynı değil")
		os.Exit(2)
	}
	if err := parolaAyarla(p[0], false); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(3)
	}
}

func oturumAc(w http.ResponseWriter) {
	b := make([]byte, 8)
	rand.Read(b)
	govde := fmt.Sprintf("%d.%x", time.Now().Add(30*24*time.Hour).Unix(), b)
	t := govde + "." + imza(govde)
	http.SetCookie(w, &http.Cookie{Name: "oturum", Value: t, Path: "/", HttpOnly: true, SameSite: http.SameSiteStrictMode,
		MaxAge: 30 * 24 * 3600})
}

func oturumVar(r *http.Request) bool {
	c, err := r.Cookie("oturum")
	if err != nil {
		return false
	}
	i := strings.LastIndex(c.Value, ".")
	if i < 0 || !hmac.Equal([]byte(imza(c.Value[:i])), []byte(c.Value[i+1:])) {
		return false
	}
	bitis, _ := strconv.ParseInt(strings.SplitN(c.Value, ".", 2)[0], 10, 64)
	return time.Now().Unix() < bitis
}

var girisKilit sync.Mutex // tahmin denemelerini sıraya sokar

func giris(w http.ResponseWriter, r *http.Request) {
	var g struct{ Kullanici, Parola string }
	if jsonOku(r, &g) != nil {
		hata(w, 400, "istek")
		return
	}
	girisKilit.Lock()
	defer girisKilit.Unlock()
	if (g.Kullanici != "" && g.Kullanici != kullanici) || !parolaDogru(g.Parola) {
		time.Sleep(time.Second)
		hata(w, 401, "parola yanlış")
		return
	}
	oturumAc(w)
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

func cikis(w http.ResponseWriter, r *http.Request) {
	http.SetCookie(w, &http.Cookie{Name: "oturum", Path: "/", MaxAge: -1})
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

// korumali: oturum şart; değiştiren isteklerde özel başlık şart (başka siteden gelen istek önce izin sorar, verilmez).
func korumali(h http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !oturumVar(r) {
			hata(w, 401, "giriş gerekli")
			return
		}
		if r.Method != http.MethodGet && r.Header.Get("X-NAS") != "1" {
			hata(w, 403, "istek türü")
			return
		}
		h.ServeHTTP(w, r)
	})
}

func ayarParola(w http.ResponseWriter, r *http.Request) {
	var g struct{ Yeni string }
	if jsonOku(r, &g) != nil {
		hata(w, 400, "istek")
		return
	}
	if err := parolaAyarla(g.Yeni, false); err != nil {
		hata(w, 400, err.Error())
		return
	}
	oturumAnahtari(true) // eski oturumlar düşer, bu tarayıcı yeni oturumla devam eder
	oturumAc(w)
	jsonYaz(w, 200, map[string]bool{"ok": true})
}
