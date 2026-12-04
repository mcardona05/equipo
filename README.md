# equipo

Un jefe (orquestador) y cuatro obreros de IA, usando lo que TÚ ya tengas instalado
(Claude Code, Codex, o ambos — nunca la cuenta de otra persona). Corre sobre
[OpenRig](https://github.com/mvschwarz/openrig) + [Herdr](https://herdr.dev).

## La forma más fácil de instalarlo

Pégale este link de repo a tu Claude Code o Codex y dile "instala esto":
`https://github.com/mcardona05/equipo` — el agente lee este README y lo arma por ti,
detectando qué tienes instalado. Usa **tu propia cuenta**, nunca la de Miguel: nada
de este repo se conecta a credenciales de nadie más, cada quien corre con su propio
login de Claude/Codex/Discord.

## O a mano: revisa qué tienes y arma tu equipo

```sh
./setup.sh /ruta/a/tu/proyecto
```

Esto detecta si tienes Claude Code, Codex, o Gemini, y arma un `rig.yaml` a tu medida
(si tienes los dos, mezcla modelos para que uno revise al otro; si solo tienes uno,
todos los asientos van ahí).

## Ejemplo (como lo tiene armado Miguel hoy)

| Asiento | Modelo | Para qué |
|---|---|---|
| `lead.jefe` ("Ronal") | Claude Sonnet | orquesta, reparte trabajo, habla por Discord |
| `build.worker` | Codex (GPT) | features, refactors, bugs de rutina |
| `build.tester` | Claude Sonnet | escribe/corre tests contra lo que hizo el worker |
| `build.reviewer` | Codex (GPT) | revisa cada PR antes de mergear |
| `build.ops` | Codex (GPT) | deploy, CI, nube, variables de entorno |

## Instalar (copia y pega, en orden)

Necesitas macOS, Node 22 o 24 (NO 23 — OpenRig no lo soporta), y tener Claude Code y Codex
ya logueados (`claude auth status` / `codex login status`).

```sh
# 1. Herramientas
brew install herdr tmux

# 2. Si tu `node -v` no es 22 o 24, instala una versión aparte sin tocar la que ya usas:
brew install node@22

# 3. OpenRig (usando esa versión de node)
PATH="/opt/homebrew/opt/node@22/bin:$PATH" npm install -g @openrig/cli
PATH="/opt/homebrew/opt/node@22/bin:$PATH" rig setup --providers claude,codex

# 4. Clona este repo y valida el equipo
git clone https://github.com/mcardona05/equipo.git ~/Downloads/equipo-rig
cd ~/Downloads/equipo-rig
PATH="/opt/homebrew/opt/node@22/bin:$PATH" rig spec validate ./rig.yaml

# 5. Arráncalo
PATH="/opt/homebrew/opt/node@22/bin:$PATH" rig up ./rig.yaml --cwd .
```

## Verlo

```sh
tmux new-session -s herdr-boot -x 300 -y 80 "herdr --session equipo"
```

Eso abre Herdr. Adentro, agrega los 5 asientos como paneles:

```sh
rig terminal open equipo --provider herdr --session equipo
```

## Primeros permisos

Los 4 asientos de Codex van a pedir "confiar en los hooks" la primera vez — es normal,
son los hooks que OpenRig mismo instaló. Dale **"Trust all and continue"** en cada uno.
Cualquier otro permiso que pida un asiento (correr un comando, etc.) es tuyo para
responder, no del agente que lo esté viendo por ti.

## Conectar el jefe a Discord

El jefe arranca como Claude Code normal. Para que reciba mensajes de Discord, en su
panel corre:

```sh
claude --channels plugin:discord@claude-plugins-official
```

Cada quien usa **su propio** bot de Discord, no el de Miguel — configúralo con el skill
`discord:configure` de Claude Code (pégale tu token de bot ahí) antes de correr el
comando de arriba.

## Parar / retomar

```sh
rig down equipo --yes      # para todo, deja el estado guardado
rig up equipo --existing   # lo retoma donde quedó
```

## Archivos

- `rig.yaml` — el equipo: quién es cada asiento, qué modelo, dónde trabaja.
- `agents/<asiento>/agent.yaml` + `role.md` — las instrucciones de cada uno.
