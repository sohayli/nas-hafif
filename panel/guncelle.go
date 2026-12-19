package main

import (
	"archive/tar"
	"compress/gzip"
	"context"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"syscall"
	"time"
)

// Güncelleme paketi (.nhp) = 64 bayt ed25519 imza + tar.gz (nas-panel + VERSION). Yama düzenine (init.v1) konur:
// yeniden açılış yok, çekirdeğe ve açılış bölümüne dokunulmaz; panel düşerse init gömülü panele döner.
// Bellek/ısı/sağlık betikleri panelin içindedir (ek.go).
// Paket root olarak çalışır: yalnız imza anahtarının sahibi (panel/imzala) paket üretebilir.
const (
	paketImzaOn = "nas-hafif-guncelleme-1\n"
	paketSinir  = 128 << 20
)

var (
	paketAnahtar = "hWJm25E9MXP0OPd7vRQM+4o3+R1PyNp652s3zjaAxB8=" // özel yarısı repoda değil
	panelSurum   = ""                                             // derlemede -X main.panelSurum=…
	panelBasla   = time.Now()
	surumBicim   = regexp.MustCompile(`^[A-Za-z0-9._-]{1,64}$`)
)

type paketBilgi struct {
	Surum string `json:"surum"`
	diz   string
}

var guncelleme struct {
	sync.Mutex
	hazir  *paketBilgi
	mesgul bool
	asama  string // "" | kuruluyor | yeniden
	hata   string
}

func guncellemeDiz() string { return filepath.Join(ayarDiz, "guncelleme") }

func paketDogrula(imza, ozet []byte) bool {
	a, err := base64.StdEncoding.DecodeString(paketAnahtar)
	return err == nil && len(a) == ed25519.PublicKeySize && ed25519.Verify(a, append([]byte(paketImzaOn), ozet...), imza)
}

// paketAl: diske akıtır (RAM 492 MB), önce imzaya bakar, sonra açar.
func paketAl(r io.Reader, diz string) (*paketBilgi, error) {
	imza := make([]byte, ed25519.SignatureSize)
	if _, err := io.ReadFull(r, imza); err != nil {
		return nil, errors.New("dosya bir nas-hafif güncelleme paketi değil")
	}
	gec := filepath.Join(diz, "paket.tgz")
	f, err := os.OpenFile(gec, os.O_RDWR|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return nil, err
	}
	defer os.Remove(gec)
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(io.MultiWriter(f, h), r); err != nil {
		return nil, errors.New("yükleme yarıda kesildi ya da paket çok büyük")
	}
	if !paketDogrula(imza, h.Sum(nil)) {
		return nil, errors.New("paketin imzası geçersiz: dosya bozuk ya da başkası tarafından hazırlanmış")
	}
	if _, err := f.Seek(0, io.SeekStart); err != nil {
		return nil, err
	}
	return paketAc(f, diz)
}

func paketAc(r io.Reader, diz string) (*paketBilgi, error) {
	z, err := gzip.NewReader(r)
	if err != nil {
		return nil, errors.New("paket açılamadı")
	}
	kalan := int64(paketSinir)
	for t := tar.NewReader(z); ; {
		b, err := t.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			return nil, errors.New("paket açılamadı")
		}
		if b.Typeflag != tar.TypeReg || (b.Name != "VERSION" && b.Name != "nas-panel") || b.Size > kalan {
			return nil, errors.New("pakette beklenmeyen dosya: " + b.Name)
		}
		kalan -= b.Size
		f, err := os.OpenFile(filepath.Join(diz, b.Name), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o700)
		if err != nil {
			return nil, err
		}
		_, err = io.Copy(f, t)
		if err == nil {
			err = f.Sync()
		}
		if k := f.Close(); err == nil {
			err = k
		}
		if err != nil {
			return nil, err
		}
	}
	p := &paketBilgi{Surum: dosyaMetni(filepath.Join(diz, "VERSION")), diz: diz}
	if !dosyaVar(filepath.Join(diz, "nas-panel")) || !surumBicim.MatchString(p.Surum) {
		return nil, errors.New("paket eksik")
	}
	return p, nil
}

// paketDene: hiçbir şeyi değiştirmeden paketin bu cihazda çalışacağını sınar.
func paketDene(p *paketBilgi) error {
	ctx, iptal := context.WithTimeout(context.Background(), 20*time.Second)
	defer iptal()
	out, err := exec.CommandContext(ctx, filepath.Join(p.diz, "nas-panel"), "surum").Output()
	if err != nil || strings.TrimSpace(string(out)) != p.Surum {
		return errors.New("paketteki panel bu cihazda çalışmadı")
	}
	return nil
}

// guncellemeTut: aynı anda tek yükleme/kurulum.
func guncellemeTut(w http.ResponseWriter) bool {
	guncelleme.Lock()
	defer guncelleme.Unlock()
	if guncelleme.mesgul {
		hata(w, 409, "başka bir güncelleme sürüyor")
		return false
	}
	guncelleme.mesgul = true
	return true
}

func guncellemeDurum(w http.ResponseWriter, r *http.Request) {
	guncelleme.Lock()
	defer guncelleme.Unlock()
	jsonYaz(w, 200, map[string]any{"sistem": dosyaMetni("/etc/nas-hafif-surum"), "panel": panelSurum,
		"hazir": guncelleme.hazir, "asama": guncelleme.asama, "hata": guncelleme.hata, "basla": panelBasla.Unix()})
}

func guncellemeYukle(w http.ResponseWriter, r *http.Request) {
	if !guncellemeTut(w) {
		return
	}
	var p *paketBilgi
	defer func() { guncelleme.Lock(); guncelleme.mesgul, guncelleme.hazir = false, p; guncelleme.Unlock() }()
	if !bagliMi(veri) {
		hata(w, 503, "veri diski bağlı değil")
		return
	}
	eski, _ := filepath.Glob(filepath.Join(guncellemeDiz(), "web-*")) // yalnız bu ekranın önceki yüklemeleri
	for _, d := range eski {
		os.RemoveAll(d)
	}
	diz := filepath.Join(guncellemeDiz(), "web-"+rastgele())
	if err := os.MkdirAll(diz, 0o700); err != nil {
		hata(w, 500, err.Error())
		return
	}
	y, err := paketAl(http.MaxBytesReader(w, r.Body, paketSinir), diz)
	if err == nil {
		err = paketDene(y)
	}
	if err != nil {
		os.RemoveAll(diz)
		hata(w, 400, err.Error())
		return
	}
	p = y
	guncelleme.Lock()
	guncelleme.asama, guncelleme.hata = "", ""
	guncelleme.Unlock()
	jsonYaz(w, 200, p)
}

func panelKur(p *paketBilgi) error {
	hedef := filepath.Join(ayarDiz, "yama", "nas-panel")
	if err := os.MkdirAll(filepath.Dir(hedef), 0o755); err != nil {
		return err
	}
	if dosyaVar(hedef) { // guncelle.sh --geri-al bunu kullanır
		if err := os.Rename(hedef, hedef+".onceki"); err != nil {
			return err
		}
	}
	if err := os.Rename(filepath.Join(p.diz, "nas-panel"), hedef); err != nil { // aynı disk: atomik
		return err
	}
	if err := os.Remove(hedef + ".bozuk"); err != nil && !os.IsNotExist(err) {
		return err
	}
	syscall.Sync()
	return nil
}

func guncellemeKur(w http.ResponseWriter, r *http.Request) {
	if !guncellemeTut(w) {
		return
	}
	birak := func(asama, h string) {
		guncelleme.Lock()
		guncelleme.mesgul, guncelleme.asama, guncelleme.hata = false, asama, h
		guncelleme.Unlock()
	}
	guncelleme.Lock()
	p := guncelleme.hazir
	guncelleme.Unlock()
	if p == nil {
		birak("", "")
		hata(w, 400, "önce paketi yükle")
		return
	}
	guncelleme.Lock()
	guncelleme.hazir, guncelleme.asama, guncelleme.hata = nil, "kuruluyor", ""
	guncelleme.Unlock()
	jsonYaz(w, 202, map[string]bool{"ok": true})
	go func() {
		if err := panelKur(p); err != nil {
			birak("", err.Error())
			return
		}
		os.RemoveAll(p.diz)
		guncelleme.Lock()
		guncelleme.asama = "yeniden" // mesgul açık kalır: yeniden başlamadan ikinci kurulum yok
		guncelleme.Unlock()
		log.Printf("güncelleme kuruldu: %s", p.Surum)
		time.Sleep(2 * time.Second)
		// init bekçisi 10 sn'den kısa yaşayan yamayı bozuk sayar
		time.Sleep(time.Until(panelBasla.Add(12 * time.Second)))
		os.Exit(0)
	}()
}
