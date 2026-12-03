# BuffBless

Addon de bendiciones de paladín para **WoW 3.3.5a (WotLK)**. El objetivo es que asignar y
revisar buffs en una raid deje de ser un trabajo mental: quién da qué, quién perdió el buff y
qué se puede hacer en ese momento.

**Estado:** `0.13.1` (detección + plan + faltantes + normales + casteo + HUD/Rebuff + sync + buffeadores + spec). El diseño de UX se documentará
en `docs/` en la próxima iteración.

**Repo:** https://github.com/holomdev/BuffBless

## Requisitos

- Cliente 3.3.5a con `## Interface: 30300`.
- Ningún otro addon obligatorio. No usa Ace2/Ace3.

## Instalación (desarrollo)

El repo **es** la carpeta del addon (`BuffBless.toc` en la raíz), así que se puede enlazar
directo a `Interface\AddOns`.

`deploy.ps1` no trae una ruta fija: pasale `-WowPath` o definí la variable de entorno `WOW_PATH`.

### Opción A: junction (recomendada)

Desde PowerShell, en la raíz del repo:

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy.ps1 -WowPath "C:\Path\To\WoW"
```

Crea `<WoW>\Interface\AddOns\BuffBless` como junction a este repo. Los cambios que hagas acá se
ven en el juego con `/reload` (o reiniciando el cliente si tocaste el `.toc`).

### Opción B: copia

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy.ps1 -Copy -WowPath "C:\Path\To\WoW"
```

Copia el addon (sin `.git`) a `Interface\AddOns\BuffBless`. Hay que volver a copiar después de
cada cambio.

### Opción C: manual

Copiá esta carpeta a:

```
<WoW>\Interface\AddOns\BuffBless
```

y asegurate de que `BuffBless.toc` quede dentro de `BuffBless`.

### Opción D: clonar el repo

En otra máquina, o si no usás junction:

```powershell
cd "C:\Path\To\WoW\Interface\AddOns"
git clone https://github.com/holomdev/BuffBless.git
```

El `.git` extra no molesta al juego. No combines esta opción con el junction en la misma carpeta.

### Desinstalar el junction

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy.ps1 -Remove -WowPath "C:\Path\To\WoW"
```

Solo borra el junction; **no** borra el repo.

## Push a GitHub

Si `git push` falla con `SEC_E_NO_CREDENTIALS` (schannel en Windows), usá:

```powershell
powershell -ExecutionPolicy Bypass -File .\push.ps1
```

Toma el token de `gh` en runtime, pushea `main` y deja el remoto limpio (sin token).
Alternativa: `gh auth setup-git` y reintentar `git push`.

## Uso

```
/buffbless                          open/close
/buffbless assign <buff> <class>    greater assignment
/buffbless normal <buff> <player>   normal assignment
/buffbless normals                  open Normals window
/buffbless paladins                 open Paladins sync window
/buffbless buffers                  open Buffeadores window
/buffbless hud                      show/hide HUD
/buffbless rebuff                   open Rebuff by class
/buffbless plan                     open Plan window
/buffbless planchat                 print plan in chat
/buffbless missing                  open Missing window
/buffbless missingchat              print missing in chat
/buffbless clear                    clear plan
/buffbless scan                     refresh table
/buffbless specreset               clear spec cache
/buffbless debug                    list player buffs and mapping
/buffbless dump                     dump saved assignments
/buffbless help                     help
/buffbless resetpos                 center window
/buffbless reset                    reset BuffBlessDB
```

Buffs: `kings`, `might`, `wisdom`, `sanctuary`.
Classes: `warrior`, `paladin`, `priest`, `druid`, `deathknight`, `hunter`, `mage`, `warlock`, `shaman`, `rogue`.

Examples:

```
/buffbless assign kings warrior
/buffbless normal wisdom Thalos
```

`/bbl` es alias de `/buffbless`.

La ventana se arrastra **solo desde la barra de título**. Si quedó en un lugar raro, usá el botón
**Centrar** o `/buffbless resetpos`.

El fondo es **sólido** (sin transparencia).

Si `/bb` te abre el buscador de mazmorra, es otro addon: BuffBless ya no usa `/bb`.

En la pantalla de personajes, activá **BuffBless** en la lista de addons. Si no aparece,
revisá que la carpeta se llame `BuffBless` y que el `.toc` esté adentro.

## Flujo de desarrollo

1. Editá `BuffBless.lua` (o agregá archivos y sumalos al `.toc`).
2. En el juego: `/reload`.
3. Probá `/buffbless` y `/buffbless scan`.
4. Si hay errores de Lua: `/console scriptErrors 1` y mirá el chat; también podés usar
   `BugSack`/`!BugGrabber` si ya los tenés.
5. Si tocaste el `.toc` (nuevo archivo, versión, Interface), reiniciá el cliente.

### Probar en raid

- Creá una raid de prueba con alts o amigos y verificá `GetNumRaidMembers`,
  `GetRaidRosterInfo` y los nombres.
- Probá también en grupo y solo: el escaneo debe funcionar en los tres casos.
- Para la UI de asignación, el próximo paso es la ventana **Plan**; el modelo local ya funciona por comandos.

## Estructura

```
BuffBless/
  BuffBless.toc
  BuffBless.lua
  deploy.ps1
  push.ps1
  README.md
  CHANGELOG.md
  LICENSE
```

## Roadmap

- [x] Esqueleto que carga en 3.3.5a.
- [x] `/buffbless`, `/buffbless scan`, frame básico.
- [x] Detección de buffs con `UnitBuff` y casteador.
- [x] Tabla por jugador con tiempo restante y S/N.
- [x] Modelo local de assignments + normales (comandos).
- [x] Ventana **Plan** (10 clases, ciclo de buff).
- [x] Faltantes por comando, con motivo.
- [x] Ventana de faltantes.
- [x] Vista de normales por jugador.
- [x] Botones para castear desde Faltantes (fuera de combate).
- [ ] Cola de casteo en combate.
- [x] HUD de un vistazo.
- [x] Rebuff agrupado por clase.
- [x] Sync entre paladines.
- [x] Vista Buffeadores (quién buffea, sin su addon).
- [x] Plan "Todos" para un solo buff a todas las clases.
- [ ] Cola de casteo en combate.
- [ ] Pulido final.
- [ ] HUD de faltantes.
- [ ] Asignador simple (presets + excepciones).
- [ ] Sync `PLPWR`-style con versión y secuencia.

## Licencia

MIT. Ver [LICENSE](LICENSE).
