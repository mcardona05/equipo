#!/usr/bin/env python3
"""Optimizador silencioso de tokens del equipo (Claude + Codex).

Corre en segundo plano (launchd, cada 5 min), no usa IA y no gasta tokens propios.
Por cada asiento del rig: si está quieto (idle) y su contexto pasó el límite,
lo compacta. Claude: `rig compact <asiento>` (OpenRig guarda el mapa de
continuidad). Codex: escribe `/compact` en su panel.

Log: ~/.openrig/optimizador/optimizador.log   Estado: ~/.openrig/optimizador/state.json
Variables opcionales: OPT_RIG (default "equipo"), OPT_CLAUDE_LIMIT, OPT_CODEX_LIMIT,
OPT_DRY_RUN=1 (solo registra lo que haría).
"""
import glob, json, os, re, subprocess, time

HOME = os.path.expanduser("~")
RIG = os.environ.get("OPT_RIG", "equipo")
CLAUDE_LIMIT = int(os.environ.get("OPT_CLAUDE_LIMIT", "120000"))
CODEX_LIMIT = int(os.environ.get("OPT_CODEX_LIMIT", "150000"))
IDLE_CHECKS = 2            # chequeos seguidos en idle antes de actuar (~10 min)
COOLDOWN = 30 * 60         # no tocar el mismo asiento más de una vez cada 30 min
DRY = os.environ.get("OPT_DRY_RUN") == "1"
DIR = os.path.join(HOME, ".openrig", "optimizador")
STATE = os.path.join(DIR, "state.json")
LOG = os.path.join(DIR, "optimizador.log")
PATH = "/opt/homebrew/opt/node@22/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
TMUX = ["/opt/homebrew/bin/tmux", "-S", f"/private/tmp/tmux-{os.getuid()}/default"]


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=120,
                          env={**os.environ, "PATH": PATH}, **kw)


def log(msg):
    os.makedirs(DIR, exist_ok=True)
    with open(LOG, "a") as f:
        f.write(time.strftime("%Y-%m-%d %H:%M:%S ") + msg + "\n")


def claude_tokens(session):
    try:
        d = json.load(open(os.path.join(HOME, ".openrig/state/context-usage", session + ".json")))
        u = d["context_window"].get("current_usage") or {}
        n = sum(u.get(k, 0) for k in ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"))
        return n or d["context_window"].get("total_input_tokens")
    except Exception:
        return None


def pane_pid(session):
    r = run(TMUX + ["list-panes", "-t", session, "-F", "#{pane_pid}"])
    return r.stdout.split()[0] if r.returncode == 0 and r.stdout.split() else None


def descendants(pid):
    out, todo = [], [pid]
    while todo:
        r = run(["pgrep", "-P", todo.pop()])
        kids = r.stdout.split()
        out += kids; todo += kids
    return out


def codex_tokens(session):
    pid = pane_pid(session)
    if not pid:
        return None
    files = set()
    for p in descendants(pid):
        # Codex mantiene abierto el archivo de su sesión (rollout): es la fuente más confiable.
        out = run(["lsof", "-Fn", "-p", p]).stdout
        files.update(re.findall(r"^n(/.+/\.codex/sessions/.+?rollout-.+?\.jsonl)$", out, re.M))
        if not files:  # respaldo: el id que aparece después de `resume`
            args = run(["ps", "-ww", "-o", "command=", "-p", p]).stdout.split()
            for i in range(len(args) - 1):
                if args[i] == "resume" and re.fullmatch(r"[0-9a-f]{8}-[0-9a-f-]{27}", args[i + 1]):
                    files.update(glob.glob(os.path.join(HOME, ".codex/sessions/*/*/*/rollout-*" + args[i + 1] + ".jsonl")))
    if not files:
        return None
    last = None
    with open(max(files, key=os.path.getmtime)) as f:
        for line in f:
            if '"token_count"' in line:
                last = line
    if not last:
        return None
    info = json.loads(last)["payload"].get("info") or {}
    return (info.get("last_token_usage") or {}).get("input_tokens")


def compact(seat):
    s = seat["canonicalSessionName"]
    if DRY:
        return "dry-run"
    if seat["runtime"] == "claude-code":
        r = run(["rig", "compact", s])
        return "rig compact: " + (r.stdout.strip().splitlines() or [r.stderr.strip()])[-1][:160]
    run(TMUX + ["send-keys", "-t", s, "-l", "/compact"])
    time.sleep(0.5)
    run(TMUX + ["send-keys", "-t", s, "Enter"])
    return "codex /compact enviado"


def ensure_heal_hook():
    """Mantiene puesto el hook global de tmux que cierra solo el aviso "returned 1" (sanar-panel.sh)."""
    script = os.path.join(DIR, "sanar-panel.sh")
    if not os.path.exists(script):
        return
    have = run(TMUX + ["show-hooks", "-g", "pane-mode-changed"]).stdout
    if "sanar-panel.sh" not in have:
        run(TMUX + ["set-hook", "-g", "pane-mode-changed[77]",
                    f"run-shell -b '{script} #{{pane_id}} #{{session_name}} #{{pane_mode}}'"])
        log("hook sanar-panel puesto de nuevo en tmux")


def main():
    try:
        state = json.load(open(STATE))
    except Exception:
        state = {}
    ensure_heal_hook()
    r = run(["rig", "ps", "--nodes", "--rig", RIG, "--json"])
    try:
        seats = json.loads(r.stdout)
    except Exception:
        log("no pude leer rig ps: " + (r.stderr or r.stdout)[:200]); return
    now = time.time()
    for seat in seats:
        s = seat.get("canonicalSessionName")
        if not s or seat.get("lifecycleState") != "running":
            continue
        st = state.setdefault(s, {"idle": 0, "last": 0})
        st["idle"] = st["idle"] + 1 if seat.get("activity") == "idle" else 0
        rt = seat.get("runtime")
        tokens = claude_tokens(s) if rt == "claude-code" else codex_tokens(s) if rt == "codex" else None
        limit = CLAUDE_LIMIT if rt == "claude-code" else CODEX_LIMIT
        st["tokens"] = tokens
        if tokens and tokens > limit and st["idle"] >= IDLE_CHECKS and now - st["last"] > COOLDOWN:
            res = compact(seat)
            if not DRY:
                st["last"], st["idle"] = now, 0
            log(f"{s} ({rt}) {tokens:,} tokens > {limit:,} en idle -> {res}")
    state["_ultima_pasada"] = time.strftime("%Y-%m-%d %H:%M:%S")
    os.makedirs(DIR, exist_ok=True)
    json.dump(state, open(STATE, "w"), indent=1)


if __name__ == "__main__":
    main()
