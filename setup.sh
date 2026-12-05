#!/usr/bin/env bash
# Arma y arranca tu equipo de IA (un jefe + 4 obreros) sobre OpenRig + Herdr, en un solo comando.
# Usa TU Claude Code / Codex ya logueados en esta máquina — nunca la cuenta de otra persona.
#
# Uso:
#   ./setup.sh --proyecto ~/mi-repo [--jefe Ronal] [--dueno "Tu Nombre"] [--discord] [--voz] [--sin-arrancar]
#
#   --proyecto     carpeta del proyecto donde trabaja el equipo (obligatorio)
#   --jefe         nombre del jefe (así le hablas por Discord). Default: Jefe
#   --dueno        tu nombre, para que el equipo sepa a quién reportar. Default: tu usuario
#   --discord      conecta el jefe a Discord (luego configuras TU bot, ver README)
#   --voz          instala whisper para que el jefe entienda notas de voz (~500 MB)
#   --sin-arrancar solo arma los archivos, no arranca el equipo
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT=""; JEFE="Jefe"; DUENO="$(id -un)"; DISCORD=0; VOZ=0; START=1
while [ $# -gt 0 ]; do
  case "$1" in
    --proyecto) PROJECT="$2"; shift 2;;
    --jefe) JEFE="$2"; shift 2;;
    --dueno) DUENO="$2"; shift 2;;
    --discord) DISCORD=1; shift;;
    --voz) VOZ=1; shift;;
    --sin-arrancar) START=0; shift;;
    -h|--help) sed -n 2,14p "$0"; exit 0;;
    *) echo "Opción desconocida: $1 (usa --help)"; exit 1;;
  esac
done
[ -n "$PROJECT" ] || { echo "Falta --proyecto /ruta/a/tu/repo (usa --help)"; exit 1; }
PROJECT="$(cd "$PROJECT" && pwd)"
ok(){ echo "  [ok] $*"; }; paso(){ echo; echo "== $*"; }

paso "1/7 Herramientas"
[ "$(uname)" = Darwin ] || { echo "Por ahora el setup es para macOS (Herdr + tmux + launchd)."; exit 1; }
command -v brew >/dev/null || { echo "Instala Homebrew primero: https://brew.sh"; exit 1; }
for f in herdr tmux; do command -v $f >/dev/null || brew install $f; ok $f; done
NODE22=/opt/homebrew/opt/node@22/bin
[ -x "$NODE22/node" ] || brew install node@22
ok "node 22 (OpenRig no soporta node 23)"
export PATH="$NODE22:$PATH"

paso "2/7 Tus agentes de IA"
HAS_CLAUDE=0; HAS_CODEX=0
command -v claude >/dev/null && { HAS_CLAUDE=1; ok "Claude Code"; } || echo "  [ ] Claude Code no encontrado (https://claude.com/claude-code)"
command -v codex  >/dev/null && { HAS_CODEX=1;  ok "Codex"; }       || echo "  [ ] Codex no encontrado (https://github.com/openai/codex)"
[ $HAS_CLAUDE -eq 1 ] || [ $HAS_CODEX -eq 1 ] || { echo "Necesitas Claude Code o Codex instalado y logueado."; exit 1; }
[ $DISCORD -eq 1 ] && [ $HAS_CLAUDE -eq 0 ] && { echo "Discord necesita que el jefe sea Claude Code."; exit 1; }

paso "3/7 OpenRig"
command -v rig >/dev/null || npm install -g @openrig/cli
PROV=$( { [ $HAS_CLAUDE -eq 1 ] && echo claude; [ $HAS_CODEX -eq 1 ] && echo codex; } | paste -sd, - )
rig setup --providers "$PROV" >/dev/null 2>&1 || rig setup --providers "$PROV"
ok "rig $(rig --version)"

paso "4/7 Armando el equipo"
# Jefe en Claude si lo tienes. Si tienes los dos, se mezclan: tester y reviewer usan otra familia de modelo
# que el worker (Codex escribe, Claude prueba y revisa; ops en Codex revisa lo que escriba un Claude).
if [ $HAS_CLAUDE -eq 1 ]; then JR=claude-code; else JR=codex; fi
if [ $HAS_CLAUDE -eq 1 ] && [ $HAS_CODEX -eq 1 ]; then WR=codex; TR=claude-code
elif [ $HAS_CODEX -eq 1 ]; then WR=codex; TR=codex; else WR=claude-code; TR=claude-code; fi
pol(){ [ "$1" = claude-code ] && echo "builtin:auto" || echo "builtin:yolo"; }   # auto: aprueba lo seguro solo
mdl(){ [ "$1" = claude-code ] && echo "        model: sonnet"; true; }
member(){ # id runtime
  echo "      - id: $1"
  echo "        agent_ref: \"local:agents/$1\""
  echo "        runtime: $2"
  mdl "$2"
  echo "        effort: medium"
  echo "        permission_policy: $(pol "$2")"
  echo "        profile: default"
  echo "        cwd: $PROJECT"
}
{
  echo 'version: "0.2"'
  echo 'name: equipo'
  echo 'summary: >'
  echo "  El equipo de $DUENO: $JEFE (jefe) reparte el trabajo a cuatro obreros y revisa antes de avisar."
  echo 'pods:'
  echo '  - id: lead'
  echo '    label: Jefe'
  echo '    members:'
  member jefe "$JR"
  if [ "$JR" = claude-code ]; then   # el jefe reparte, no programa: sin subagentes, npm, commits ni PRs
    echo '        claude_permissions:'
    echo '          deny:'
    python3 -c 'import json,sys;[print("            - \"%s\"" % r) for r in json.load(open(sys.argv[1]))["deny"]]' "$HERE/plantillas/jefe-permisos.json"
  fi
  [ $DISCORD -eq 1 ] && printf '        plugin_channels:\n          - "plugin:discord@claude-plugins-official"\n'
  echo '  - id: build'
  echo '    label: Obreros'
  echo '    members:'
  member worker "$WR"; member tester "$TR"; member reviewer "$TR"; member ops "$WR"   # reviewer de otra familia que el worker (model inversion)
  echo 'edges:'
  for s in worker tester reviewer ops; do printf '  - kind: delegates_to\n    from: lead.jefe\n    to: build.%s\n' $s; done
  printf '  - kind: escalates_to\n    from: build.reviewer\n    to: lead.jefe\n'
} > "$HERE/rig.yaml"
for f in "$HERE"/plantillas/roles/*.md; do
  a=$(basename "$f" .md)
  sed -e "s|{{JEFE}}|$JEFE|g" -e "s|{{DUENO}}|$DUENO|g" -e "s|{{DIR}}|$HERE|g" "$f" > "$HERE/agents/$a/role.md"
done
chmod +x "$HERE"/bin/*
rig spec validate "$HERE/rig.yaml" >/dev/null && ok "rig.yaml válido — jefe: $JR · worker/ops: $WR · tester/reviewer: $TR"

paso "5/7 Ahorro de tokens (silencioso)"
rig config set policies.claude_compaction.enabled true >/dev/null
rig config set policies.claude_compaction.threshold_percent 15 >/dev/null
ok "OpenRig compacta solo a cada Claude al pasar ~150k tokens"
if [ $HAS_CODEX -eq 1 ]; then
  C=~/.codex/config.toml; mkdir -p ~/.codex; touch "$C"
  grep -q '^model_auto_compact_token_limit' "$C" || { printf 'model_auto_compact_token_limit = 200000\n%s' "$(cat "$C")" > "$C"; }
  ok "Codex se compacta solo a 200k tokens"
fi
O=~/.openrig/optimizador; mkdir -p "$O"; cp "$HERE/bin/optimizador.py" "$HERE/bin/sanar-panel.sh" "$O/"; chmod +x "$O/sanar-panel.sh"
P=~/Library/LaunchAgents/com.equipo.optimizador.plist
sed "s|__HOME__|$HOME|g" "$HERE/plantillas/com.equipo.optimizador.plist" > "$P"
launchctl bootout "gui/$(id -u)/com.equipo.optimizador" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$P"
ok "optimizador en segundo plano cada 5 min (log: $O/optimizador.log)"

paso "6/7 Arreglo de paneles de Herdr"
# OpenRig pone hooks de tamaño que, al fallar, tapan el panel con "returned 1". Les agrega `|| true`.
TA="$(npm root -g)/@openrig/cli/daemon/dist/domain/terminal/tile-attach.js"
if [ -f "$TA" ] && ! grep -q '|| true\$q' "$TA"; then
  sed -i '' 's/-y \\"${y}\\"$q" 2>\/dev\/null;`;/-y \\"${y}\\" || true$q" 2>\/dev\/null;`;/' "$TA"
  rig daemon stop >/dev/null 2>&1 || true; rig daemon start >/dev/null
fi
grep -q '|| true\$q' "$TA" 2>/dev/null && ok "hooks parcheados" || echo "  [!] no pude parchear; si ves 'returned 1' corre bin/arreglar-tamano.sh"

if [ $VOZ -eq 1 ]; then
  command -v whisper-cli >/dev/null || brew install whisper-cpp ffmpeg
  M=~/.whisper-models/ggml-small.bin; mkdir -p ~/.whisper-models
  [ -f "$M" ] || curl -L -o "$M" https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin
  ok "notas de voz: bin/transcribir.sh"
fi

paso "7/7 Arrancar"
if [ $START -eq 1 ]; then
  rig up "$HERE/rig.yaml" --cwd "$HERE"
  ok "equipo arriba. Míralo con:  herdr --session equipo   y luego:  rig terminal open equipo --provider herdr --session equipo"
else
  echo "  Listo sin arrancar. Cuando quieras:  rig up $HERE/rig.yaml --cwd $HERE"
fi
if [ $DISCORD -eq 1 ]; then
  echo
  echo "Discord (una sola vez, con TU bot): en una sesión de Claude Code corre /discord:configure y pega el token"
  echo "de tu bot; escríbele al bot por DM y aprueba el emparejamiento con /discord:access. Luego reinicia al jefe:"
  echo "  rig seat stop lead-jefe@equipo --reason discord && rig launch equipo lead.jefe"
fi
