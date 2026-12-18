package main

import (
	"bufio"
	"net/http"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

// anahtarDeger: /run/ayar ve /proc/meminfo gibi "ANAHTAR=değer" / "Anahtar: değer kB" dosyaları.
func anahtarDeger(yol, ayrac string) map[string]string {
	m := map[string]string{}
	f, err := os.Open(yol)
	if err != nil {
		return m
	}
	defer f.Close()
	s := bufio.NewScanner(f)
	for s.Scan() {
		if k, v, ok := strings.Cut(s.Text(), ayrac); ok {
			m[strings.TrimSpace(k)] = strings.TrimSpace(strings.TrimSuffix(strings.TrimSpace(v), " kB"))
		}
	}
	return m
}

func sayi(s string) int64 { n, _ := strconv.ParseInt(strings.TrimSpace(s), 10, 64); return n }

func dosyaMetni(yol string) string { b, _ := os.ReadFile(yol); return strings.TrimSpace(string(b)) }

func diskDurumu() string { // CHECK POWER MODE: diski uyandırmaz
	out, _ := exec.Command("hdparm", "-C", "/dev/sda").Output()
	for _, l := range strings.Split(string(out), "\n") {
		if strings.Contains(l, "state") {
			f := strings.Fields(l)
			return f[len(f)-1]
		}
	}
	return "?"
}

func durum(w http.ResponseWriter, r *http.Request) {
	a := anahtarDeger("/run/ayar", "=")
	isi := map[string]string{}
	for _, p := range strings.Fields(dosyaMetni("/run/isi")) { // islemci=71C disk=46C hiz=tam
		if k, v, ok := strings.Cut(p, "="); ok {
			isi[k] = strings.TrimSuffix(v, "C")
		}
	}
	mem := anahtarDeger("/proc/meminfo", ":")
	var st syscall.Statfs_t
	veriVar := syscall.Statfs(veri, &st) == nil && bagliMi(veri)
	var toplam, bos uint64
	if veriVar {
		toplam, bos = st.Blocks*uint64(st.Bsize), st.Bavail*uint64(st.Bsize)
	}
	gecmis.Lock()
	var son ornek
	if n := len(gecmis.l); n > 0 {
		son = gecmis.l[n-1]
	}
	gecmis.Unlock()
	tvMu.Lock()
	tvD := map[string]any{"acik": tvA.Acik, "klasor": tvA.Klasor, "hata": tvHata}
	tvMu.Unlock()
	jsonYaz(w, 200, map[string]any{
		"surum":      dosyaMetni("/etc/nas-hafif-surum"),
		"cekirdek":   dosyaMetni("/proc/sys/kernel/osrelease"),
		"acik_sn":    sayi(strings.SplitN(dosyaMetni("/proc/uptime")+".", ".", 2)[0]),
		"ram_mb":     (sayi(mem["MemTotal"]) - sayi(mem["MemAvailable"])) / 1024,
		"ram_toplam": sayi(mem["MemTotal"]) / 1024,
		"islemci":    sayi(dosyaMetni("/sys/class/thermal/thermal_zone0/temp")) / 1000,
		"disk_isi":   sayi(isi["disk"]),
		"hiz":        isi["hiz"],
		"disk":       diskDurumu(),
		"veri":       veriVar,
		"toplam":     toplam,
		"bos":        bos,
		"tm":         a["TM"] == "1",
		"tm_kota":    sayi(a["TM_KOTA"]),
		"uyku_dk":    sayi(a["UYKU_DK"]),
		"kalici":     a["KALICI"] == "1",
		"varsayilan": dosyaVar(varsayilanDosya()),
		"tv":         tvD,
		"adres":      ipAdresleri(),
		"saat":       time.Now().Unix(),
		"kullanici":  kullanici,
		"ag_tx":      son.Gonder,
		"ag_rx":      son.Al,
		"cpu":        son.Mesgul,
	})
}

func dosyaVar(y string) bool { _, err := os.Stat(y); return err == nil }

func bagliMi(yol string) bool {
	for _, l := range strings.Split(dosyaMetni("/proc/mounts"), "\n") {
		if f := strings.Fields(l); len(f) > 1 && f[1] == yol {
			return true
		}
	}
	return os.Getenv("NAS_TEST") != "" // test kabında /data bağlama noktası değil
}

// nasAyarCalis: sistem ayarını kabuk betiğine bırak (init ile aynı kod yolu).
func nasAyarCalis(w http.ResponseWriter, args ...string) bool {
	if out, err := exec.Command(nasAyar, args...).CombinedOutput(); err != nil {
		hata(w, 400, "geçersiz değer "+strings.TrimSpace(string(out)))
		return false
	}
	return true
}

func ayarTM(w http.ResponseWriter, r *http.Request) {
	var g struct {
		Acik bool
		Kota int
	}
	if jsonOku(r, &g) != nil || g.Kota < 50 || g.Kota > 100000 {
		hata(w, 400, "kota en az 50 GB")
		return
	}
	if nasAyarCalis(w, "tm", map[bool]string{true: "1", false: "0"}[g.Acik], strconv.Itoa(g.Kota)) {
		mdnsYenile()
		jsonYaz(w, 200, map[string]bool{"ok": true})
	}
}

func ayarUyku(w http.ResponseWriter, r *http.Request) {
	var g struct{ Dk int }
	if jsonOku(r, &g) != nil || g.Dk < 0 || g.Dk > 300 {
		hata(w, 400, "süre 0–300 dk")
		return
	}
	if nasAyarCalis(w, "uyku", strconv.Itoa(g.Dk)) {
		jsonYaz(w, 200, map[string]bool{"ok": true})
	}
}

func ayarKalici(w http.ResponseWriter, r *http.Request) {
	var g struct{ Acik bool }
	if jsonOku(r, &g) != nil {
		hata(w, 400, "istek")
		return
	}
	defer planUnut()
	if nasAyarCalis(w, "kalici", map[bool]string{true: "1", false: "0"}[g.Acik]) {
		jsonYaz(w, 200, map[string]bool{"ok": true})
	}
}

func guc(w http.ResponseWriter, r *http.Request) {
	var g struct{ Islem string }
	jsonOku(r, &g)
	sinyal := map[string]syscall.Signal{"yeniden": syscall.SIGTERM, "kapat": syscall.SIGUSR2}[g.Islem]
	if sinyal == 0 {
		hata(w, 400, "işlem")
		return
	}
	jsonYaz(w, 200, map[string]bool{"ok": true})
	go func() { time.Sleep(time.Second); syscall.Kill(1, sinyal) }() // init (PID 1) temiz kapatır: Samba durur, /data ayrılır
}

// Canlı ölçüm: 10 sn'de bir yalnız /proc ve /sys okunur (diske dokunmaz). Son 30 dk RAM'de; panel grafiği bundan.
type ornek struct {
	T      int64   `json:"t"`
	Isl    int64   `json:"c"`
	Disk   int64   `json:"d"`
	Gonder float64 `json:"tx"` // Mbit/sn
	Al     float64 `json:"rx"`
	Mesgul float64 `json:"cpu"` // %
}

var gecmis struct {
	sync.Mutex
	l []ornek
}

func agBayt() (rx, tx uint64) {
	for _, l := range strings.Split(dosyaMetni("/proc/net/dev"), "\n") {
		if ad, v, ok := strings.Cut(strings.TrimSpace(l), ":"); ok && ad == ortam("NAS_IFACE", "eth0") {
			if f := strings.Fields(v); len(f) > 8 {
				return uint64(sayi(f[0])), uint64(sayi(f[8]))
			}
		}
	}
	return
}

func islemciSayac() (bos, top uint64) {
	f := strings.Fields(strings.SplitN(dosyaMetni("/proc/stat"), "\n", 2)[0])
	for i, x := range f[1:] {
		n := uint64(sayi(x))
		top += n
		if i == 3 || i == 4 { // idle + iowait
			bos += n
		}
	}
	return
}

func olcer() {
	rx0, tx0 := agBayt()
	bos0, top0 := islemciSayac()
	t0 := time.Now()
	for range time.Tick(10 * time.Second) {
		rx, tx := agBayt()
		bos, top := islemciSayac()
		sn := time.Since(t0).Seconds()
		isi := map[string]string{}
		for _, p := range strings.Fields(dosyaMetni("/run/isi")) {
			if k, v, ok := strings.Cut(p, "="); ok {
				isi[k] = strings.TrimSuffix(v, "C")
			}
		}
		o := ornek{T: time.Now().Unix(), Isl: sayi(dosyaMetni("/sys/class/thermal/thermal_zone0/temp")) / 1000, Disk: sayi(isi["disk"]),
			Gonder: float64(tx-tx0) * 8 / sn / 1e6, Al: float64(rx-rx0) * 8 / sn / 1e6}
		if top > top0 {
			o.Mesgul = 100 - 100*float64(bos-bos0)/float64(top-top0)
		}
		gecmis.Lock()
		gecmis.l = append(gecmis.l, o)
		if len(gecmis.l) > 180 {
			gecmis.l = gecmis.l[len(gecmis.l)-180:]
		}
		gecmis.Unlock()
		rx0, tx0, bos0, top0, t0 = rx, tx, bos, top, time.Now()
	}
}

func gecmisAl(w http.ResponseWriter, r *http.Request) {
	gecmis.Lock()
	l := append([]ornek{}, gecmis.l...)
	gecmis.Unlock()
	jsonYaz(w, 200, l)
}

// ayarSaat: NAS saatini tarayıcının saatine eşitler (doğrudan kabloda internet/NTP yok). Saat çipine de yazar.
func ayarSaat(w http.ResponseWriter, r *http.Request) {
	var g struct{ Unix int64 }
	if jsonOku(r, &g) != nil || g.Unix < 1700000000 {
		hata(w, 400, "saat")
		return
	}
	if err := syscall.Settimeofday(func() *syscall.Timeval { t := syscall.NsecToTimeval(g.Unix * 1e9); return &t }()); err != nil {
		hata(w, 500, err.Error())
		return
	}
	exec.Command("hwclock", "-w", "-u").Run()
	jsonYaz(w, 200, map[string]bool{"ok": true})
}
