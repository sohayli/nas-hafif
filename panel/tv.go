package main

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/draw"
	"image/png"
	"io"
	"io/fs"
	"log"
	"log/slog"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/anacrolix/dms/dlna/dms"
)

// TV akışı: DLNA medya sunucusu (akıllı TV'lerin "Medya/USB/Ağ" kaynağında "nas-hafif" görünür).
// Dönüştürme yok (işlemci = ısı): dosya olduğu gibi akar; TV'nin oynatamadığı biçim oynamaz.
type tvAyar struct {
	Acik   bool   `json:"acik"`
	Klasor string `json:"klasor"`
}

var (
	tvMu   sync.Mutex
	tvA    = tvAyar{Klasor: "/Depo"}
	tvSrv  *dms.Server
	tvHata string
)

// tvFS: TV'ye açılan dosya ağacı, yedek klasörleri çıkarılmış.
type tvFS struct{ fs.FS }

var tvGizli = []string{"mac-arsiv", "VPS-yedek", "GoogleDrive"}

func tvGizliMi(ad string) bool {
	return slices.ContainsFunc(strings.Split(ad, "/"), func(p string) bool { return slices.Contains(tvGizli, p) })
}

func (f tvFS) Open(ad string) (fs.File, error) {
	if tvGizliMi(ad) {
		return nil, &fs.PathError{Op: "open", Path: ad, Err: fs.ErrNotExist}
	}
	return f.FS.Open(ad)
}

func (f tvFS) ReadDir(ad string) ([]fs.DirEntry, error) {
	if tvGizliMi(ad) {
		return nil, &fs.PathError{Op: "readdir", Path: ad, Err: fs.ErrNotExist}
	}
	g, err := fs.ReadDir(f.FS, ad)
	return slices.DeleteFunc(g, func(e fs.DirEntry) bool { return tvGizliMi(e.Name()) }), err
}

func tvDosya() string { return filepath.Join(ayarDiz, "tv.json") }

func tvAcilis() {
	if b, err := os.ReadFile(tvDosya()); err == nil {
		var a tvAyar
		if json.Unmarshal(b, &a) == nil {
			tvMu.Lock()
			tvUygula(a)
			tvMu.Unlock()
		}
	}
}

// tvUygula: tvMu tutulurken çağrılır.
func tvUygula(a tvAyar) error {
	if tvSrv != nil {
		tvSrv.Close()
		tvSrv = nil
	}
	tvA, tvHata = a, ""
	if !a.Acik {
		return nil
	}
	kok, err := cozumle(a.Klasor)
	if err == nil {
		var b os.FileInfo
		if b, err = os.Stat(kok); err == nil && !b.IsDir() {
			err = errYol
		}
	}
	if err != nil {
		tvHata = "klasör bulunamadı"
		return err
	}
	ln, err := net.Listen("tcp", ":8200")
	if err != nil {
		tvHata = err.Error()
		return err
	}
	s := &dms.Server{
		HTTPConn: ln, FriendlyName: "nas-hafif", RootObjectPath: kok,
		NoTranscode: true, NoProbe: true, IgnoreHidden: true, IgnoreUnreadable: true,
		// Yedek klasörleri TV'ye hiç görünmez: TV bütün ağacı tarayıp diski uyanık tutuyordu.
		// dms IgnorePaths kullanılmaz: v1.8 yolu başında "/" olmadan verdiği için kök klasörde eşleşmiyor.
		FS:             tvFS{os.DirFS(kok)},
		NotifyInterval: 30 * time.Minute,
		Logger:         slog.New(slog.NewTextHandler(io.Discard, nil)),
		AllowedIpNets:  yerelAglar(), // boş liste = dms herkesi reddeder (15.11 TV "bağlantı kesildi")
		Icons:          simge(),      // boşsa TV önizleme isteyince dms panikler (ffmpegthumbnailer yok → Icons[0])
	}
	if ifc, err := net.InterfaceByName(ortam("NAS_IFACE", "eth0")); err == nil {
		s.Interfaces = []net.Interface{*ifc}
	}
	if err := s.Init(); err != nil {
		ln.Close()
		tvHata = err.Error()
		return err
	}
	go func() {
		if err := s.Run(); err != nil {
			log.Print("dlna: ", err)
		}
	}()
	tvSrv = s
	return nil
}

func ayarTV(w http.ResponseWriter, r *http.Request) {
	var a tvAyar
	if jsonOku(r, &a) != nil {
		hata(w, 400, "istek")
		return
	}
	if a.Klasor == "" {
		a.Klasor = "/Depo"
	}
	tvMu.Lock()
	err := tvUygula(a)
	tvMu.Unlock()
	if err != nil {
		hata(w, 400, "TV akışı açılamadı: "+tvHata)
		return
	}
	b, _ := json.Marshal(a)
	atomikYaz(tvDosya(), b, 0o644)
	jsonYaz(w, 200, map[string]bool{"ok": true})
}

// yerelAglar: DLNA klasör listesine yalnız ev ağı (özel adresler) erişir.
func yerelAglar() (n []*net.IPNet) {
	for _, c := range []string{"10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16", "127.0.0.0/8", "fc00::/7", "fe80::/10", "::1/128"} {
		_, a, _ := net.ParseCIDR(c)
		n = append(n, a)
	}
	return
}

// simge: aygıt simgesi + önizleme yerine geçen düz koyu kare (ffmpegthumbnailer yok: işlemci = ısı).
func simge() []dms.Icon {
	r := image.NewRGBA(image.Rect(0, 0, 120, 120))
	draw.Draw(r, r.Bounds(), &image.Uniform{color.RGBA{24, 24, 27, 255}}, image.Point{}, draw.Src)
	var b bytes.Buffer
	png.Encode(&b, r)
	return []dms.Icon{{Width: 120, Height: 120, Depth: 24, Mimetype: "image/png", Bytes: b.Bytes()}}
}
