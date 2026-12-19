#!/bin/sh
set -eu
KOK=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
# dash kaynak dosyaya arguman iletmez; positional parametreyi once ayarla.
set -- --test-library
. "$KOK/../panel/ek/isi-bekci"
kontrol() { [ "$KADEME" -eq "$1" ] || { echo "HATA: $2 kademe=$KADEME beklenen=$1"; exit 1; }; }
olc() { simdi=$1; c=$2; d=$3; adim; }
olc 0 70 55; kontrol 1 '55 derece kisma'
olc 30 70 58; kontrol 2 '58 derece kisma'
olc 60 70 54; olc 179 70 54; kontrol 2 '120 sn dolmadi'
olc 180 70 54; kontrol 1 '240 -> 500'
olc 210 70 51; olc 300 70 52; olc 330 70 51; olc 449 70 51; kontrol 1 'dalgalanma sureyi sifirlar'
olc 450 70 51; kontrol 0 'tam hiza donus'
olc 480 100 40; kontrol 2 'CPU aninda kisar'
olc 510 94 -1; olc 660 94 -1; kontrol 2 'uyku soguma sayilmaz'
olc 690 -1 40; olc 840 -1 40; kontrol 2 'bozuk CPU sensoru'
olc 870 94 40; olc 990 95 40; kontrol 2 '95 CPU yeterince soguk degil'
olc 1020 94 40; olc 1140 94 40; kontrol 1 'CPU sogudu'
olc 1170 94 40; olc 1290 94 40; kontrol 0 'kademeli tam hiz'
olc 1320 105 40; [ "$ASIRI" -eq 1 ]
olc 1350 104 40; [ "$ASIRI" -eq 0 ]
olc 1380 70 68; olc 1410 70 68; olc 1440 70 68; [ "$ASIRI" -eq 3 ]
olc 1470 70 -1; [ "$ASIRI" -eq 0 ]
echo 'OK: esikler, 120 sn, titresim, uyku, bozuk sensor, CPU, asiri isi'
