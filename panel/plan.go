package main

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

// Zamanlanmış kapanma/açılma (15.11). Bu kartta gücü tam kesen kapanma (gpio-poweroff) saat alarmıyla geri AÇILMIYOR
// (denendi 19:08). Seagate de gücü kesmiyordu (çekirdeğinde soft_poweroff). Bu yüzden "uyku": init servisleri durdurur,
// /data'yı ayırır, diski durdurur; uyanma saatinde ya da güç düğmesine basınca yeniden başlar (init.v1 uyu()).
type gucPlan struct {
	Acik  bool   `json:"acik"`
	Kapan string `json:"kapan"` // yerel "23:30"
	Uyan  string `json:"uyan"`  // yerel "08:00"
	Ofset int    `json:"ofset"` // yerel − UTC, dakika (tarayıcıdan; Türkiye 180)
}

func planDosya() string { return filepath.Join(ayarDiz, "guc-plan.json") }

// planOku/kaliciMi bellekten döner: bekçi 30 sn'de bir soruyor ve her soruşta
// /data'yı okumak (492 MB RAM'de önbellek boşalınca) diski uykudan
// uyandırıyordu (19.11.2026). Dosya yalnız bu süreç yazınca değişir.
var (
	planMu     sync.Mutex
	planBellek *gucPlan
	kaliciBel  *bool
)

func planOku() gucPlan {
	planMu.Lock()
	defer planMu.Unlock()
	if planBellek == nil {
		p := gucPlan{Kapan: "01:00", Uyan: "08:00", Ofset: 180}
		if b, err := os.ReadFile(planDosya()); err == nil {
			json.Unmarshal(b, &p)
		}
		planBellek = &p
	}
	return *planBellek
}

// planUnut, ayar dosyaları değişince bellek kopyasını düşürür.
func planUnut() {
	planMu.Lock()
	planBellek, kaliciBel = nil, nil
	planMu.Unlock()
}

func dakika(s string) (int, bool) {
	var h, m int
	if n, _ := fmt.Sscanf(s, "%d:%d", &h, &m); n != 2 || h < 0 || h > 23 || m < 0 || m > 59 {
		return 0, false
	}
	return h*60 + m, true
}

// sonraki: t'den SONRA yerel "SS:DD" saatinin ilk geldiği an.
func sonraki(t time.Time, ssdd string, ofset int) time.Time {
	d, _ := dakika(ssdd)
	z := time.FixedZone("yerel", ofset*60)
	y := t.In(z)
	a := time.Date(y.Year(), y.Month(), y.Day(), d/60, d%60, 0, 0, z)
	if !a.After(t) {
		a = a.AddDate(0, 0, 1)
	}
	return a
}

func kaliciMi() bool {
	planMu.Lock()
	defer planMu.Unlock()
	if kaliciBel == nil {
		_, err := os.Stat(filepath.Join(ayarDiz, "kalici"))
		v := err == nil
		kaliciBel = &v
	}
	return *kaliciBel
}

// kapanmaVakti: kapanma anı son 1 dakika içinde geldiyse (30 sn'lik yoklama kaçırmaz).
func kapanmaVakti(p gucPlan, simdi time.Time) bool {
	return p.Acik && !sonraki(simdi.Add(-time.Minute), p.Kapan, p.Ofset).After(simdi)
}

func planBekci() {
	for range time.Tick(30 * time.Second) {
		p, simdi := planOku(), time.Now()
		acik, _ := strconv.Atoi(strings.SplitN(dosyaMetni("/proc/uptime")+".", ".", 2)[0])
		// saat eşitlenmeden, kalıcı açılış yokken (uyanınca Seagate açılırdı) ya da açılışın ilk 5 dakikasında uyutma
		if simdi.Year() < 2024 || !kaliciMi() || acik < 300 || !kapanmaVakti(p, simdi) {
			continue
		}
		uyan := sonraki(simdi, p.Uyan, p.Ofset)
		os.WriteFile("/run/uyan", []byte(strconv.FormatInt(uyan.Unix(), 10)), 0o644)
		log.Printf("zamanlanmış kapanma, uyanma %s", uyan.Format(time.RFC3339))
		syscall.Kill(1, syscall.SIGUSR1)
		return
	}
}

func planAl(w http.ResponseWriter, r *http.Request) {
	p, simdi := planOku(), time.Now()
	k := sonraki(simdi, p.Kapan, p.Ofset)
	jsonYaz(w, 200, map[string]any{"plan": p, "sonraki_kapan": k.Unix(), "sonraki_uyan": sonraki(k, p.Uyan, p.Ofset).Unix()})
}

func planKaydet(w http.ResponseWriter, r *http.Request) {
	var p gucPlan
	if jsonOku(r, &p) != nil {
		hata(w, 400, "istek")
		return
	}
	k, ok1 := dakika(p.Kapan)
	u, ok2 := dakika(p.Uyan)
	if !ok1 || !ok2 || k == u || p.Ofset < -720 || p.Ofset > 840 {
		hata(w, 400, "saatleri kontrol et")
		return
	}
	if p.Acik && !kaliciMi() {
		hata(w, 400, "önce Açılış kartında nas-hafif'i kalıcı yap (yoksa sabah Seagate açılır)")
		return
	}
	b, _ := json.Marshal(p)
	defer planUnut()
	if err := atomikYaz(planDosya(), b, 0o644); err != nil {
		hata(w, 500, err.Error())
		return
	}
	planAl(w, r)
}
