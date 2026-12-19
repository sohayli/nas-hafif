package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestEkYaz(t *testing.T) {
	eski := sbin
	defer func() { sbin = eski }()
	sbin = t.TempDir()
	for _, ad := range []string{"nas-bellek", "nas-saglik", "isi-bekci"} {
		os.WriteFile(filepath.Join(sbin, ad), []byte("eski"), 0o755)
		if d, err := ekYaz(ad); err != nil || !d {
			t.Fatal(ad, d, err)
		}
		b, _ := os.ReadFile(filepath.Join(sbin, ad))
		i, _ := os.Stat(filepath.Join(sbin, ad))
		if !strings.HasPrefix(string(b), "#!/bin/sh") || i.Mode().Perm() != 0o755 {
			t.Fatal(ad, "bozuk yazıldı", i.Mode())
		}
		if d, _ := ekYaz(ad); d {
			t.Fatal(ad, "aynı betik yeniden yazıldı")
		}
	}
}

func TestCrontab(t *testing.T) {
	c, a := crontab, ayarDiz
	defer func() { crontab, ayarDiz = c, a }()
	ayarDiz = t.TempDir()
	crontab = filepath.Join(t.TempDir(), "root")
	yaz := func(yol, m string) { os.MkdirAll(filepath.Dir(yol), 0o755); os.WriteFile(yol, []byte(m), 0o600) }
	yaz(crontab, "0 2 * * * run-parts /etc/periodic/daily\n")
	yaz(filepath.Join(ayarDiz, "drive-yedek", "crontab"), "0 9 * * * /bin/sh /d/yedek.sh\n")
	yaz(filepath.Join(ayarDiz, "vps-yedek", "crontab"), "30 0 * * * /bin/sh /v/cek.sh\n")
	yaz(filepath.Join(ayarDiz, "vps-yedek", "dur"), "")
	for i := 0; i < 2; i++ { // ikinci çağrı satır çoğaltmaz
		if err := crontabTamamla(); err != nil {
			t.Fatal(err)
		}
	}
	b, _ := os.ReadFile(crontab)
	if s := string(b); strings.Count(s, "\n") != 3 || !strings.Contains(s, "daily") || !strings.Contains(s, "nas-saglik") || !strings.Contains(s, "yedek.sh") {
		t.Fatalf("%q", s)
	}
}
