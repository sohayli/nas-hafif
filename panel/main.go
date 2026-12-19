// nas-panel: nas-hafif'in tek web süreci — arayüz (gömülü shadcn derlemesi), ayar API'si, dosya yöneticisi,
// TV akışı (DLNA) ve ağda görünme (mDNS: nas-hafif.local, Finder, Time Machine).
// Isı ilkesi: boşta diske dokunmaz; durum RAM'deki /run dosyalarından ve /proc'tan okunur.
package main

import (
	"embed"
	"encoding/json"
	"fmt"
	"io/fs"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"time"
)

var (
	veri     = ortam("NAS_VERI", "/data")
	ayarDiz  = filepath.Join(veri, ".nas-hafif")
	adres    = ortam("NAS_ADRES", ":80")
	nasAyar  = ortam("NAS_AYAR", "nas-ayar") // sistem ayarları (Samba, disk uykusu, açılış bayrağı) kabuk betiğinde
)

//go:embed all:web/dist
var webFS embed.FS

func ortam(k, v string) string {
	if s := os.Getenv(k); s != "" {
		return s
	}
	return v
}

func main() {
	log.SetFlags(0)
	kullaniciOku()
	if len(os.Args) > 1 {
		switch os.Args[1] {
		case "parola": // stdin: iki satır (Mac `nas parola` → ssh nas-ayar parola → buraya)
			parolaStdin()
			return
		case "surum": // güncelleme ekranı yeni paneli kurmadan önce bununla sınar
			fmt.Println(panelSurum)
			return
		case "varsayilan":
			if err := parolaAyarla(varsayilanParola, true); err != nil {
				log.Fatal(err)
			}
			return
		}
	}
	if _, err := os.Stat(parolaDosya()); os.IsNotExist(err) {
		if err := parolaAyarla(varsayilanParola, true); err != nil {
			log.Print("varsayılan parola: ", err)
		}
	}
	go ekUygula()
	tvAcilis()
	go mdnsBekci()
	go olcer()
	go planBekci()

	api := http.NewServeMux()
	api.HandleFunc("GET /api/durum", durum)
	api.HandleFunc("GET /api/gecmis", gecmisAl)
	api.HandleFunc("POST /api/tm", ayarTM)
	api.HandleFunc("POST /api/uyku", ayarUyku)
	api.HandleFunc("POST /api/kalici", ayarKalici)
	api.HandleFunc("POST /api/tv", ayarTV)
	api.HandleFunc("POST /api/parola", ayarParola)
	api.HandleFunc("POST /api/guc", guc)
	api.HandleFunc("POST /api/saat", ayarSaat)
	api.HandleFunc("GET /api/guc-plan", planAl)
	api.HandleFunc("POST /api/guc-plan", planKaydet)
	api.HandleFunc("GET /api/guncelleme", guncellemeDurum)
	api.HandleFunc("POST /api/guncelleme/yukle", guncellemeYukle)
	api.HandleFunc("POST /api/guncelleme/kur", guncellemeKur)
	api.HandleFunc("GET /api/foto", fotoDurum)
	api.HandleFunc("POST /api/foto", fotoBaslat)
	api.HandleFunc("GET /api/dosya/liste", dosyaListe)
	api.HandleFunc("GET /api/dosya/indir", dosyaIndir)
	api.HandleFunc("POST /api/dosya/yukle", dosyaYukle)
	api.HandleFunc("POST /api/dosya/klasor", dosyaKlasor)
	api.HandleFunc("POST /api/dosya/ad", dosyaAd)
	api.HandleFunc("POST /api/dosya/sil", dosyaSil)
	api.HandleFunc("GET /api/cop", copListe)
	api.HandleFunc("POST /api/cop/geri", copGeri)
	api.HandleFunc("POST /api/cop/bosalt", copBosalt)

	dist, _ := fs.Sub(webFS, "web/dist")
	mux := http.NewServeMux()
	mux.HandleFunc("POST /api/giris", giris)
	mux.HandleFunc("POST /api/cikis", cikis)
	mux.Handle("/api/", korumali(api))
	mux.Handle("/", statik(http.FileServerFS(dist)))

	srv := &http.Server{Addr: adres, Handler: mux, ReadHeaderTimeout: 10 * time.Second}
	log.Printf("nas-panel %s dinliyor", adres)
	log.Fatal(srv.ListenAndServe())
}

// statik: index.html önbelleğe alınmaz (eski sekme sorunu, 15.11); varlık dosyaları adında sürüm taşır, uzun önbellek.
func statik(h http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if len(r.URL.Path) > 8 && r.URL.Path[:8] == "/assets/" {
			w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
		} else {
			w.Header().Set("Cache-Control", "no-cache")
		}
		h.ServeHTTP(w, r)
	})
}

func jsonYaz(w http.ResponseWriter, kod int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(kod)
	json.NewEncoder(w).Encode(v)
}

func hata(w http.ResponseWriter, kod int, mesaj string) { jsonYaz(w, kod, map[string]string{"hata": mesaj}) }

func jsonOku(r *http.Request, v any) error {
	return json.NewDecoder(http.MaxBytesReader(nil, r.Body, 1<<16)).Decode(v)
}

// atomikYaz: yarım dosya kalmasın (elektrik kesilirse eski hali durur).
func atomikYaz(yol string, b []byte, izin os.FileMode) error {
	gec := yol + ".yeni"
	if err := os.WriteFile(gec, b, izin); err != nil {
		return err
	}
	if f, err := os.Open(gec); err == nil {
		f.Sync()
		f.Close()
	}
	return os.Rename(gec, yol)
}
