package main

import (
	"io/fs"
	"testing"
	"testing/fstest"
)

func TestTVYedekleriGormez(t *testing.T) {
	f := tvFS{fstest.MapFS{"Filmler/a.mp4": {}, "mac-arsiv/x/b.mp4": {}, "VPS-yedek/c.mp4": {}, "GoogleDrive/d.mp4": {}}}
	g, err := fs.ReadDir(f, ".")
	if err != nil || len(g) != 1 || g[0].Name() != "Filmler" {
		t.Fatalf("kök listesi: %v %v", g, err)
	}
	if _, err := fs.Stat(f, "Filmler/a.mp4"); err != nil {
		t.Fatal(err)
	}
	for _, y := range []string{"mac-arsiv", "mac-arsiv/x/b.mp4", "VPS-yedek/c.mp4"} {
		if _, err := fs.Stat(f, y); err == nil {
			t.Fatalf("%s TV'ye açık", y)
		}
	}
}
