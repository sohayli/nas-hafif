package main

import (
	"context"
	"net/http"
	"os/exec"
	"strings"
	"sync"
	"time"
)

// Fotoğraf aktarma (15.11 kullanıcı kararı): bekçi yok, paneldeki düğme sistem betiği foto-aktar'ı başlatır.
// Durum betiğin RAM'deki dosyasından (/run/foto/durum); telefon takılı mı sorusu yalnız USB'ye bakar, diske dokunmaz.
var (
	fotoAktar = ortam("NAS_FOTO", "foto-aktar")
	fotoDiz   = ortam("NAS_FOTO_DURUM", "/run/foto")
	fotoMu    sync.Mutex
	fotoCalis bool
	telefonA  struct {
		zaman time.Time
		ad    string
	}
)

// telefon: gphoto2 --auto-detect, ilk aygıtın adı ("" = yok). Sayfa 3 sn'de bir soruyor → 5 sn önbellek.
func telefon() string {
	if time.Since(telefonA.zaman) < 5*time.Second {
		return telefonA.ad
	}
	ctx, iptal := context.WithTimeout(context.Background(), 8*time.Second)
	defer iptal()
	out, _ := exec.CommandContext(ctx, "gphoto2", "--auto-detect").Output()
	ad := ""
	if l := strings.Split(strings.TrimSpace(string(out)), "\n"); len(l) > 2 {
		ad = strings.TrimSpace(l[2]) // "Apple iPhone            usb:001,004": ad ile kapı arası en az 2 boşluk
		if i := strings.Index(ad, "  "); i > 0 {
			ad = ad[:i]
		}
	}
	telefonA.zaman, telefonA.ad = time.Now(), ad
	return ad
}

func fotoDurum(w http.ResponseWriter, r *http.Request) {
	fotoMu.Lock()
	calis := fotoCalis
	tel := ""
	if !calis { // çalışırken USB betikte; ayrıca sormak oturumu bozabilir
		tel = telefon()
	}
	fotoMu.Unlock()
	d := anahtarDeger(fotoDiz+"/durum", "=")
	son := strings.Split(dosyaMetni(fotoDiz+"/log"), "\n")
	if len(son) > 6 {
		son = son[len(son)-6:]
	}
	jsonYaz(w, 200, map[string]any{"calisiyor": calis, "telefon": tel, "durum": d, "log": son})
}

func fotoBaslat(w http.ResponseWriter, r *http.Request) {
	var g struct{ Sil bool }
	if jsonOku(r, &g) != nil {
		hata(w, 400, "istek")
		return
	}
	if !bagliMi(veri) {
		hata(w, 409, "veri diski bağlı değil")
		return
	}
	fotoMu.Lock()
	defer fotoMu.Unlock()
	if fotoCalis {
		hata(w, 409, "aktarma zaten sürüyor")
		return
	}
	args := []string{}
	if g.Sil {
		args = append(args, "--sil")
	}
	c := exec.Command(fotoAktar, args...)
	if err := c.Start(); err != nil {
		hata(w, 500, err.Error())
		return
	}
	fotoCalis = true
	go func() {
		c.Wait()
		fotoMu.Lock()
		fotoCalis, telefonA.zaman = false, time.Time{}
		fotoMu.Unlock()
	}()
	jsonYaz(w, 200, map[string]bool{"ok": true})
}
