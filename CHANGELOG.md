# Changelog

## 0.42.1 - 2026-12-12 (versión de prueba)

**Las celdas ahora también lanzan si abres la ventana en pleno combate.** En la 0.42.0 solo funcionaban si la ventana ya estaba abierta cuando empezaba el combate: al cerrarla, los botones de las celdas se ocultaban uno por uno, y en combate solo código seguro puede volver a mostrarlos, así que al reabrir quedaban sin botones.

- Al cerrar la ventana en Buffear, los botones de las celdas **ya no se ocultan por separado**: los oculta el host seguro en bloque y los vuelve a mostrar al abrir, también en combate (con la tecla asignada).
- Al cambiar de pestaña sí se ocultan (si no quedarían sobre otra página).
- Sigue igual: en combate la ventana no se puede arrastrar.

## 0.42.0 - 2026-12-11 (versión de prueba)

**Celdas que funcionan en combate, sin perder poder abrir y cerrar la ventana.** Es el segundo intento (el primero, la 0.41.0, se retiró en la 0.41.2). Esta vez las celdas siguen fuera de la ventana, en su host seguro, y es el host el que no se apaga solo en combate. **Es una versión de prueba: depende de reglas del cliente que las pruebas automáticas no pueden comprobar.**

- **Las celdas lanzan en combate** si la ventana ya estaba abierta cuando empezó. La lista queda fija y solo se repintan estados (muerto, rango, tiempos); si el grupo cambia a media pelea, abajo dice **"En combate · la lista se actualiza al salir"** y se rehace al terminar.
- **La x es ahora un botón seguro:** cierra la ventana también en combate.
- **Tecla nueva, *Abrir o cerrar la ventana*** (Teclas > BuffBless): abre y cierra la ventana en combate. Hay que asignarla.
- **Esc, `/bbl` y el HUD no pueden cerrar la ventana en combate** mientras las celdas están activas (dejarían botones flotando): la ventana vuelve a aparecer y avisa que uses la x o la tecla.
- **En combate la ventana se queda en Buffear** y no se puede arrastrar: los botones seguros no pueden seguirla.
- Si abrís la ventana con `/bbl` *durante* el combate, las celdas quedan apagadas hasta que termine (solo código seguro puede encenderlas); con la tecla nueva sí se encienden.
- Muertos y desconectados conservan su botón (en combate no se puede cambiar): un click sobre alguien muerto simplemente lo rechaza el juego.

## 0.41.2 - 2026-12-11

**Se retira el cambio de la 0.41.0 (celdas en combate): impedía cerrar la ventana en combate.**

- La 0.41.0 hacía que cada celda fuera un botón seguro colgado de la propia ventana. El juego protege toda ventana que contiene (o a la que está anclado) un botón seguro, y entonces **no deja cerrarla ni abrirla en combate**. A un tanque con la ventana abierta le empezó el combate y no pudo cerrarla.
- Vuelve el funcionamiento de la 0.41.1: los botones de las celdas viven en su host seguro aparte, no dependen de la ventana, y **las celdas se apagan en combate** (la tecla asignada a Siguiente sigue funcionando). Poder cerrar y abrir la ventana en combate pesa más que bendecir desde las celdas durante el encuentro.
- Queda pendiente una forma de bendecir en combate sin tocar la ventana.


## 0.41.1 - 2026-12-11

Para quien no es paladín (a partir de una captura en una banda de 25, jugando de druida):

- **El aviso "Solo consulta" ya no tapa el texto de la tarjeta.** Salía encima de "N jugadores sin bendición" y lo cortaba.
- **La tarjeta ya no pide "elegir a quién bendecir"** si no puedes bendecir: dice **"Cobertura del grupo"** y cuántos jugadores no tienen bendición. Tampoco aparece "Click en un jugador para castear" sobre la lista. "Solo consulta" queda una sola vez, abajo.

## 0.40.0 - 2026-12-11

Mi plan, más claro:

- **Primero las clases que están en el grupo,** con cuántos jugadores hay de cada una ("Guerrero · 3"). Las clases que nadie tiene quedan al final, atenuadas, y se pueden asignar igual por si las querés dejar planeadas.
- **Se quitó la columna "Elegida":** repetía lo que ya muestra el icono resaltado de la derecha.
- **Las cabeceras llevan el nombre completo de la bendición** (Reyes, Poder, Sabiduría, Salvaguardia) en lugar de abreviaturas, con el icono centrado debajo.
- **Botones ordenados:** los secundarios (Usar último plan, Excepciones, Paladines) juntos a la izquierda y la acción principal sola a la derecha. "Listo" pasa a llamarse **"Ir a Buffear"**, que es lo que hace; el plan ya se guarda al elegir cada bendición.

## 0.39.1 - 2026-12-11

La tarjeta de arriba de Buffear, más discreta (a partir de una captura de la 0.39.0):

- **Franja compacta en vez de tarjeta alta:** icono chico, "Elige a quién bendecir" alineado a la izquierda en letra normal, el conteo debajo y el botón **Siguiente** más chico a la derecha. Ocupa poco más de la mitad de alto que antes.
- **Borde neutro** en lugar del dorado grueso; solo se tiñe cuando hay algo que avisar.
- **El aviso ocupa el lugar del conteo** (sin Símbolo, sin maná, lanzando...) en vez de crecer la tarjeta.
- **La ventana ya no deja un hueco vacío** debajo de las celdas: se ajusta a su contenido.

## 0.39.0 - 2026-12-11

Se quita la pestaña **Raid**, que no se entendía por sí sola y repetía a Buffear:

- **El motivo de lo que falta** (se venció, se perdió hace 0:45, nunca la tuvo) ahora sale en el **tooltip de cada celda** de Buffear, como "Motivo: ...". Muerto, desconectado y fuera de rango ya se ven en la celda.
- **La lista de paladines del grupo** pasó a **Mi plan**, en el botón **Paladines**: quién usa el addon, qué plan comparte y, de los que no lo tienen, qué bendiciones se les ve lanzar. `/buffbless paladins` la abre directo.
- **Quedan tres pestañas:** Buffear, Mi plan y Créditos. `/buffbless missing` ahora abre Buffear.

## 0.38.1 - 2026-12-11

Ajuste de la tarjeta de arriba de Buffear, a partir de una captura de la 0.38.0:

- **La tarjeta ahora dice "Elige a quién bendecir"** y cuántos jugadores siguen sin bendición, en lugar del texto de "próxima bendición" de antes. Es la parte sencilla del diseño: la tarjeta te invita a elegir y las celdas de abajo son donde lo hacés.
- **El botón Castear pasa a llamarse "Siguiente"**, porque eso es lo que hace: sugerir y lanzar el próximo paso cuando no querés decidir. Su tooltip dice qué hechizo lanza y a quién. La tecla asignada funciona igual.
- **Se quitó la etiqueta verde "Listo".** Las etiquetas de estado solo aparecen cuando hay algo que avisar (sin Símbolo, sin maná, lanzando, no se puede).

## 0.38.0 - 2026-12-11

Rediseño de la ventana: más sencilla, y con el control de a quién bendecir en tus manos.

- **Buffear es ahora un panel de monitores.** Hay una fila por clase y una celda por jugador, con su estado: falta, cubierto (con el tiempo que le queda), muerto, desconectado o fuera de rango. **Click izquierdo** en una celda lanza la bendición mayor a ese jugador (cubre a toda su clase); **click derecho**, la menor de 10 minutos solo para él. Así elegís vos a quién y en qué orden, y podés saltarte al que está muerto o lejos. Sin Símbolos, el click izquierdo lanza la menor.
- **Las excepciones tienen su propia fila** en el panel, con una celda por jugador.
- **La tarjeta de arriba y la tecla asignada siguen igual:** el botón Castear sugiere la próxima acción y elige solo, para cuando no querés decidir.
- **Cada celda explica su estado** al pasar el mouse: bendición, tiempo, y qué lanza cada click. En una banda las celdas se achican para que entren todos.
- **Ventana sencilla en todas las pestañas:** marco gris fino, título chico, pestañas planas con subrayado dorado y botones planos, en lugar del marco de piedra y los botones rojos. Mi plan, Raid y Créditos usan el mismo estilo.
- **Limitación del juego:** las celdas lanzan hechizos y un addon no puede hacerlo en combate, así que durante el combate se apagan (la tecla de Castear sigue funcionando). Se reactivan al salir.

## 0.37.1 - 2026-12-10

Detalles de diseño a partir de capturas de la 0.37.0:

- **La etiqueta de estado lleva icono:** una marca verde en "Listo", un reloj de espera en "Lanzando...", un triángulo de alerta en "Sin Símbolo" y una cruz roja en "falta maná" y "No se puede". Son texturas estándar del juego.
- **La barra de maná muestra el máximo** cuando no hay nada pendiente ("Maná: 316 / 6000"), para que el relleno tenga una escala. Con algo pendiente sigue mostrando "Maná: 705 / necesitás ~474".

## 0.37.0 - 2026-12-10

Segundo paso del rediseño de la pestaña Buffear (a partir de capturas de la 0.36.1):

- **Barra de recursos abajo.** A la izquierda, el icono del Símbolo de Reyes con su cantidad. En el centro, una barra de maná: el relleno es tu maná y una marca dorada indica lo que cuesta terminar el plan (el relleno se pone rojo si no alcanza). A la derecha, el estado de combate. Antes eran tres textos sueltos del mismo tamaño.
- **La barra de maná ya no desaparece.** Antes solo se veía mientras quedaba algo por castear, así que al pasar a "Lanzando..." o "Todo cubierto" la parte de abajo cambiaba de forma. Ahora siempre está (con "Maná: 1715" cuando no hay nada pendiente), y solo se oculta si el juego no informa maná.
- **Filas de cobertura con barra de progreso.** Cada clase muestra: nombre, icono y nombre de la bendición, una barra con cuántos la tienen, el contador "n/total" y el estado o el tiempo restante. Es igual en todos los estados, también cuando todo está cubierto (antes la fila quedaba con huecos y sin barra). La barra era parte del diseño original pero nunca se mostraba.

## 0.36.1 - 2026-12-10

Arreglos de diseño a partir de una captura de la 0.36.0:

- **El maná ya no se pisa con "Fuera de combate".** Los dos textos estaban anclados en la misma esquina inferior derecha y se encimaban. Ahora el maná va centrado abajo, entre los Símbolos (izquierda) y el estado de combate (derecha).
- **La etiqueta de estado va centrada** bajo la línea de detalle, alineada con el título, en vez de pegada bajo el icono.
- **Sin encabezado "Cobertura" sobre una lista vacía.** La lista omite la clase que ya se muestra arriba; con una sola clase en el plan quedaba el título y el contador sin nada debajo.

## 0.36.0 - 2026-12-10

Primer paso del rediseño de la pestaña Buffear:

- **Etiqueta de estado con color.** Una pastilla junto al botón dice en qué estado está la tarea: verde "Listo", dorado "Lanzando...", naranja "Sin Símbolo de Reyes" (con cuántas clases esperan, o "bendición menor" si se usará la menor), rojo "falta maná (500/1000)" o "No se puede: …", y gris "Solo ver" si no eres paladín. La línea de detalle queda solo para el objetivo y los números ("2 de Guerrero sin buff · objetivo Raider3").
- **El botón Castear no desaparece.** Es más grande (170×34) y, cuando no hay nada que castear, queda en pantalla atenuado y con su texto ("Castear", o "Nada que castear" si todo está cubierto), en vez de ocultarse y hacer saltar la tarjeta. El motivo lo da la etiqueta. Se actualiza solo fuera de combate, y ya no se oculta en combate.
- Sin cambios en la lógica de a quién y qué se bendice.

## 0.35.0 - 2026-12-09

- **El addon ahora tiene en cuenta tu maná.** Buffear una raid de 25 con bendiciones mayores gasta mucho maná, y antes el botón Castear se ofrecía igual aunque no alcanzara (el cast fallaba con "no tienes suficiente maná").
- Si el siguiente cast cuesta más maná del que tienes, el botón no se arma y la tarea pasa detrás de las que sí puedes hacer, con el motivo **"falta maná (500/1000)"**. En cuanto recuperas maná, el botón vuelve solo.
- En la esquina inferior derecha de la pestaña Buffear aparece una línea **"Maná: 2500 / necesitás ~5000"**: tu maná frente a una estimación de lo que cuesta terminar todo lo pendiente (en rojo si no alcanza).
- El costo sale del propio juego para cada hechizo. Es una estimación: no incluye lo que recuperes mientras bufeas ni las bendiciones que otro paladín ya cubra. Si el juego no informa el costo, la función simplemente no actúa.
- Sin cambios en el resto del uso normal.

## 0.34.2 - 2026-12-09

Arreglos a partir de lo que notó un usuario con varias clases en el plan:

- **El botón Castear ya no repite la misma clase.** Antes seguía apuntando a la clase recién buffeada hasta el siguiente refresco (1 s) y la bendición tarda en aparecer, así que pulsarlo seguido volvía a castear lo mismo y gastaba maná y un Símbolo. Ahora, al pulsarlo, esa clase queda "en curso" unos 2,5 s: el botón pasa enseguida a la siguiente y muestra "Lanzando...". Si el cast no llegó a hacerse, la clase vuelve a ofrecerse.
- **Quedarse sin Símbolos ya no "bloquea" el botón.** Antes se mostraba primero una clase que necesitaba bendición mayor y no se podía hacer, y las demás (por ejemplo, clases con un solo jugador, que pueden recibir la bendición menor) quedaban ocultas. Ahora primero van las que sí se pueden hacer, y solo al final aparece el aviso de falta de Símbolos. Si hay varias clases esperando, dice cuántas ("Sin Símbolo de Reyes · 3 clases esperando").
- **La bendición menor ya no se ofrece una y otra vez al mismo jugador.** Como una bendición menor no cuenta como cubierta, el addon la volvía a ofrecer sin parar. Ahora se elige primero a quien no tiene ninguna bendición de ese tipo y, si todos los que faltan ya tienen la menor, se pasa a la siguiente tarea.
- Sin cambios en el resto del uso normal.

## 0.34.1 - 2026-12-09

- **Corregido: "BuffBless could not build its window"** (la ventana no se abría y los comandos decían "The window is not available"). Causa: el HUD y la construcción de la ventana leían tus datos guardados antes de que el juego los cargara (`attempt to index global 'BuffBlessCharDB'`). Ahora hay una tabla provisoria hasta que el juego carga los datos; al cargarlos se usan los del personaje o, si es la primera vez, se migran los de la cuenta.
- **Corregido: el error real quedaba tapado.** El addon le pasaba el error al manejador de errores del juego en un momento en que este falla (`Blizzard_DebugTools.lua: bad argument #6 to 'format'`), y ese fallo reemplazaba al error original. Ahora el error real se guarda primero y se reporta después.
- Si instalas a mano, copia **todos** los archivos de la carpeta `BuffBless`.

## 0.34.0 - 2026-12-09

- **Nuevo: se sabe cuándo se perdió una bendición.** El addon ahora escucha el registro de combate para las bendiciones (`SPELL_AURA_APPLIED`, `SPELL_AURA_REFRESH` y `SPELL_AURA_REMOVED`) y guarda el momento exacto en que a un jugador se le quitó una.
- En la pestaña Raid y en `/buffbless missing`, el motivo ahora distingue **venció** (se quitó al terminar su duración) de **se perdió hace 0:45** (se quitó antes: dispel, cancelada, reemplazada). Antes solo se adivinaba por el tiempo restante.
- Cada evento también marca al jugador para volver a revisarlo enseguida.
- Quién tiene qué buff sigue saliendo de la revisión de buffs: el registro de combate solo llega a los jugadores cercanos, así que sin esos eventos todo funciona como antes.
- Sin cambios en el resto del uso normal.

## 0.33.0 - 2026-12-09

- **El addon ahora está en inglés y en español.** Los clientes esES y esMX lo ven en español (igual que antes); cualquier otro cliente lo ve en inglés. Antes todos veían la interfaz en español.
- Se tradujo todo: pestañas, HUD, tooltips, mensajes de estado, motivos ("desconectado", "fuera de rango", …) y la salida de los comandos de chat, que antes estaba en inglés aun con el cliente en español.
- Los nombres de bendiciones y de clases siguen el idioma. Los comandos se escriben igual (`/buffbless assign kings warrior`).
- Los mensajes de error de diagnóstico de la ventana quedan en inglés a propósito, para poder reportarlos.
- Los textos viven en `Locales.lua`; para sumar otro idioma basta con copiar el bloque de español y traducirlo.
- Si instalas a mano, copia **todos** los archivos de la carpeta `BuffBless`, incluido el nuevo `Locales.lua` (el ZIP ya los trae).

## 0.32.0 - 2026-12-09

- **Los datos ahora se guardan por personaje**, no por cuenta: el plan de bendiciones, las excepciones, la posición del HUD, del minimapa y de la ventana son independientes en cada personaje.
- **No pierdes nada al actualizar:** la primera vez que entra cada personaje, recibe una copia de lo que tenías guardado hasta ahora. Los datos viejos no se modifican, así que tus otros personajes también heredan lo mismo cuando entren por primera vez.
- `/buffbless reset confirm` solo borra el plan y las excepciones del personaje actual.
- Archivo nuevo de datos: `WTF\Account\<cuenta>\<reino>\<personaje>\SavedVariables\BuffBless.lua`. El archivo de cuenta anterior se conserva como respaldo.
- Si instalas a mano, copia **todos** los archivos de la carpeta `BuffBless` (el ZIP ya los trae).

## 0.31.31 - 2026-12-09

- Quién está desconectado ya no se consulta jugador por jugador en cada revisión: se actualiza cuando el juego avisa que el grupo cambió (incluido cuando alguien se desconecta o vuelve, también en grupos de 5) y, como red de seguridad, como máximo cada 5 segundos.
- Se dejó de calcular "muerto" en la lista del grupo, porque nada del addon lo usaba. No se escucha `UNIT_HEALTH`: dispara constantemente en combate y habría costado más de lo que ahorra.
- Sin cambios visibles en el uso normal. En el peor caso, un cambio de conectado/desconectado que el juego no avise tarda hasta 5 segundos en verse.

## 0.31.30 - 2026-12-09

- La lista del grupo (quién está, su clase y su unidad) ya no se vuelve a armar desde cero en cada revisión: se guarda y solo se reconstruye cuando el juego avisa que el grupo cambió, cuando cambia la cantidad de miembros y en cada revisión completa (cada 10 s).
- Muerto y desconectado se siguen consultando en vivo, así que se actualizan igual que antes.
- Menos trabajo y menos basura en memoria por segundo en raids grandes.
- Sin cambios visibles en el uso normal.

## 0.31.29 - 2026-12-09

- El addon ya no revisa los buffs de todo el raid cada segundo: ahora escucha cuándo cambian las auras de un jugador (`UNIT_AURA`) y solo vuelve a revisar a ese jugador. Menos trabajo por segundo en raids de 25 y 40.
- Por seguridad se sigue haciendo una revisión completa cada 10 segundos, cuando cambia el grupo y al forzar un escaneo, así que nada se queda desactualizado aunque el juego no avise de un cambio.
- Idea tomada de cómo trabaja Grid2 (rango, muertos y desconectados no cambian en esta versión).
- Sin cambios visibles en el uso normal.

## 0.31.28 - 2026-12-08

- Si la ventana del addon llegara a fallar al construirse, ahora se ve claro: aparece el error de Lua normal (con archivo y línea), un aviso en el chat, y los comandos de ventana explican el problema en vez de abrir una ventana vacía. Los comandos que no usan la ventana (`help`, `assign`, etc.) siguen funcionando.
- Se quitó código de protección innecesario alrededor de las consultas de rango.
- Sin cambios visibles en el uso normal.

## 0.31.27 - 2026-12-08

- Limpieza interna: la interfaz, que era un archivo de ~2500 líneas, ahora está dividida en `Window`, `Hud`, un archivo por pestaña (`PageBuffear`, `PagePlan`, `PageRaid`, `PageCredits`), `Commands` y `BuffBless` (que arma todo).
- Sin cambios visibles: se verificó que todas las llamadas a la interfaz y los resultados son idénticos antes y después.
- Si instalás a mano, copiá **todos** los archivos de la carpeta `BuffBless` (el ZIP ya los trae).

## 0.31.26 - 2026-12-08

- Limpieza interna grande: el código, que estaba todo en un solo archivo de ~3000 líneas, ahora está dividido en `Core`, `Scan`, `Coverage`, `Sync` y `BuffBless` (interfaz y comandos), cargados en ese orden.
- Sin cambios visibles: se verificó que todas las llamadas a la interfaz y los resultados son idénticos antes y después.
- Si instalás a mano, copiá **todos** los archivos de la carpeta `BuffBless` (el ZIP ya los trae).

## 0.31.25 - 2026-12-08

- Limpieza interna: el código que arma los iconos y colores de clase, las celdas de bendiciones y los colores dorado/gris estaba repetido en varios lugares; ahora vive en funciones compartidas. Aspecto y comportamiento idénticos (se verificó comparando todas las llamadas a la interfaz antes y después).

## 0.31.24 - 2026-12-08

- Limpieza interna: el estilo de cajas y bordes que se repetía seis veces ahora está en una sola función. Aspecto idéntico (se verificó comparando todos los estilos antes y después).

## 0.31.23 - 2026-12-08

- La configuración guardada ahora se prepara cuando el juego termina de cargar tus datos (`ADDON_LOADED`), no antes: ya no existe una configuración "temporal" que el juego descartaba.
- Se limpian del archivo guardado claves viejas que ya nadie usaba.
- Sin cambios visibles para el usuario.

## 0.31.22 - 2026-12-08

- La sincronización entre paladines ahora funciona dentro de campos de batalla (se usa el canal de BG en vez de RAID).
- Si otro paladín reinstala o reinicia el addon, ya no se lo ignora hasta que caduque su registro anterior: se acepta de nuevo en cuanto deja de llegar lo viejo.
- Los registros caducados de otros paladines se limpian con cada mensaje recibido, no solo al mirar la pestaña Raid.
- Se simplificó el mensaje de sincronización (el contador de excepciones ya no se guarda; se sigue enviando para ser compatible con versiones anteriores).

## 0.31.21 - 2026-12-08

- Limpieza interna: se eliminó código de interfaz que no se usaba (un fondo que se pisaba enseguida, una marca de "moviendo" que nadie leía y un texto de resumen que siempre estaba oculto).
- Sin cambios visibles para el usuario.

## 0.31.20 - 2026-12-08

- Se arregló una ruta de textura mal escrita (barras `\` sin duplicar) que dejaba sin icono a los jugadores de clase desconocida en la pestaña Raid (apareció en 0.31.18).
- Limpieza interna: código sin usar eliminado y variables sobrantes ordenadas.
- Se agregó verificación automática (luacheck y las pruebas) en cada cambio del repositorio.

## 0.31.19 - 2026-12-08

- Se quitó el atajo `/bb` agregado en 0.31.18: pertenece a otro addon (buscador de mazmorras) y pisaba su comando. Los atajos de BuffBless son `/buffbless` y `/bbl`.

## 0.31.18 - 2026-12-08

- La pestaña Raid ahora tiene scroll y muestra a todos los pendientes y todos los paladines (antes cortaba en 8 y 6).
- `/buffbless clear` y `/buffbless reset` piden confirmación (`/buffbless clear confirm`, `/buffbless reset confirm`). `reset` ya no pierde la posición del HUD, del minimapa ni de la ventana.
- La ventana se cierra con ESC y recuerda dónde la dejaste (`/buffbless resetpos` la vuelve al centro).
- El icono del minimapa arranca en un ángulo razonable por defecto.
- Ahora funciona el atajo `/bb`.

## 0.31.17 - 2026-12-08

- Se quitó la música y la imagen de la pestaña Créditos: el addon pesa mucho menos (de ~1,8 MB a ~0,7 MB comprimido).
- Créditos ahora muestra solo el nombre, la versión y el autor.
- Desaparecen de paso los problemas del reproductor (pisaba la música de zona y podía dejar el volumen de música cambiado).

## 0.31.16 - 2026-12-07

- Las excepciones de "buff menor" (`/buffbless normal`) ya no quedan guardadas para siempre; se limpian solas si hace más de un día que no jugás con esa persona.
- Seguridad: ya no se acepta información de sincronización de alguien que no esté en tu grupo/raid actual.
- La sincronización entre paladines dejó de guardarse en el archivo de la cuenta entre sesiones (no tenía sentido y podía hacer que datos viejos no se limpiaran bien).

## 0.31.15 - 2026-12-07

- El icono del minimapa ya no "se olvida" dónde lo dejaste al volver a entrar al juego (el HUD ya lo hacía bien; ahora el minimapa también).
- `/buffbless range` ya no dice "error" cuando en realidad el resultado es simplemente "false".

## 0.31.14 - 2026-12-07

- "Usar último plan" ahora sí restaura el plan de antes de empezar a tocar nada, no el paso anterior al último click en "A todas".
- El panel de Excepciones ya soporta las 40 personas que puede tener un raid en 3.3.5a (antes el cupo era 30, sin aviso).

## 0.31.13 - 2026-12-07

- La tecla asignada a "Castear Buffear" ya no puede castear con datos viejos si cerrás la ventana del addon; ahora se mantiene actualizada todo el tiempo, no solo con la pestaña Buffear abierta.
- Las pestañas Buffear y Raid ya no se contradicen: si a alguien le falta la bendición mayor pero tiene la menor, ambas lo muestran como pendiente.

## 0.31.12 - 2026-12-07

- El número de versión que ves en el addon ahora sale directo del instalador, no de un valor copiado a mano (menos riesgo de que quede desactualizado).
- Se sacó un evento que no existe en 3.3.5a y no hacía nada.

## 0.31.11 - 2026-12-07

- Limpieza interna: se sacó código que no se usaba (`FormatAssignments`, `CountConflicts`) y se unificaron dos listas internas que guardaban exactamente lo mismo (`mine`/`assign`), para que no puedan desincronizarse en el futuro.
- Sin cambios para el usuario; es mantenimiento de código.

## 0.31.10 - 2026-12-07

- Menos trabajo innecesario en la pestaña Buffear: se dejó de recalcular el nombre del hechizo y de volver a contar los Símbolos de Reyes cuando ya se tenían esos datos.
- Se corrigió el número de versión que se mostraba en el título de la ventana y en Créditos (había quedado desactualizado desde 0.31.6).

## 0.31.9 - 2026-12-07

- Se arregló un bug donde mover el HUD o el icono del minimapa casi al mismo tiempo que se actualizaba la pestaña Buffear podía dejar el HUD "trabado" (ignoraba el siguiente click).
- La causa era que dos acciones diferidas a "el próximo frame" competían por un solo lugar y una pisaba a la otra; ahora se encolan y se ejecutan todas.

## 0.31.8 - 2026-12-07

- `BuffBlessLastSeen` (registro de "cuándo vi este buff por última vez") crecía sin límite durante toda la sesión.
- Ahora se poda automáticamente (igual que ya hacía la sincronización con otros paladines), sin afectar la detección de "vencido" / "se perdió".

## 0.31.7 - 2026-12-07

- Se restauraron `NormalizeToken`, `ResolveBuff`, `ResolveClass` y `FindPlayer`, funciones que faltaban desde que se quitó la UI vieja.
- `/buffbless` y `/bbl` tiraban error de Lua y no respondían a ningún subcomando (`assign`, `normal`, `hud`, etc.); ahora funcionan de nuevo.

## 0.31.6 - 2026-12-06

- Se quitaron de Créditos las líneas **Arte**, **Música** e **Inspirado**.
- Los botones Reproducir/Detener subieron y el estado quedó más compacto.

## 0.31.5 - 2026-12-06

- La imagen de Créditos se carga **solo al abrir esa pestaña**.
- El MP3 no se carga ni decodifica hasta pulsar **Reproducir**.
- Sin música y sin Créditos abiertos, no hay costo de audio ni de textura.

## 0.31.4 - 2026-12-06

- Tema recompuesto más **melancólico**, con aire de Blade Runner:
  - tempo lento, D menor;
  - pad de sierras detuneadas;
  - bajo profundo, arpegio espaciado y delay;
  - lluvia y relojes mecánicos.
- Sigue siendo MP3 estéreo 44.1 kHz / 128 kbps.

## 0.31.3 - 2026-12-06

- Tema nuevo estilo **steampunk/MIDI**: caja de música, bajo mecánico y percusión de reloj.
- MP3 **estéreo, 44.1 kHz, 128 kbps**, 549 KB.
- Si el volumen de música está en 0, se sube temporalmente para reproducir y se restaura al detener.
- `PlayMusic` en loop; `StopMusic` detiene de verdad.

## 0.31.2 - 2026-12-06

- MP3 recodificado a **44.1 kHz**, formato MPEG-1, para que `PlayMusic` lo reproduzca en 3.3.5.
- `PlayMusic` reproduce en loop y `StopMusic` lo detiene.
- El MP3 anterior a 22.05 kHz no sonaba en el cliente.

## 0.31.1 - 2026-12-06

- Autor de créditos: **Felposo**.
- La música pasó de WAV a **MP3 de 64 kbps** (223 KB).
- **Reproducir** usa `PlayMusic`, así que no se superpone si hacés click varias veces.
- **Detener** ahora corta el audio de verdad con `StopMusic`.

## 0.31.0 - 2026-12-06

- Nueva pestaña **Créditos**:
  - imagen del tauren en `Media/credits.tga`;
  - autor, versión y notas;
  - chiptune original en `Media/chiptune.wav`;
  - botones **Reproducir** y **Detener**.
- La música se detiene al cerrar la ventana o cambiar de pestaña.

## 0.30.0 - 2026-12-06

- **Raid observacional**, sin depender de que otros tengan el addon:
  - detecta todos los paladines de la raid;
  - hasta **6 paladines** visibles, sin el límite de 3;
  - los paladines sin addon muestran qué bendiciones han casteado, según el caster del buff;
  - los que sí tienen addon muestran su plan;
  - el jugador propio muestra su plan.
- Encabezado aclara que los paladines sin addon se detectan por sus buffs.
- Pendientes sigue mostrando el motivo de cada faltante.

## 0.29.3 - 2026-12-06

- Click izquierdo en el HUD ahora **abre o cierra** la ventana.
- Si Buffear ya está abierta, el click la oculta.

## 0.29.2 - 2026-12-06

- HUD con **borde plano de 1 px**, sin el marco de diálogo que parecía tubos.
- Altura reducida a **24 px**.
- Se mantienen los colores de estado: rojo, ámbar, verde y gris.

## 0.29.1 - 2026-12-06

- **Click derecho en el icono del minimapa** vuelve a funcionar para mostrar u ocultar el HUD.
- El HUD se puede **arrastrar con click izquierdo** otra vez, sin Mayús.
- Se evita que el arrastre cuente como click y abra la ventana.

## 0.29.0 - 2026-12-06

- **HUD compacto de 24 px**:
  - `Buffs · falta N` con borde rojo;
  - `Buffs · 1:42` con borde ámbar si está por vencer;
  - `Buffs · OK` si todo está cubierto;
  - `Buffs` en combate.
- Click izquierdo abre **Buffear**; click derecho oculta.
- **X** para cerrar el HUD.
- **Mayús + arrastrar** para moverlo.
- **Icono en el minimapa**, estilo Grid:
  - click izquierdo abre Buffear;
  - click derecho muestra/oculta el HUD;
  - arrastrar lo mueve alrededor del minimapa.
- El HUD ya no castea; el casteo queda solo en Buffear.

## 0.28.1 - 2026-12-05

- Se restauraron los **iconos de clase** en Mi plan.
- Se quitaron los cuadros de color.

## 0.28.0 - 2026-12-05

- **Mi plan renovado**:
  - una sola línea de ayuda;
  - encabezados de columna (`Reyes`, `Poder`, `Sabid.`, `Salvag.`);
  - columna **Elegida** con el nombre en dorado;
  - nombre de clase con su color y cuadro de color como icono;
  - clase sin jugadores atenuada;
  - **A todas** resalta la última usada;
  - pie con **Excepciones** y **Listo** más grande y dorado.

## 0.27.14 - 2026-12-05

- La pestaña **Mi parte** ahora se llama **Buffear**.
- También se renombraron:
  - **Cobertura de Buffear**;
  - **Abrir Buffear** en el HUD;
  - **Castear Buffear** en Key Bindings.

## 0.27.13 - 2026-12-05

- El primer frame de **Castear** espera a que la ventana termine de recalcular su posición.
- Se evita el instante en que aparecía en la posición vieja al volver de **Mi plan**.
- No hay parpadeo en las actualizaciones normales.

## 0.27.12 - 2026-12-05

- Castear se posiciona **antes** de mostrarse, no después.
- Al volver de **Mi plan** a **Mi parte**, el botón ya no aparece un instante en la posición vieja.

## 0.27.11 - 2026-12-05

- El botón **Castear** ya no aparece sobre **Mi plan** al mover la ventana.
- La actualización de Mi parte solo corre si esa pestaña está visible.

## 0.27.10 - 2026-12-05

- Mientras arrastrás la ventana, **Castear sigue a la tarjeta** en tiempo real.
- Ya no se oculta ni queda pegado: se recalcula la posición en cada frame del arrastre.

## 0.27.9 - 2026-12-05

- Al arrastrar la ventana se oculta **castHost**, no solo el botón.
- Al soltar se vuelve a mostrar y se recalcula la posición.
- Esto evita que Castear quede flotando en la posición anterior.

## 0.27.8 - 2026-12-05

- Al mover la ventana, **Castear** se oculta durante el arrastre y reaparece en la nueva posición al soltar.
- Se evita que quede pegado en la posición anterior esperando la actualización de 1 segundo.

## 0.27.7 - 2026-12-05

- Corregido el **Castear flotante** al cerrar la ventana en combate:
  - al terminar el combate, si la ventana está cerrada, se ocultan el botón y `castHost`;
  - el state driver volvía a mostrar `castHost` al salir de combate aunque la ventana estuviera cerrada.

## 0.27.6 - 2026-12-05

- **Cerrar la ventana en combate**:
  - el botón Castear dejó de estar anclado a la ventana;
  - ahora se posiciona sobre `castHost`/`UIParent`;
  - eso evita que la ventana quede protegida por el botón seguro.
- La posición se actualiza al mover la ventana.

## 0.27.5 - 2026-12-05

- Se eliminó la línea blanca de **“Cubiertas: …”** también cuando falta una clase.
- Las clases cubiertas ahora se muestran como filas, igual que las pendientes:
  - nombre de clase, icono, bendición y tiempo a la derecha;
  - sin texto corrido.
- La lista contiene todas las clases presentes menos la de la tarjeta principal.

## 0.27.4 - 2026-12-05

- Estado **Todo cubierto** rediseñado:
  - tarjeta verde con “Todo cubierto” y la próxima expiración;
  - botón desactivado **Nada que castear**;
  - una fila por clase con su color, icono, nombre y tiempo;
  - orden por vencimiento y color del tiempo según urgencia;
  - se eliminó la línea blanca de “Cubiertas: …”.
- La ventana se ajusta a la cantidad de filas.

## 0.27.3 - 2026-12-05

- **Una sola lista** en Mi parte:
  - se eliminaron las filas secundarias de tareas;
  - la tarjeta principal ya no se repite en la lista;
  - las clases cubiertas se resumen en una línea;
  - solo se listan clases pendientes o bloqueadas.
- Sin barras de progreso; filas de **24 px**.
- La ventana se achica bastante en raid.

## 0.27.2 - 2026-12-05

- En no-paladín se sigue viendo **toda la interfaz** para probar el diseño:
  - tareas, cobertura, símbolos y pie;
  - sin botón de casteo;
  - la tarjeta principal aclara **Solo consulta**;
  - el pie muestra **Solo consulta**.
- Ya no se oculta la ventana ni se reemplaza por un mensaje.

## 0.27.1 - 2026-12-05

- **Modo consulta en personajes que no son paladín**:
  - no muestra tareas de casteo;
  - no dice “no conocés Reyes”;
  - Mi parte muestra “Este personaje no es paladín”;
  - Mi plan y Raid siguen disponibles;
  - el HUD muestra “Solo consulta · no paladín”.
- Se mantiene `IsSpellKnown` para paladines; no se usa `GetSpellInfo` como detección de hechizo aprendido.

## 0.27.0 - 2026-12-05

- **Cobertura nueva por filas**:
  - una fila por clase presente;
  - nombre de clase con su color;
  - bendición, barra de progreso, `2/3` y estado (`Falta 1`, `Vence en 1:42`, `Bloqueado`);
  - orden por urgencia: falta, luego por vencer, luego cubierto;
  - tooltip con nombres de quienes faltan o tienen el buff.
- **Mi parte crece o se achica** según las filas; Mi plan y Raid mantienen su tamaño.
- **Castear** centrado en la tarjeta y muestra la tecla asignada.
- Fondo más opaco.
- Se quitó el subtítulo de Mi parte.
- Símbolos abajo a la izquierda, sin icono.

## 0.26.11 - 2026-12-05

- Alineados **Símbolos**, resumen de cobertura y **Fuera de combate** en la misma línea del pie.
- **Símbolos** queda a la izquierda con el mismo margen; sin icono.
- Separadores más neutros.

## 0.26.10 - 2026-12-05

- **Separadores** sutiles entre la lista de tareas, Cobertura y el pie.
- **Símbolos** ahora va abajo a la izquierda, sin icono.
- El resumen de clases cubiertas quedó centrado en el pie.

## 0.26.9 - 2026-12-05

- **Mi parte** muestra **Símbolos: N** abajo, con icono y color:
  - rojo en 0;
  - naranja con menos de 5;
  - verde con 5 o más.
- Cuando falta el símbolo, la tarjeta muestra **SIN SÍMBOLO**, el detalle en naranja y el botón con borde rojo.
- Así se distingue de un casteo menor normal.

## 0.26.8 - 2026-12-05

- **Sin Símbolo de Reyes**:
  - avisa y no ofrece la mayor;
  - si falta uno solo, ofrece **Castear menor**;
  - si faltan varios, bloquea para no dejar media clase sin buff.
- **Mayor vs menor**:
  - la cobertura solo cuenta la **mayor**;
  - si alguien tiene la menor, se muestra **“con menor”** y sigue pendiente;
  - esas personas pueden ser objetivo de la mayor.

## 0.26.7 - 2026-12-05

- **Cobertura** queda solo como información: se quitó el click que abría Mi plan.
- Las celdas siguen mostrando tooltip.

## 0.26.6 - 2026-12-05

- Las celdas de **Cobertura** se centran según cuántas clases hay.
- Con una sola clase, la celda queda centrada en vez de pegada a la izquierda.

## 0.26.5 - 2026-12-05

- La tira de **Cobertura** muestra solo las clases que existen en el grupo/banda.
- Si una clase no está presente, su celda desaparece en vez de decir “sin grupo”.
- Se reacomodan las celdas visibles, hasta 5 por fila.

## 0.26.4 - 2026-12-05

- Corregido el error de la tira de Cobertura: las celdas se creaban como `Frame`, pero usaban `OnClick`; ahora son `Button`.
- Esto arregla el **Error UI**, el **Sin datos** del HUD y el botón **Abrir Mi parte**.

## 0.26.3 - 2026-12-05

- **Abrir Mi parte** del HUD ahora responde al click; antes el botón de abajo bloqueaba el click.
- El HUD muestra **Error UI** si la interfaz no termina de cargar.
- Se fuerza una actualización del HUD al terminar de crear la interfaz.

## 0.26.2 - 2026-12-05

- **Mi parte** usa el espacio inferior para una tira de **Cobertura**:
  - una celda por clase;
  - icono de clase y de bendición;
  - cubierto / falta / bloqueado / sin plan;
  - click abre **Mi plan**.
- También se actualiza cuando está todo cubierto.

## 0.26.1 - 2026-12-05

- Restauradas las tablas de nombres e iconos de clase que usaban las tres pestañas.
- Corregidos textos con acentos después de la limpieza.

## 0.26.0 - 2026-12-05

- Limpieza grande: eliminadas las páginas viejas.
  - Buffs
  - Mayores
  - Faltantes
  - Normales
  - Rebuff
  - Paladines
  - Buffeadores
- Eliminados sus botones de casteo, refrescos y ventanas ocultas.
- `/buffbless planchat` ya no existe.
- El addon queda solo con **Mi parte**, **Mi plan**, **Raid** y **HUD**.
- Archivo reducido de ~4.350 a ~2.000 líneas.

## 0.25.16 - 2026-12-05

- Limpieza: eliminado el código del **Tablero viejo** y su botón de casteo.
- `/buffbless board` sigue abriendo **Mi parte**.

## 0.25.15 - 2026-12-05

- Los muertos se detectan con `UnitIsDeadOrGhost`, no con el campo `isDead` de la raid.
- Ahora “muerto en rango” bloquea la tarea y no ofrece Castear.

## 0.25.14 - 2026-12-05

- Las excepciones **Menores** también bloquean si el jugador está desconectado.

## 0.25.13 - 2026-12-05

- Los desconectados vuelven a aparecer en la interfaz, pero como bloqueados:
  - “No se puede: Linkfix desconectado”;
  - no cuentan como cubiertos;
  - no se puede castear sobre ellos.
- Raid también los muestra como pendientes.

## 0.25.12 - 2026-12-05

- El feedback de rango ahora incluye el nombre:
  - “No se puede: Linkfix fuera de rango”;
  - “Linkfix muerto”;
  - si hay varios, lista hasta dos y “N más”.

## 0.25.11 - 2026-12-05

- Rango: se agrega `UnitIsVisible` como señal de “no está visible / no llega”, igual que Grid.
- `/buffbless range` ahora imprime también `visible`.

## 0.25.10 - 2026-12-05

- Rango: ahora se consulta primero `IsSpellInRange` de la bendición; si dice fuera, se marca fuera aunque `UnitInRange` diga lo contrario.
- Esto debería coincidir mejor con Grid en objetivos lejanos.

## 0.25.9 - 2026-12-05

- Rango corregido: el fallback usa el hechizo de la bendición, no el ID del buff.
- Mi parte muestra si hay muertos o gente fuera de rango.
- Las tareas bloqueadas se ven atenuadas y con el motivo.
- El objetivo principal se marca en rojo si no se puede castear.

## 0.25.8 - 2026-12-05

- El botón **Castear** de Mi parte ahora queda por encima de la ventana.
- Si no conocés la versión mayor, usa la **menor de 10 min** y lo avisa.
- Si no conocés ninguna, muestra el motivo en vez de ocultar el botón sin explicación.

## 0.25.7 - 2026-12-05

- Raid más legible:
  - icono de clase al lado del jugador;
  - icono de la bendición;
  - contador de pendientes y “Mostrando X de Y”.

## 0.25.6 - 2026-12-05

- Binding **Castear Mi parte** en Key Bindings > BuffBless.
- Sin tecla por defecto; el usuario la asigna.
- El tooltip del botón Castear lo explica.

## 0.25.5 - 2026-12-05

- En la lista de **Menores**, cada jugador muestra el icono de su clase al lado del nombre.

## 0.25.4 - 2026-12-05

- “Normales” pasa a llamarse **Menores** en toda la interfaz nueva:
  - botón **Menores**;
  - panel **Buffs menores (10 min)**;
  - textos de Mi parte y HUD.

## 0.25.3 - 2026-12-05

- **Normales** dentro de Mi plan:
  - botón “Normales” con lista de jugadores;
  - una bendición normal de 10 min por jugador;
  - se muestran en Mi parte, el HUD y el casteo;
  - se limpian con “Limpiar”.
- Aviso: una bendición mayor pisa la normal.

## 0.25.2 - 2026-12-05

- Reemplazada la flecha `→` por “a”, porque la fuente de WoW 3.3.5 la mostraba como un símbolo raro.
- Ahora se lee “Reyes a Paladín”.

## 0.25.1 - 2026-12-05

- HUD nuevo y compacto:
  - “Todo cubierto” con próximo vencimiento;
  - acción pendiente con objetivo;
  - “En combate” cuando corresponde;
  - click abre Mi parte.
- El HUD usa las tareas de Mi parte, no el resumen viejo.

## 0.25.0 - 2026-12-05

- Nueva estructura de **3 pestañas**: Mi parte, Mi plan y Raid.
- **Mi parte**: lista de tareas personales, acción principal, casteo fuera de combate y resumen de lo cubierto.
- **Mi plan**: 10 clases × 4 bendiciones, carga rápida con “A todas” y “Usar último plan”.
- **Raid**: pendientes y plan de cada paladín, solo consulta.
- El plan personal (`mine`) pasa a ser la fuente principal; se migra desde el plan anterior.
- El Tablero anterior queda fuera de la navegación.

## 0.24.7 - 2026-12-05

- El Tablero tiene botón **Castear** para la próxima acción.
- Busca un jugador de la clase que no tenga el buff y lo castea fuera de combate.
- Si no hay objetivo en rango, lo indica.

## 0.24.6 - 2026-12-05

- La celda seleccionada ahora ilumina el icono con `ButtonHilight-Square`, además del borde dorado.

## 0.24.5 - 2026-12-05

- Se quitó el modo pincel: era una capa extra que confundía.
- Ahora se hace click directamente en el icono de la bendición dentro de la fila de la clase.
- El Tablero indica el paso en la descripción y abajo.

## 0.24.4 - 2026-12-05

- Se puede pintar haciendo click en toda la fila de la clase, no solo en la celda.
- La fila pintada queda resaltada.
- El Tablero muestra “Pincel: …” mientras hay una bendición seleccionada.

## 0.24.3 - 2026-12-05

- Corregido el click de las cabeceras del Tablero: `UpdateBoard` se declaraba después y el click llamaba a una variable nula.

## 0.24.2 - 2026-12-05

- Tablero con **modo pincel**: elegís una bendición en la cabecera y pintás clases.
- Tiempo restante por celda (`1:42`), con color ámbar/rojo.
- La próxima acción incluye el vencimiento.

## 0.24.1 - 2026-12-05

- El comando `/buffbless board` avisa si el Tablero no se inicializó.
- El Tablero se construye dentro de una función para no cargar el chunk principal con locales.

## 0.24.0 - 2026-12-05

- Prototipo de **Tablero**:
  - plan personal por clase y bendición;
  - cobertura real por clase (2/3, 3/3, etc.);
  - próxima acción personal;
  - sin auto-plan: el jugador carga lo que dijo el raid leader.
- `/buffbless board`.

## 0.23.7 - 2026-12-04

- Descripciones más claras: distinguen **Configuración**, **Vista** y **Acción**.
- Mayores ahora explica que es un plan que se usa después en Buffs/Faltantes/Rebuff.

## 0.23.6 - 2026-12-04

- La descripción de cada pestaña ahora está centrada.
- Textos más explicativos en las 7 pestañas.

## 0.23.5 - 2026-12-04

- Iconos de clase corregidos: se usa `UI-CharacterCreate-Classes` con `CLASS_ICON_TCOORDS`, igual que Grid2.

## 0.23.4 - 2026-12-04

- La pestaña **Mayores** muestra el icono de clase antes del nombre.
- Nombres corregidos con acentos: Paladín, Chamán, Pícaro.

## 0.23.3 - 2026-12-04

- La pestaña **Plan** pasa a llamarse **Mayores**.
- Cada clase ahora muestra las **4 opciones de bendición** alineadas con la fila “Todos”.
- Se selecciona una opción con click; click de nuevo la quita.
- La opción elegida queda con borde dorado y las demás atenuadas.

## 0.23.2 - 2026-12-04

- Plan más legible:
  - nombres de clase en fuente normal y color claro;
  - fondo alternado por fila;
  - más ancho útil (520 px) y botón de bendición alineado a la derecha;
  - descripción de pestaña con más contraste.

## 0.23.1 - 2026-12-04

- Pulido de contenido estilo AtlasLoot:
  - barras de cabecera en cada tabla;
  - highlight de fila al pasar el mouse;
  - “Limpiar” de Normales con botón nativo.
- Las filas de Plan también tienen hover.

## 0.23.0 - 2026-12-04

- Rediseño visual inspirado en AtlasLoot Enhanced:
  - fondo y borde de `UI-DialogBox`;
  - textura de cabecera `UI-DialogBox-Header`;
  - pestañas con `OptionsButtonTemplate` y estado *pushed*;
  - área de contenido negra semitransparente.
- La X quedó arriba a la derecha, como en AtlasLoot.
- Sin cambios funcionales.

## 0.22.6 - 2026-12-03

- Corregido el alcance de `HideAllCastButtons`: antes la X llamaba a una variable distinta y no ocultaba nada.
- Al cerrar la ventana se oculta también el host seguro de casteo.
- Al abrirla se vuelve a mostrar solo si corresponde.

## 0.22.5 - 2026-12-03

- Corregidos los iconos de casteo que quedaban flotando al cerrar Rebuff.
- Las páginas Faltantes/Rebuff dejan de actualizarse cuando la ventana principal está cerrada.
- `UpdateCastButton` oculta el botón si la ventana principal no está visible.

## 0.22.4 - 2026-12-03

- Los jugadores desconectados ya no entran en la lista de objetivos.
- No cuentan para faltantes, Rebuff, HUD ni cantidad de jugadores.
- Se detectan con `online` de `GetRaidRosterInfo` y `UnitIsConnected`.

## 0.22.3 - 2026-12-03

- Los botones de casteo seguros ya no son hijos de la ventana principal.
- Se movieron a un host seguro aparte; en combate se ocultan con un state driver.
- Esto permite cerrar la ventana principal en combate sin el bloqueo de frames protegidos.
- Los botones se ocultan al cambiar de pestaña o cerrar la ventana.

## 0.22.2 - 2026-12-03

- `UnitInRange` vuelve a ser la fuente principal, como en Grid2.
- `IsSpellInRange` solo se usa si `UnitInRange` no devuelve dato.
- Nuevo `/buffbless range` para ver qué responde el servidor por jugador.

## 0.22.1 - 2026-12-03

- Corregida la detección de rango:
  - ya no exige que `UnitInRange` devuelva `checked = true`;
  - `false` se toma como fuera de rango, igual que hace Grid2;
  - se consulta primero `IsSpellInRange` con el buff real (40 yd).

## 0.22.0 - 2026-12-03

- Cada pestaña muestra una descripción de qué hace.
- La descripción cambia al cambiar de pestaña.
- La tabla y las páginas se movieron un poco para dejar lugar a la descripción.
- La ventana pasa a 540 px de alto.

## 0.21.1 - 2026-12-03

- Rebuff y Faltantes detectan fuera de rango con `UnitInRange`.
- Si `UnitInRange` no responde, se usa `IsSpellInRange` con el buff correspondiente.
- El motivo ahora se muestra como **fuera de rango**.

## 0.21.0 - 2026-12-03

- Marco interior común para todas las pestañas.
- La tabla de Buffs ahora mide 520 px y queda centrada, igual que las demás páginas.
- Cabecera de Buffs alineada con los encabezados de Faltantes/Rebuff/Paladines/Buffeadores.
- Columnas de Buffs más compactas para entrar en el mismo ancho.

## 0.20.1 - 2026-12-03

- Corregida la codificación de acentos: **Tú**, **Quién**, **único**, **útil**, **·**.
- Buffeadores resuelve mejor el nombre del caster:
  - por unidad de party/raid;
  - por nombre directo;
  - por GUID si el servidor lo entrega.
- Si un nombre no se puede resolver, ya no muestra un token crudo cuando hay roster.

## 0.20.0 - 2026-12-03

- Fase 3 completa: **Paladines** y **Buffeadores** ahora son páginas.
- Las 7 secciones viven en una sola ventana:
  `Buffs | Plan | Faltantes | Normales | Rebuff | Paladines | Buffeadores`.
- Ya no quedan ventanas separadas; solo el HUD.
- `/buffbless paladins` y `/buffbless buffers` abren su pestaña.
- Se ocultaron títulos, botones y X internos de las páginas.
- El archivo sigue con 180 variables locales.

## 0.19.0 - 2026-12-03

- Fase 2 de pestañas con contenido:
  - **Normales** y **Rebuff** ahora son páginas dentro de la ventana principal;
  - se agregó la pestaña **Rebuff**.
- `/buffbless normals`, `/buffbless rebuff` y el botón **Rebuffear** del HUD abren su pestaña.
- Normales conserva el botón Limpiar; Rebuff ya no tiene botones inferiores.
- Paladines y Buffeadores siguen como ventanas separadas hasta la Fase 3.

## 0.18.0 - 2026-12-03

- Fase 1 de pestañas con contenido:
  - **Plan** y **Faltantes** ahora son páginas dentro de la ventana principal;
  - ya no abren ventanas separadas.
- La tabla de Buffs, Plan y Faltantes comparten la misma ventana y la misma X.
- Los comandos `/buffbless plan` y `/buffbless missing` abren su pestaña.
- Normales, Paladines y Buffeadores siguen como ventanas separadas hasta la Fase 2.

## 0.17.1 - 2026-12-03

- El total de jugadores se muestra al lado de **Jugador**: `Jugador (2)`.
- Se quitó del título para no duplicarlo.

## 0.17.0 - 2026-12-03

- Se eliminó la línea de resumen con pipes.
- El total de jugadores va en el título: `BuffBless 0.17.0 (2)`.
- Cada icono de buff muestra su cantidad al lado.
- Las pestañas subieron para aprovechar el espacio.

## 0.16.1 - 2026-12-03

- Las pestañas ahora son un menú real: fondo oscuro, borde y tab activo.
- **Buffs** queda marcado como activo; el resto abre su ventana.
- Hover dorado en las pestañas.

## 0.16.0 - 2026-12-03

- Rediseño de la ventana principal:
  - **X** arriba a la derecha para cerrar;
  - pestañas arriba: Plan, Faltantes, Normales, Paladines, Buffeadores;
  - se eliminaron los botones rojos inferiores.
- Columnas más anchas y tiempo legible (sin “27:...”).
- Filas de 32 px y tabla que aprovecha todo el alto.
- Las demás ventanas también tienen X y ya no muestran el botón “Cerrar” inferior.

## 0.15.1 - 2026-12-03

- Corregida la alineación de los iconos de cabecera con las celdas (offset del scroll).
- Filas más altas (32 px) para separar nombre, tiempo y badge.
- Tiempo y S/N con más separación.

## 0.15.0 - 2026-12-03

- Escaneo compartido de 1 segundo entre tabla, HUD, Faltantes, Rebuff y Buffeadores.
- La cabecera de la tabla usa los **iconos** de los buffs; tooltip con el nombre.
- Actualizar y `/buffbless scan` fuerzan un escaneo inmediato.

## 0.14.0 - 2026-12-03

- "Santuario" pasa a **Salvaguardia**, el nombre que usa el juego.
- Se eliminó la columna **Rol** y toda la detección de talentos/spec.
- Se eliminó `/buffbless specreset`.

## 0.13.3 - 2026-12-03

- Se dejó de mostrar la especialización (Affli/Destro/Retri/etc.).
- La columna **Rol** ahora muestra solo **Tanque / Healer / DPS**, inferido del árbol de talentos.
- Un brujo aflicción ya no puede aparecer como Destro: todos los brujos son DPS.
- Si el servidor entrega un rol de grupo, ese rol tiene prioridad sobre los talentos.

## 0.13.2 - 2026-12-03

- Fix de carga real: el archivo superaba el límite de **200 variables locales** de Lua 5.1.
- Se pasaron cachés y frames internos a globales con prefijo `BuffBless`.
- La detección de spec sigue igual, pero ya no rompe el addon.

## 0.13.1 - 2026-12-03

- Fix de carga: `INSPECT_TALENT_READY` se registra con `pcall`.
- El escaneo de talentos y la inspección ya no pueden romper la tabla principal.
- Si el servidor no soporta inspección, el addon carga igual y muestra `-`.

## 0.13.0 - 2026-12-03

- Detección de **spec por talentos** para la columna de la tabla principal.
- Muestra Retri, Prot, Holy, Feral, Resto, etc. según el árbol con más puntos.
- Se inspecciona de a un jugador por segundo; el jugador propio se detecta al instante.
- Offline o fuera de rango queda `-`.
- `/buffbless specreset` limpia la caché de specs.

## 0.12.2 - 2026-12-03

- La tabla principal muestra **Rol** al lado del nombre: Tanque, Healer o DPS.
- Se usa `UnitGroupRolesAssigned`; si el jugador no tiene rol asignado, muestra `-`.
- No muestra especialización: un retri aparece como DPS, no como "Retri".

## 0.12.1 - 2026-12-03

- "Casters" pasa a **Buffeadores** en la UI; comando `/buffbless buffers` (alias `casters`).
- Rebuff indica cuando un grupo no se puede castear:
  - `único offline`, `único muerto`, `único fuera de rango`;
  - `todos offline/muertos/fuera de rango`;
  - o `N sin casteo` si hay algunos bloqueados.

## 0.12.0 - 2026-12-03

- Plan: fila **Todos** con los 4 iconos; un clic pone ese superior a las 10 clases.
- Click en el icono ya seleccionado en Todos lo quita de todas.
- Nueva ventana **Casters**: quién tiene puesto cada buff ahora, sin requerir su addon.
- Casters separa superiores y normales, y cuenta jugadores por caster.
- Botón **Casters** en Plan y comando `/buffbless casters`.

## 0.11.0 - 2026-12-03

- Sync de plan entre paladines del grupo/raid por addon messages.
- Ventana **Paladines**: tu plan y el de los demás, normales, última vez y conflictos.
- Botón **Paladines** en Plan y comando `/buffbless paladins`.
- Broadcast al cambiar el plan, al entrar al grupo y cada 30 s.
- Se ignoran mensajes viejos por secuencia; se limpian a los 3 minutos.

## 0.10.2 - 2026-12-03

- HUD compacto 280×82, márgenes parejos de 12 px.
- Botón **Rebuffear** plano (no el botón rojo), 256×20, borde dorado y texto chico.
- Menos espacio muerto entre el resumen y el botón.

## 0.10.1 - 2026-12-03

- HUD más ancho y con botón **Rebuffear** de ancho completo.
- Se quitó el texto redundante "Click para ver por clase".
- Resumen con singular/plural: "1 buff faltante | 1 clase | 0 urgentes".

## 0.10.0 - 2026-12-03

- HUD simplificado: resumen (`sin buff`, `clases`, `urgentes`) y botón **Rebuffear**.
- Nueva ventana **Rebuff** agrupada por clase:
  - superiores: 1 casteo por clase;
  - normales: 1 casteo por jugador.
- Botones seguros de casteo fuera de combate; en combate se ocultan.
- `/buffbless rebuff` abre la ventana.

## 0.9.0 - 2026-12-03

- HUD compacto siempre visible: faltantes, urgentes y los 3 primeros.
- Click en el HUD abre Faltantes.
- Arrastrable desde el título; guarda posición.
- `/buffbless hud` muestra/oculta; el estado persiste.

## 0.8.0 - 2026-12-03

- Botón de casteo por fila en **Faltantes** (`SecureActionButtonTemplate`).
- Castea el superior o el normal según corresponda, fuera de combate.
- En combate los botones se ocultan para no castear con datos viejos.
- Se ocultan para muerto/offline/fuera de rango/not in group.
- Eventos `PLAYER_REGEN_DISABLED`/`ENABLED` actualizan la ventana.

## 0.7.1 - 2026-12-03

- La ventana Normales usa los iconos de las bendiciones **normales** (10 min).
- Faltantes distingue normales con icono normal y etiqueta `(N)`.
- Textos de propósito en Plan, Normales y Faltantes.

## 0.7.0 - 2026-12-03

- Ventana **Normales**: lista de jugadores con 4 iconos por jugador.
- Click en un icono asigna el normal; click en el seleccionado lo quita.
- Botón **Normales** en la ventana principal y comando `/buffbless normals`.
- Refresco automático cada 1 s mientras está abierta.
- Plan, Faltantes y Normales no se superponen.

## 0.6.0 - 2026-12-03

- Ventana **Faltantes** con scroll, resumen y color por motivo.
- Botón **Faltantes** en la ventana principal.
- `/buffbless missing` abre la ventana; `/buffbless missingchat` imprime en chat.
- Refresco automático cada 1 s mientras la ventana está abierta.
- Plan y Faltantes no se superponen; al cerrar vuelve la principal.

## 0.5.0 - 2026-12-03

- Capa de faltantes: compara `assign`/`normal` contra las auras detectadas.
- Motivos: `dead`, `offline`, `out of range`, `expired`, `lost`, `never`, `not in group`.
- `/buffbless missing` imprime la lista ordenada por urgencia.
- Historial `lastSeen` en memoria para distinguir "nunca" de "expiró".

## 0.4.5 - 2026-12-03

- Al abrir Plan desde la ventana principal, la principal se oculta.
- Al cerrar Plan, vuelve la ventana principal.
- `/buffbless plan` funciona como toggle y tampoco deja ventanas superpuestas.

## 0.4.4 - 2026-12-03

- Ventana Plan: slots oscuros con borde en vez de botones rojos.
- Icono de 24 px, "+" cuando está vacío y borde dorado al pasar el mouse.
- Ventana un poco más alta para las filas nuevas.

## 0.4.3 - 2026-12-03

- La ventana Plan muestra el **icono** del buff en vez del texto.
- Tooltip del icono con el nombre y "Click para cambiar".

## 0.4.2 - 2026-12-03

- Fix: `BuffBlessDB.assign` quedaba `nil` con SavedVariables viejas (creadas antes de 0.3.0).
- `EnsureDB()` se ejecuta al cargar, en `ADDON_LOADED`, en `PLAYER_LOGIN`, en comandos y al abrir Plan.

## 0.4.1 - 2026-12-03

- Fix: `/buffbless` volvía a no registrarse porque `CLASS_ORDER` se usaba antes de definirse.
- Fix: cada botón de la ventana Plan captura su propia clase (closure de Lua 5.1).

## 0.4.0 - 2026-12-03

- Ventana **Plan** con las 10 clases.
- Click en una clase cicla: `- -> Kings -> Might -> Wisdom -> Sanctuary -> -`.
- `/buffbless plan` abre la ventana; `/buffbless planchat` imprime el plan.
- Botón **Plan** en la ventana principal.
- `/buffbless dump` para ver las entradas guardadas.

## 0.3.1 - 2026-12-03

- Interfaz de comandos en inglés: `kings`, `might`, `wisdom`, `sanctuary`; clases en inglés.
- Se quitaron los alias en español.
- `clearplan` pasa a `clear`; la salida del plan usa nombres en inglés.

## 0.3.0 - 2026-12-03

- Modelo local de plan: `BuffBlessDB.assign[clase]` y `BuffBlessDB.normal[jugador]`.
- Comandos `/buffbless assign`, `/buffbless normal`, `/buffbless plan`, `/buffbless clearplan`, `/buffbless help`.
- El plan persiste en SavedVariables.
- Los subcomandos desconocidos ya no abren la ventana; muestran ayuda.

## 0.2.5 - 2026-12-03

- El tooltip y `/buffbless debug` resuelven el casteador (`player`, `raidN`, `partyN`) al nombre real.

## 0.2.4 - 2026-12-03

- Fondo sólido fijo, sin opción de cambiarlo por ahora.
- Se quitó el botón **Fondo**, `/buffbless solid` y `solidBackground` de la configuración.

## 0.2.3 - 2026-12-03

- Fondo sólido por defecto (sin transparencia).
- Botón **Fondo** y `/buffbless solid` para alternar sólido/claro.
- La preferencia se guarda en `BuffBlessDB.solidBackground`.

## 0.2.2 - 2026-12-03

- La ventana solo se arrastra desde la barra de título, no desde las celdas.
- `StopMovingOrSizing` al soltar, al hacer mouse up y al ocultar.
- Botón **Centrar** y `/buffbless resetpos` para recuperar la posición.

## 0.2.1 - 2026-12-03

- Comando `/buffbless` (y `/bbl`) para evitar la colisión de `/bb` con otros addons.
- Mensaje de carga con el comando correcto.
- `BuffBlessLoaded` para verificar desde `/run`.

## 0.2.0 - 2026-12-03

- Detección de las 4 bendiciones con `UnitBuff` y casteador.
- Ventana con tabla por jugador: Reyes, Poder, Sabiduría y Santuario, tiempo restante y S/N.
- `/bb debug`: lista los buffs del jugador y si están mapeados.
- Refresco automático cada 1 s mientras la ventana está abierta.

## 0.1.0 - 2026-12-03

- Esqueleto del addon para 3.3.5a (`Interface: 30300`).
- Frame básico con `/bb`.
- `/bb scan`: lista jugadores y paladines de la raid/grupo.
- SavedVariables `BuffBlessDB` con versión.
