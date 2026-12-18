#!/bin/sh
# Derleme bitince (out/uImage) ya da kuyruk işi hata verince çıkar.
until [ -f "$HOME/calisma/nas/sistem/out/uImage" ] || python3 "$HOME/hayli-devir/motor/agir.py" durum 2>/dev/null | grep -E "#175[89].*nas-hafif" | grep -q hata; do sleep 30; done
python3 "$HOME/hayli-devir/motor/agir.py" durum | grep nas-hafif | tail -1; ls -la "$HOME/calisma/nas/sistem/out" 2>/dev/null
