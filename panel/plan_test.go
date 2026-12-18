package main

import (
	"testing"
	"time"
)

func TestPlan(t *testing.T) {
	z := time.FixedZone("tr", 180*60)
	at := func(s string) time.Time { v, _ := time.ParseInLocation("2006-01-02 15:04:05", s, z); return v }
	// gece yarısını aşan uyanma: 23:30 kapan → ertesi gün 07:30
	if g := sonraki(at("2026-11-15 23:30:10"), "07:30", 180); !g.Equal(at("2026-11-16 07:30:00")) {
		t.Fatal("uyanma", g)
	}
	p := gucPlan{Acik: true, Kapan: "23:30", Uyan: "07:30", Ofset: 180}
	for s, beklenen := range map[string]bool{"2026-11-15 23:29:50": false, "2026-11-15 23:30:00": true, "2026-11-15 23:30:40": true, "2026-11-15 23:31:30": false} {
		if kapanmaVakti(p, at(s)) != beklenen {
			t.Fatal("kapanma vakti", s)
		}
	}
	if p.Acik = false; kapanmaVakti(p, at("2026-11-15 23:30:00")) {
		t.Fatal("kapalı plan tetikledi")
	}
}
