package main

import (
	"embed"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
)

// Sistem betikleri panelin içinde taşınır: kök dosya sistemi RAM'de olduğundan her açılışta yeniden konur.
// Böylece bellek/ısı düzeltmesi çekirdek imajına ve açılış bölümüne dokunmadan güncellenir.
//
//go:embed ek
var ekFS embed.FS

var (
	sbin    = ortam("NAS_SBIN", "/usr/sbin")
	crontab = ortam("NAS_CRONTAB", "/etc/crontabs/root")
)

// ekYaz: gömülü betiği sbin'e koyar; zaten aynıysa dokunmaz.
func ekYaz(ad string) (degisti bool, err error) {
	b, err := ekFS.ReadFile("ek/" + ad)
	if err != nil {
		return false, err
	}
	hedef := filepath.Join(sbin, ad)
	if e, err := os.ReadFile(hedef); err == nil && string(e) == string(b) {
		return false, nil
	}
	return true, atomikYaz(hedef, b, 0o755)
}

func ekUygula() {
	isiDegisti := false
	for _, ad := range []string{"nas-bellek", "nas-saglik", "isi-bekci"} {
		d, err := ekYaz(ad)
		if err != nil {
			log.Printf("%s konamadı: %v", ad, err)
			return
		}
		isiDegisti = isiDegisti || (d && ad == "isi-bekci")
	}
	if out, err := exec.Command(filepath.Join(sbin, "nas-bellek"), "uygula").CombinedOutput(); err != nil {
		log.Printf("nas-bellek: %s", out)
	}
	if isiDegisti {
		exec.Command("killall", "isi-bekci").Run()
	}
	if exec.Command("pidof", "isi-bekci").Run() != nil {
		// Çıktı /dev/null: panelin logger borusunu tutarsa init panelin kapandığını göremez.
		c := exec.Command(filepath.Join(sbin, "isi-bekci"))
		c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
		if err := c.Start(); err != nil {
			log.Print("isi-bekci: ", err)
		} else {
			go c.Wait()
		}
	}
	zamanlayici()
}

// zamanlayici: eski imajın init'i crond'u başlatmıyor ve crontab RAM'de; her açılışta veri diskindeki işler eklenir.
func zamanlayici() {
	if err := crontabTamamla(); err != nil {
		log.Print("crontab: ", err)
		return
	}
	if exec.Command("pidof", "crond").Run() != nil {
		if err := exec.Command("crond").Run(); err != nil { // kendini arka plana alır
			log.Print("crond: ", err)
		}
	}
}

func crontabTamamla() error {
	b, err := os.ReadFile(crontab)
	if err != nil && !os.IsNotExist(err) {
		return err
	}
	s := strings.TrimRight(string(b), "\n") + "\n"
	ekle := "15 9 * * * /usr/sbin/nas-saglik\n"
	for _, ad := range []string{"drive-yedek", "vps-yedek"} {
		if d := filepath.Join(ayarDiz, ad); !dosyaVar(filepath.Join(d, "dur")) {
			if c, err := os.ReadFile(filepath.Join(d, "crontab")); err == nil {
				ekle += string(c)
			}
		}
	}
	yeni := s
	for _, l := range strings.Split(ekle, "\n") {
		if l = strings.TrimSpace(l); l != "" && !strings.Contains(yeni, l+"\n") {
			yeni += l + "\n"
		}
	}
	if yeni == s {
		return nil
	}
	if err := atomikYaz(crontab, []byte(yeni), 0o600); err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(filepath.Dir(crontab), "cron.update"), []byte("root\n"), 0o600)
}
