#!/usr/bin/env bash
# Revisa qué agentes de IA tienes instalados y arma un rig.yaml a tu medida.
# Uso: ./setup.sh [/ruta/al/proyecto]
set -euo pipefail
PROJECT="${1:-$PWD}"
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "Revisando qué tienes instalado..."
HAS_CLAUDE=0; HAS_CODEX=0; HAS_GEMINI=0
command -v claude >/dev/null 2>&1 && { HAS_CLAUDE=1; echo "  [ok] Claude Code"; } || echo "  [ ] Claude Code no encontrado"
command -v codex  >/dev/null 2>&1 && { HAS_CODEX=1;  echo "  [ok] Codex (ChatGPT)"; } || echo "  [ ] Codex no encontrado"
command -v agy    >/dev/null 2>&1 && { HAS_GEMINI=1; echo "  [ok] Gemini (Antigravity/agy)"; } || echo "  [ ] Gemini no encontrado"

if [ "$HAS_CLAUDE" -eq 0 ] && [ "$HAS_CODEX" -eq 0 ]; then
  echo "Necesitas al menos Claude Code o Codex instalado y logueado para que esto sirva de algo."
  echo "Claude Code: https://claude.com/claude-code  ·  Codex: https://github.com/openai/codex"
  exit 1
fi

# El jefe va en lo que SÍ tengas; prefiere Claude si están los dos.
if [ "$HAS_CLAUDE" -eq 1 ]; then JEFE_RUNTIME=claude-code; JEFE_MODEL=sonnet
else JEFE_RUNTIME=codex; JEFE_MODEL=""; fi

# Los obreros: si tienes los dos, mezcla (tester en el otro modelo que el worker,
# para que se revisen con ojos distintos). Si solo tienes uno, todos van ahí.
if [ "$HAS_CLAUDE" -eq 1 ] && [ "$HAS_CODEX" -eq 1 ]; then
  WORKER_RUNTIME=codex; TESTER_RUNTIME=claude-code; TESTER_MODEL=sonnet
elif [ "$HAS_CODEX" -eq 1 ]; then
  WORKER_RUNTIME=codex; TESTER_RUNTIME=codex; TESTER_MODEL=""
else
  WORKER_RUNTIME=claude-code; TESTER_RUNTIME=claude-code; TESTER_MODEL=sonnet
fi

cat > "$HERE/rig.yaml" << YAML
version: "0.2"
name: equipo
summary: >
  Un jefe (orquestador) y cuatro obreros, usando lo que tengas instalado.
pods:
  - id: lead
    label: Jefe
    members:
      - id: jefe
        agent_ref: "local:agents/jefe"
        runtime: ${JEFE_RUNTIME}
$( [ -n "$JEFE_MODEL" ] && echo "        model: ${JEFE_MODEL}" )
        profile: default
        cwd: ${PROJECT}
  - id: build
    label: Obreros
    members:
      - id: worker
        agent_ref: "local:agents/worker"
        runtime: ${WORKER_RUNTIME}
        profile: default
        cwd: ${PROJECT}
      - id: tester
        agent_ref: "local:agents/tester"
        runtime: ${TESTER_RUNTIME}
$( [ -n "$TESTER_MODEL" ] && echo "        model: ${TESTER_MODEL}" )
        profile: default
        cwd: ${PROJECT}
      - id: reviewer
        agent_ref: "local:agents/reviewer"
        runtime: ${WORKER_RUNTIME}
        profile: default
        cwd: ${PROJECT}
      - id: ops
        agent_ref: "local:agents/ops"
        runtime: ${WORKER_RUNTIME}
        profile: default
        cwd: ${PROJECT}
edges:
  - kind: delegates_to
    from: lead.jefe
    to: build.worker
  - kind: delegates_to
    from: lead.jefe
    to: build.tester
  - kind: delegates_to
    from: lead.jefe
    to: build.reviewer
  - kind: delegates_to
    from: lead.jefe
    to: build.ops
  - kind: escalates_to
    from: build.reviewer
    to: lead.jefe
YAML

echo ""
echo "Listo: rig.yaml armado para tu proyecto en $PROJECT"
echo "Jefe: $JEFE_RUNTIME  ·  Worker/Reviewer/Ops: $WORKER_RUNTIME  ·  Tester: $TESTER_RUNTIME"
echo ""
echo "Instala OpenRig si no lo tienes y arráncalo:"
echo "  npm install -g @openrig/cli   # necesita Node 22 o 24, NO 23"
echo "  rig setup --providers $( [ $HAS_CLAUDE -eq 1 ] && printf claude; [ $HAS_CLAUDE -eq 1 ] && [ $HAS_CODEX -eq 1 ] && printf ','; [ $HAS_CODEX -eq 1 ] && printf codex )"
echo "  rig up ./rig.yaml --cwd \"$HERE\""
echo ""
echo "Esto usa TU cuenta de Claude/Codex ya logueada en esta máquina — no la de nadie más."
