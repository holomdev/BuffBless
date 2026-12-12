<p align="center">
  <img src="docs/tauren.png" width="140" alt="Tauren de BuffBless">
</p>

<h1 align="center">BuffBless</h1>

<p align="center"><b>Bendiciones de paladín, sin perder la cabeza.</b></p>

BuffBless es un addon para **WoW 3.3.5a** que te dice qué bendición dar, a quién le falta y quién ya está cubierto. Pensado para raids donde el raid leader reparte y cada paladín ejecuta.

## Instalación

[Descargar ZIP listo para instalar](https://github.com/holomdev/BuffBless/releases/download/v0.41.2/BuffBless-0.41.2.zip)

1. Descargá el addon.
2. Copiá la carpeta **BuffBless** a:
   ```text
   World of Warcraft\Interface\AddOns\
   ```
3. Cerrá y abrí el juego.
4. Escribí `/buffbless`.

Si bajás el ZIP de GitHub, la carpeta puede llamarse **BuffBless-main**. Renombrala a **BuffBless**.

Tiene que quedar así:

```text
Interface\AddOns\BuffBless\BuffBless.toc
```

No sirve:

```text
Interface\AddOns\BuffBless-main\BuffBless.toc
Interface\AddOns\BuffBless\BuffBless\BuffBless.toc
```

## Lo que hace

- Te arma una **lista de tareas** con lo que tenés que buffear.
- Te muestra **quién sigue sin buff** y por qué (en el tooltip de cada celda).
- Te avisa cuando una bendición **está por vencer**.
- Te deja ver **qué cubre cada paladín** de la raid.
- Incluye un **HUD chico** y un **icono en el minimapa**.

No hace planes automáticos ni decide por vos: el raid leader dice qué va a cada clase y BuffBless te ayuda a ejecutarlo.

## Cómo se usa

### 1. Armá tu plan

Abrí el addon con:

```text
/buffbless
```

Andá a **Mi plan** y elegí una bendición por clase:

- **Reyes**
- **Poder**
- **Sabiduría**
- **Salvaguardia**

Podés usar **A todas** para asignar la misma a todas las clases, o **Excepciones** para cambiar casos puntuales.

![Mi plan de BuffBless](docs/plan.png)

*La bendición elegida queda en dorado, las demás atenuadas, y las clases sin jugadores se ven más apagadas.*

### 2. Buffeá

En **Buffear** ves:

- una tarjeta arriba que dice **Elige a quién bendecir** y cuántos jugadores siguen sin bendición, con el botón **Siguiente**;
- un **panel de monitores**: una fila por clase y una celda por jugador, con su estado (falta, cubierto con el tiempo que le queda, muerto, desconectado o fuera de rango);
- las **excepciones** en una fila aparte.

![Buffear mostrando la próxima bendición y la cobertura](docs/buffear.png)

*Arriba, la tarjeta te pide elegir; abajo, un monitor con cada jugador.*

**Vos elegís a quién bendecir y en qué orden:** hacé **click izquierdo** en la celda de un jugador para darle la bendición mayor (cubre a toda su clase) y **click derecho** para la menor de 10 minutos, solo a esa persona. Las celdas de muertos y desconectados se ven apagadas y no hacen nada; la de un jugador fuera de rango te deja intentarlo. Pasá el mouse por una celda para ver el detalle.

El botón **Siguiente** de la tarjeta sigue ahí para cuando preferís que el addon elija solo. Si te queda poca o ninguna **Símbolo de Reyes**, el addon te avisa.

**En combate:** si la ventana está abierta cuando empieza, las celdas siguen funcionando y podés bendecir a quien quieras en medio del encuentro. La lista queda fija (el juego no deja moverla ni cambiar a quién apunta cada celda en combate) y solo se repintan los estados; si el grupo cambia, abajo dice que se actualiza al salir. La ventana se cierra con su **x** o con la tecla *Abrir o cerrar la ventana* (Teclas > BuffBless), también en combate; Esc y `/bbl` no pueden cerrarla en combate mientras las celdas están activas. Si la abrís en pleno combate con `/bbl`, las celdas quedan apagadas hasta salir. La tecla asignada a **Siguiente** sigue funcionando.

También podés asignarle una tecla desde **Key Bindings → BuffBless**.

### 3. Mirá el HUD

El HUD es una línea chica:

- `Buffs · falta 1` → rojo;
- `Buffs · 1:42` → ámbar, por vencer;
- `Buffs · OK` → verde;
- `Buffs` → gris en combate.

![HUD de BuffBless mostrando un buff faltante](docs/hud.png)

*Así se ve cuando falta una bendición.*

Click izquierdo abre o cierra la ventana. Click derecho lo oculta. La **X** también lo cierra.

### 4. Usá el minimapa

El icono del minimapa sirve para abrir el addon y su HUD sin buscar una tecla:

- click izquierdo abre la ventana de **Buffear**;
- click derecho muestra u oculta el **HUD**;
- arrastralo para moverlo alrededor del minimapa.

![Icono de BuffBless en el minimapa](docs/minimap.png)

*El icono marcado es el de BuffBless; queda donde lo arrastres.*

### 5. Mirá a los demás paladines

En **Mi plan**, el botón **Paladines** abre la lista de los paladines del grupo y qué cubre cada uno (también con `/buffbless paladins`).

Si otro paladín **no tiene BuffBless**, el addon igual detecta qué bendiciones casteó por el buff real. No puede saber qué piensa hacer, pero sí lo que ya está puesto.

Y para saber **por qué** a alguien le falta una bendición (se venció, se la quitaron o nunca la tuvo), pasá el mouse por su celda en **Buffear**.

## Detalles importantes

- Solo un **paladín** puede castear bendiciones. En otra clase, el addon queda en modo consulta.
- Las bendiciones mayores consumen **1 Símbolo de Reyes**.
- Los demás paladines no necesitan tener el addon.
- No requiere otros addons.
- **Idiomas:** español (clientes esES y esMX) e inglés. Cualquier otro cliente ve el addon en inglés. Los textos están en `Locales.lua`; para agregar un idioma, copiá el bloque de español y traducí los valores (las claves son el texto en inglés).

## Créditos

Hecho por **Felposo**.

Arte original del addon.

Repo: [github.com/holomdev/BuffBless](https://github.com/holomdev/BuffBless)
