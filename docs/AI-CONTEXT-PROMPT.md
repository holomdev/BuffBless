# Prompt de contexto: BuffBless (WoW 3.3.5a)

Actuá como diseñador de producto y UX para addons de World of Warcraft 3.3.5a. No quiero código todavía: quiero una opinión crítica, honesta y concreta sobre el concepto, la interfaz y el rumbo del addon. Respondé en español.

## 1. Producto

**BuffBless** es un addon de bendiciones de paladín para WoW 3.3.5a (WotLK). El objetivo es que un paladín de raid pueda:

- cargar rápido lo que el raid leader le asignó;
- saber qué buffs faltan y a quién;
- saber cuándo se vencen;
- castear su parte sin complicarse;
- ver el estado del grupo sin depender de que todos tengan el addon.

La UI está en español. Los comandos quedan en inglés (`/buffbless`, `/bbl`). La ventana principal se inspira en AtlasLoot Enhanced: marco `UI-DialogBox`, textura de cabecera, pestañas con `OptionsButtonTemplate`, contenido sobre panel negro semitransparente.

## 2. Restricciones y decisiones ya tomadas

- WoW 3.3.5a, Lua 5.1, API vieja.
- **Sin cola de casteo en combate.** El addon no debe automatizar buffs en combate.
- **Sin auto-plan.** El raid leader decide; el addon no organiza la raid.
- Sin detección de rol ni de especialización.
- El addon debe ser simple: ayudar a buffear y a saber cuándo volver a dar.
- El casteo debe ser manual y seguro, solo fuera de combate.
- El diseño debe ser legible y consistente, no una copia exacta de PallyPower.

## 3. Las cuatro bendiciones

- Reyes (`Kings`)
- Poder (`Might`)
- Sabiduría (`Wisdom`)
- Salvaguardia (`Sanctuary`)

Cada una tiene versión normal (10 min) y mayor (30 min). En la raid, varios paladines se reparten las bendiciones por clase.

## 4. Estado actual (versión 0.24.7)

La ventana tiene 8 pestañas:

1. **Buffs**: tabla de jugadores, qué bendiciones tienen y tiempo restante.
2. **Mayores**: configuración global por clase: 10 clases × 4 bendiciones, con icono de clase; click elige una bendición por clase.
3. **Faltantes**: lista de lo que falta, con motivo (sin buff, muerto, desconectado, fuera de rango).
4. **Normales**: bendiciones normales de 10 min por jugador.
5. **Rebuff**: agrupado por clase y jugador, con botón de casteo.
6. **Paladines**: qué tiene asignado cada paladín.
7. **Buffeadores**: quién tiene puesta cada bendición ahora, sin requerir el addon.
8. **Tablero**: prototipo nuevo, al final.

### Tablero actual

- 10 filas de clase × 4 columnas de bendición.
- Cada celda se clickea directamente para asignarte esa bendición a esa clase.
- La celda asignada queda con borde dorado y glow.
- Muestra cobertura real: `2/3`, y tiempo restante: `1:42`.
- Colores: verde cubierto, ámbar por vencer, rojo faltante.
- Abajo muestra “Mi próxima acción”.
- Tiene un botón **Castear** que busca un jugador de esa clase sin el buff, en rango, y castea la versión mayor fuera de combate.
- El plan personal se guarda en `BuffBlessCharDB.mine`; el plan global en `BuffBlessCharDB.assign`.
- El Tablero no reemplaza todavía a las otras pestañas.
- Textos visibles: se escriben como `L["English text"]` (`NS.L`, `Locales.lua`); la clave es el inglés y el español de esES/esMX está en `Locales.lua`. Los mensajes de diagnóstico de error de la ventana quedan en inglés a propósito.

### Lo que ya funciona

- Detección de bendiciones con `UnitBuff` y casteador.
- Rango estilo Grid (`UnitInRange`, fallback `IsSpellInRange`).
- Filtrado de desconectados.
- Sincronización entre paladines por addon message.
- Botones de casteo seguros fuera de combate.
- HUD y Rebuff existentes.

## 5. PallyPower: análisis y deficiencias para este caso

PallyPower es el addon de referencia para asignar y castear bendiciones. Es muy completo y eficaz para un raid leader o un paladín veterano, pero para este proyecto tiene problemas de enfoque.

### Fortalezas de PallyPower

- Matriz de asignaciones por paladín y clase.
- Auto-asignación.
- Sincronización entre paladines.
- Botones de casteo.
- Seguimiento de duración y faltantes.
- Muy probado en raids.

### Deficiencias para este caso

- **Está pensado como un manager global de la raid.** El usuario no quiere organizar: quiere recibir la orden del raid leader y ejecutarla.
- **UI densa y anticuada.** Muchas filas, botones, opciones y estados a la vez; cuesta saber qué hacer primero.
- **El auto-assign compite con el raid leader.** Si el RL ya decidió, el addon no debería proponer otro plan.
- **Configuración inicial pesada.** Hay que entender la matriz y el modelo mental antes de sacarle valor.
- **No responde bien a “¿qué me toca a mí ahora?”.** Muestra el estado global, pero no una tarea personal clara y priorizada.
- **Mezcla configuración, diagnóstico y ejecución** en el mismo espacio.
- **No está pensado para alguien que solo quiere cargar su parte rápido y buffear.**
- **La información temporal no siempre se traduce en una acción concreta.** Ver que falta un buff no es lo mismo que saber cuál castear primero.

No se afirma que PallyPower sea malo en general. Estas son deficiencias **para el caso de uso de BuffBless**.

## 6. La hipótesis de BuffBless

El addon no debe ser un PallyPower más simple. Debe ser una **capa de ejecución personal**:

> “El raid leader decide. BuffBless me dice qué me toca, qué falta, cuándo vence y me deja hacerlo.”

El Tablero intenta unificar:

- plan personal;
- cobertura real;
- tiempos;
- próxima acción;
- casteo.

La idea es que el paladín no navegue entre pestañas: mira una tabla, ve su parte y actúa.

## 7. Lo que no está convenciendo

El usuario probó el Tablero y dijo:

- “No le estoy entendiendo a la interfaz o lo que estoy haciendo.”
- “No me convence mucho.”
- El modo pincel se eliminó porque confundía.
- El botón Castear tampoco lo convence todavía.
- El addon se siente como una tabla más, no como una herramienta obvia.

## 8. Preguntas para otra IA

Quiero una crítica de producto, no código.

1. ¿La hipótesis de “capa de ejecución personal” es valiosa y distinta de PallyPower, o es una variación que no justifica otro addon?
2. ¿El Tablero es el camino correcto o está intentando mostrar demasiado?
3. ¿Qué eliminarías de la interfaz actual para que se entienda en 5 segundos?
4. ¿Cómo cargarías rápido la orden del raid leader sin auto-plan y sin un modo pincel confuso?
5. ¿El botón Castear aporta o distrae? ¿Qué alternativa hay?
6. ¿Cómo mostrarías cobertura y vencimiento sin una tabla densa?
7. ¿Qué debería ser la pantalla principal: Tablero, una lista de tareas, un asistente de 3 pasos u otra cosa?
8. ¿Qué haría que un paladín prefiera BuffBless antes que PallyPower en una raid real?
9. Proponé una versión simplificada del flujo completo, de principio a fin, para un paladín que recibe instrucciones del RL.
10. Dame un roadmap priorizado: qué construir, qué quitar y qué dejar para después.

## 9. Formato de respuesta esperado

- Diagnóstico honesto: qué funciona y qué no.
- Crítica directa al Tablero y a la propuesta actual.
- Una recomendación principal, no diez opciones ambiguas.
- Un flujo de usuario concreto.
- Qué eliminar.
- Roadmap en 3 o 4 fases.
- Respondé en español.
