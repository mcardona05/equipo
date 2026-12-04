#!/bin/zsh
# Transcribe una nota de voz de Discord (.ogg u otro audio) a texto en español.
# Uso: transcribir.sh /ruta/al/audio.ogg
set -e
in="$1"; tmp=$(mktemp -t voz).wav
/opt/homebrew/bin/ffmpeg -loglevel error -y -i "$in" -ar 16000 -ac 1 "$tmp"
/opt/homebrew/bin/whisper-cli -m ~/.whisper-models/ggml-small.bin -l es -nt -np -f "$tmp" 2>/dev/null
rm -f "$tmp"
