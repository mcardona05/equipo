# equipo

Tu propio equipo de IA: **un jefe** (con el nombre que tú quieras) que te atiende por Discord y reparte el trabajo a **cuatro obreros** (worker, tester, reviewer, ops). Corre en tu Mac sobre [OpenRig](https://github.com/mvschwarz/openrig) + [Herdr](https://herdr.dev), con **tu** Claude Code y/o Codex. Nunca usa la cuenta de otra persona.

| Asiento | Modelo (si tienes los dos) | Para qué |
|---|---|---|
| `lead.jefe` | Claude Sonnet | te habla por Discord, reparte trabajo, revisa antes de avisarte |
| `build.worker` | Codex | features, refactors, bugs de rutina |
| `build.tester` | Claude Sonnet | escribe y corre tests contra lo que hizo el worker (otro modelo = otros ojos) |
| `build.reviewer` | Claude Sonnet | revisa los PRs que escribe Codex |
| `build.ops` | Codex | deploy, CI, nube; revisa los PRs que escriba un Claude |

**Quien revisa nunca es de la misma familia de modelo que quien escribió**: cada modelo se salta en revisión los bugs que él mismo suele cometer ([estudio de Greptile sobre 1.000 PRs](https://www.greptile.com/blog/model-inversion)). Por eso Codex escribe y Claude revisa, y lo poco que escriba un Claude lo revisa ops (Codex).

Si solo tienes uno de los dos (Claude o Codex), todos los asientos van ahí.

## La forma más fácil: pégale este link a tu IA

Abre **Claude Code** (o Codex) en tu Mac, en una sesión normal (local, no en la nube), y dile:

> Instala el equipo de https://github.com/mcardona05/equipo siguiendo su README. Mi proyecto está en `~/ruta/a/mi-repo`, quiero que el jefe se llame `<Nombre>` y que me hable por Discord.

El agente sigue la sección **"Para el agente que lo instala"** de abajo.

## O tú mismo, un solo comando

```sh
git clone https://github.com/mcardona05/equipo.git ~/equipo && cd ~/equipo
./setup.sh --proyecto ~/ruta/a/mi-repo --jefe Ronal --discord --voz
```

| Opción | Qué hace |
|---|---|
| `--proyecto` | carpeta donde trabaja el equipo (obligatoria) |
| `--jefe` | nombre del jefe; así le hablas por Discord (default `Jefe`) |
| `--dueno` | tu nombre, para que el equipo sepa a quién reportarle |
| `--discord` | conecta el jefe a Discord (necesitas tu propio bot, ver abajo) |
| `--voz` | instala whisper para que entienda tus notas de voz (~500 MB) |
| `--sin-arrancar` | solo arma los archivos |

**Qué deja listo `setup.sh`:**

- Instala herdr, tmux, node 22 y OpenRig si te faltan.
- Detecta qué IA tienes y arma `rig.yaml` y los roles con tu nombre y el del jefe.
- **Permisos**: los Claude corren en modo *auto*, que aprueba solo lo seguro y casi nunca pregunta. Los Codex corren sin preguntar.
- **Esfuerzo medium** en todos, para no quemar tokens.
- **Ahorro de tokens silencioso**:
  - OpenRig compacta a cada Claude al pasar ~150k tokens.
  - Codex se compacta a los 200k.
  - Un optimizador en segundo plano (`bin/optimizador.py`, launchd cada 5 min, sin IA y sin gastar tokens) compacta cualquier asiento quieto y cargado. No aparece en pantalla; su log está en `~/.openrig/optimizador/`.
- Parcha un detalle de OpenRig que tapa los paneles con `'...' returned 1`.
- Arranca el equipo.

Necesitas macOS con [Homebrew](https://brew.sh), y Claude Code y/o Codex **ya logueados** (`claude` / `codex login`).

## Verlo

```sh
herdr --session equipo
```

En otra terminal, para poner los 5 asientos como paneles:

```sh
rig terminal open equipo --provider herdr --session equipo
```

La primera vez, los asientos de Codex piden "confiar en los hooks": dale **Trust all and continue**, son los de OpenRig.

## Discord (una sola vez, con TU bot)

1. Crea un bot en el [Discord Developer Portal](https://discord.com/developers/applications). Ponle el nombre de tu jefe y activa *Message Content Intent*.
2. En Claude Code corre `/discord:configure` y pega el token del bot. El token se queda en tu Mac (`~/.claude/channels/discord/.env`), nunca en este repo.
3. Escríbele al bot por DM y aprueba el emparejamiento con `/discord:access`.
4. Reinicia al jefe para que escuche Discord:

```sh
rig seat stop lead-jefe@equipo --reason discord && rig launch equipo lead.jefe
```

Desde ahí le hablas por Discord. Contesta rápido, baja y transcribe tus notas de voz solo, y siempre te devuelve una respuesta.

## Parar / retomar

```sh
rig down equipo --yes      # para todo, deja el estado guardado
```

```sh
rig up equipo --existing   # lo retoma donde quedó
```

## Si algo falla

| Síntoma | Arreglo |
|---|---|
| Paneles tapados con `'...' returned 1` | `bin/arreglar-tamano.sh` |
| Un asiento quedó en la terminal (zsh) | `rig seat stop <asiento> --reason x && rig launch equipo <pod.asiento>` |
| El jefe no recibe Discord | debe arrancar con `--channels`: revisa `plugin_channels` en `rig.yaml` y reinícialo |
| Qué está gastando tokens | `tail ~/.openrig/optimizador/optimizador.log` |

## ¿Y en una sesión en la nube?

El equipo tiene que vivir en **tu** máquina: son 5 terminales que corren todo el día, con tus logins de Claude/Codex y tu bot de Discord. Una sesión en la nube (Claude Code en la web) se borra cuando termina, así que ahí el equipo moriría al cerrar. La nube sí sirve para leer este repo, cambiar roles o el `setup.sh` y abrir un PR. La instalación se corre en la Mac.

---

## Para el agente que lo instala

Sigue estos pasos en orden y reporta cada uno en una línea:

1. Confirma que estás en macOS local, no en un contenedor en la nube. Si estás en la nube, detente y explícale a la persona la sección de arriba.
2. Pregúntale solo lo que falte: ruta del proyecto, nombre del jefe, si quiere Discord y si quiere notas de voz.
3. Clona el repo (si no está) y corre `./setup.sh --proyecto … --jefe … [--discord] [--voz]`. Si un paso falla, muestra el error exacto y arréglalo antes de seguir. No te saltes pasos.
4. Verifica con `rig ps --nodes --rig equipo`: los 5 asientos deben estar `run`. Si uno quedó en `att` con la terminal vacía, relánzalo como dice "Si algo falla".
5. Si pidió Discord: guíala por la sección Discord. **Tú no pegas ni ves tokens**: el token lo pega la persona en `/discord:configure`.
6. Cierra con: cómo abrir Herdr, cómo hablarle al jefe y cómo parar/retomar.

## Archivos

- `setup.sh`: arma y arranca todo.
- `plantillas/roles/*.md`: el rol de cada asiento (`{{JEFE}}`, `{{DUENO}}` y `{{DIR}}` se llenan solos).
- `agents/<asiento>/agent.yaml`: la definición de cada asiento para OpenRig.
- `bin/optimizador.py`: el optimizador silencioso.
- `bin/transcribir.sh`: notas de voz a texto.
- `bin/arreglar-tamano.sh`: limpia los paneles de Herdr a mano.
- `bin/sanar-panel.sh`: lo llama tmux solo; cierra al instante el aviso `returned 1` (el optimizador mantiene el hook puesto).
- `rig.yaml` y `agents/*/role.md` se **generan** con `setup.sh`; cada quien tiene los suyos y no se suben.
