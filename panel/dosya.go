package main

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"mime"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

// Seagate'in kendi klasörleri ve bizim ayarlar dosya yöneticisinde görünmez (yanlışlıkla silinmesin).
var gizliKok = map[string]bool{"afp_db": true, "autoupdate": true, "lost+found": true, "reserved": true, "tmp": true,
	"torrent_dir": true, "var": true, "TimeMachine": true}

var errYol = errors.New("geçersiz yol")

// cozumle: kullanıcı yolu → /data altında gerçek yol. Gizli/dış yol yok.
func cozumle(yol string) (string, error) {
	temiz := path.Clean("/" + yol)
	for i, p := range strings.Split(temiz, "/")[1:] {
		if p == "" {
			continue
		}
		if strings.HasPrefix(p, ".") || (i == 0 && gizliKok[p]) {
			return "", errYol
		}
	}
	tam := filepath.Join(veri, filepath.FromSlash(temiz))
	if g, err := filepath.EvalSymlinks(tam); err == nil && g != veri && !strings.HasPrefix(g, veri+string(os.PathSeparator)) {
		return "", errYol
	}
	return tam, nil
}

func adGecerli(ad string) bool {
	return ad != "" && ad != "." && ad != ".." && !strings.HasPrefix(ad, ".") && !strings.ContainsAny(ad, "/\\\x00") && len(ad) <= 255
}

type oge struct {
	Ad      string `json:"ad"`
	Klasor  bool   `json:"klasor"`
	Boyut   int64  `json:"boyut"`
	Degisim int64  `json:"degisim"`
}

func dosyaListe(w http.ResponseWriter, r *http.Request) {
	tam, err := cozumle(r.URL.Query().Get("yol"))
	if err != nil {
		hata(w, 400, err.Error())
		return
	}
	girdiler, err := os.ReadDir(tam)
	if err != nil {
		hata(w, 404, "klasör açılamadı")
		return
	}
	kok := path.Clean("/"+r.URL.Query().Get("yol")) == "/"
	liste := []oge{}
	for _, g := range girdiler {
		if strings.HasPrefix(g.Name(), ".") || (kok && gizliKok[g.Name()]) {
			continue
		}
		bilgi, err := g.Info()
		if err != nil {
			continue
		}
		liste = append(liste, oge{g.Name(), g.IsDir(), bilgi.Size(), bilgi.ModTime().Unix()})
	}
	sort.Slice(liste, func(i, j int) bool {
		if liste[i].Klasor != liste[j].Klasor {
			return liste[i].Klasor
		}
		return strings.ToLower(liste[i].Ad) < strings.ToLower(liste[j].Ad)
	})
	jsonYaz(w, 200, liste)
}

// dosyaIndir: Range destekli (video ileri sarma, yarıda kalan indirme sürer). ?gor=1 tarayıcıda açar.
func dosyaIndir(w http.ResponseWriter, r *http.Request) {
	tam, err := cozumle(r.URL.Query().Get("yol"))
	if err != nil {
		hata(w, 400, err.Error())
		return
	}
	f, err := os.Open(tam)
	if err != nil {
		hata(w, 404, "dosya yok")
		return
	}
	defer f.Close()
	bilgi, err := f.Stat()
	if err != nil || bilgi.IsDir() {
		hata(w, 400, "klasör indirilemez")
		return
	}
	tur := "attachment"
	if r.URL.Query().Get("gor") == "1" {
		tur = "inline"
	}
	w.Header().Set("Content-Disposition", mime.FormatMediaType(tur, map[string]string{"filename": bilgi.Name()}))
	http.ServeContent(w, r, bilgi.Name(), bilgi.ModTime(), f)
}

// bosAd: aynı ad varsa "ad (2).uzantı".
func bosAd(klasor, ad string) string {
	hedef := filepath.Join(klasor, ad)
	uz := filepath.Ext(ad)
	for i := 2; dosyaVar(hedef); i++ {
		hedef = filepath.Join(klasor, fmt.Sprintf("%s (%d)%s", strings.TrimSuffix(ad, uz), i, uz))
	}
	return hedef
}

func rastgele() string { b := make([]byte, 6); rand.Read(b); return hex.EncodeToString(b) }

// dosyaYukle: akışla yazar (RAM'e almaz), bitince adlandırır; yarım yükleme görünür dosya bırakmaz.
func dosyaYukle(w http.ResponseWriter, r *http.Request) {
	klasor, err := cozumle(r.URL.Query().Get("yol"))
	if err != nil {
		hata(w, 400, err.Error())
		return
	}
	mr, err := r.MultipartReader()
	if err != nil {
		hata(w, 400, "yükleme biçimi")
		return
	}
	yuklenen := []string{}
	for {
		part, err := mr.NextPart()
		if err == io.EOF {
			break
		}
		if err != nil {
			hata(w, 400, "yükleme yarıda kesildi")
			return
		}
		ad := filepath.Base(part.FileName())
		if part.FileName() == "" || !adGecerli(ad) {
			continue
		}
		gec := filepath.Join(klasor, ".yukleniyor-"+rastgele())
		f, err := os.Create(gec)
		if err != nil {
			hata(w, 500, "yazılamadı: "+err.Error())
			return
		}
		_, err = io.Copy(f, part)
		if err == nil {
			err = f.Sync()
		}
		f.Close()
		if err != nil {
			os.Remove(gec)
			hata(w, 500, "yazılamadı: "+err.Error())
			return
		}
		hedef := bosAd(klasor, ad)
		if err := os.Rename(gec, hedef); err != nil {
			os.Remove(gec)
			hata(w, 500, err.Error())
			return
		}
		os.Chown(hedef, 1000, 1000) // Samba "hayli" kullanıcısı da yazabilsin
		yuklenen = append(yuklenen, filepath.Base(hedef))
	}
	jsonYaz(w, 200, map[string]any{"ok": true, "yuklenen": yuklenen})
}

func dosyaKlasor(w http.ResponseWriter, r *http.Request) {
	var g struct{ Yol, Ad string }
	if jsonOku(r, &g) != nil || !adGecerli(g.Ad) {
		hata(w, 400, "geçersiz ad")
		return
	}
	ust, err := cozumle(g.Yol)
	if err != nil {
		hata(w, 400, err.Error())
		return
	}
	hedef := filepath.Join(ust, g.Ad)
	if err := os.Mkdir(hedef, 0o755); err != nil {
		hata(w, 400, "oluşturulamadı (aynı ad var mı?)")
		return
	}
	os.Chown(hedef, 1000, 1000)
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

func dosyaAd(w http.ResponseWriter, r *http.Request) {
	var g struct{ Yol, Yeni string }
	if jsonOku(r, &g) != nil || !adGecerli(g.Yeni) {
		hata(w, 400, "geçersiz ad")
		return
	}
	eski, err := cozumle(g.Yol)
	if err != nil || eski == veri {
		hata(w, 400, "geçersiz yol")
		return
	}
	yeni := filepath.Join(filepath.Dir(eski), g.Yeni)
	if dosyaVar(yeni) {
		hata(w, 400, "bu adda bir şey var")
		return
	}
	if err := os.Rename(eski, yeni); err != nil {
		hata(w, 500, err.Error())
		return
	}
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

// Silme = çöpe taşıma (aynı disk, anında). Geri alınabilir; kalıcı silme yalnız "Çöpü boşalt".
func copDiz() string { return filepath.Join(ayarDiz, "cop") }

func dosyaSil(w http.ResponseWriter, r *http.Request) {
	var g struct{ Yollar []string }
	if jsonOku(r, &g) != nil || len(g.Yollar) == 0 {
		hata(w, 400, "istek")
		return
	}
	for _, y := range g.Yollar {
		tam, err := cozumle(y)
		if err != nil || tam == veri {
			hata(w, 400, "geçersiz yol: "+y)
			return
		}
		kimlik := fmt.Sprintf("%d-%s", time.Now().Unix(), rastgele())
		d := filepath.Join(copDiz(), kimlik)
		if err := os.MkdirAll(d, 0o755); err != nil {
			hata(w, 500, err.Error())
			return
		}
		os.WriteFile(filepath.Join(d, ".yol"), []byte(path.Clean("/"+y)), 0o644)
		if err := os.Rename(tam, filepath.Join(d, filepath.Base(tam))); err != nil {
			os.RemoveAll(d)
			hata(w, 500, err.Error())
			return
		}
	}
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

type copOge struct {
	Kimlik string `json:"kimlik"`
	Yol    string `json:"yol"`
	Klasor bool   `json:"klasor"`
	Boyut  int64  `json:"boyut"`
	Zaman  int64  `json:"zaman"`
}

func copListe(w http.ResponseWriter, r *http.Request) {
	liste := []copOge{}
	girdiler, _ := os.ReadDir(copDiz())
	for _, g := range girdiler {
		d := filepath.Join(copDiz(), g.Name())
		yol := dosyaMetni(filepath.Join(d, ".yol"))
		b, err := os.Stat(filepath.Join(d, path.Base(yol)))
		if yol == "" || err != nil {
			continue
		}
		var zaman int64
		fmt.Sscanf(g.Name(), "%d-", &zaman)
		liste = append(liste, copOge{g.Name(), yol, b.IsDir(), b.Size(), zaman})
	}
	sort.Slice(liste, func(i, j int) bool { return liste[i].Zaman > liste[j].Zaman })
	jsonYaz(w, 200, liste)
}

func copGeri(w http.ResponseWriter, r *http.Request) {
	var g struct{ Kimlik string }
	if jsonOku(r, &g) != nil || !adGecerli(g.Kimlik) {
		hata(w, 400, "istek")
		return
	}
	d := filepath.Join(copDiz(), g.Kimlik)
	yol := dosyaMetni(filepath.Join(d, ".yol"))
	hedef, err := cozumle(yol)
	if yol == "" || err != nil {
		hata(w, 404, "çöpte yok")
		return
	}
	os.MkdirAll(filepath.Dir(hedef), 0o755)
	hedef = bosAd(filepath.Dir(hedef), filepath.Base(hedef))
	if err := os.Rename(filepath.Join(d, path.Base(yol)), hedef); err != nil {
		hata(w, 500, err.Error())
		return
	}
	os.RemoveAll(d)
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

func copBosalt(w http.ResponseWriter, r *http.Request) {
	if err := os.RemoveAll(copDiz()); err != nil {
		hata(w, 500, err.Error())
		return
	}
	jsonYaz(w, 200, map[string]bool{"ok": true})
}
