# BloodCut, guía de uso

La imagen manda. BloodCut es un editor de video, y su interfaz es un cuarto oscuro: neutra, compacta y quieta, para que el único color fuerte sea el del material.

## Tres reglas antes de dibujar

1. **La imagen ocupa el lugar más grande.** El visor se dimensiona primero y los paneles se acomodan alrededor.
2. **El rojo dice dónde estás.** `crimson` marca la selección, el cursor de reproducción y la única acción principal. Si aparece en otra cosa, sobra.
3. **Los paneles se separan con aire.** `surface` sobre `ground`, con `space-8` entre ellos. Sin líneas, sin sombras y sin tarjetas adentro de paneles.

## Voz

BloodCut habla en rioplatense, de vos, como alguien que también edita. Dice qué pasó y qué se puede hacer.

| En vez de | Escribimos |
| --- | --- |
| Error de transcripción | No se pudo leer la voz porque A1 está en silencio. |
| Aceptar | Llevar a −14 LUFS |
| Clipping detectado: 11,5 % | Blancos quemados en el 11,5 % del cuadro. |
| A002_C008_AppleLog.mov | Tubo lento |

- Un botón es un verbo y anuncia su resultado: Exportar, Limpiar voz, Reconectar.
- Mayúscula solo al empezar. Las mayúsculas sostenidas quedan para el logo y los títulos dentro del video.
- Coma y punto. Sin guiones largos, puntos medios, signos de exclamación ni emojis.
- Números con coma decimal, espacio antes de la unidad y signo menos real: −9,0 dB, 118 %, 3,8 s.
- Los términos del oficio quedan como se dicen en la sala: Lift, Gamma, Gain, look, LUFS.

## Color

Obsidian es el tema por defecto. Drafting Stock es el claro, para trabajar de día o presentar.

- Los fondos `ground`, `surface`, `raised` y `lane` suben de a un escalón. No agregues un quinto.
- Texto en `ink`, etiquetas en `ink-2`, lo que está en reposo en `ink-3`.
- `crimson` no se usa para texto: sobre `surface` en Obsidian da 3,8:1. Para avisos está `signal`, siempre con palabras.
- `track-title` y `track-audio` son de la línea de tiempo. No colorean botones ni gráficos.
- Los scopes van siempre sobre `scope-ground`, en los dos temas.

## Tipografía

- `display`, en Anton, para el logo, portadas y títulos dentro del video. Nunca en la interfaz.
- `body` y sus variantes, en Inter, para todo lo que se lee o se toca. El mínimo es `clip-name`, 11 px.
- `data`, `timecode` y `ruler`, en JetBrains Mono, solo para valores y tiempos. No la uses para que algo parezca técnico.

## Forma y espacio

El radio crece con el contenedor: la imagen casi no se redondea (`radius-media`), los controles van en `radius-control`, los paneles en `radius-panel`. Dentro de un grupo hay `space-14`; entre grupos distintos, `space-24` o `space-40`.

## Movimiento

Los controles responden en 140 ms, sin rebote. Se anima lo que la persona mueve y lo que se reproduce, nada más. Con “reducir movimiento” prendido, los cambios son instantáneos.

## Fotografía

Imágenes con luz natural, un sujeto claro y espacio donde pueda ir un título. Se muestran corregidas, con contraste y color decididos. Nunca detrás de texto de interfaz, ni con viñetas o degradados encima.

Las fotos de este sistema son de Unsplash y sirven de muestra. Para comunicar la marca, reemplazalas por material propio.

## Íconos

Son propios: trazo de 1,3 en una grilla de 16, puntas redondas, color del texto. Usá el componente `Icon`. No mezcles otra librería ni emojis.

## Accesibilidad

- Los pares de texto indicados en cada color pasan 4,5:1 en los dos temas.
- El foco es un contorno de 2 px en `ink`, a 2 px del control.
- Ruedas, sliders y faders se manejan con el teclado.
- Un estado nunca depende solo del color: lleva palabra, forma o contenido distinto.

## Usarlo en código

Los componentes viven en `window.BloodCut` y necesitan React 18. Cargá los tokens, `components/bundle.css` y `components/bundle.js`, y poné `data-theme="dark"` o `data-theme="light"` en la raíz.


## Componentes

### Button

Botón de texto, en tres pesos.

- `primary`: una sola por pantalla. En el editor es Exportar.
- `secondary`: lo que se hace sobre lo que está a la vista.
- `quiet`: acciones que se pueden ignorar, como Restablecer.
- `goes` agrega › y se usa solo si el botón lleva a otra pantalla.
- El texto es un verbo y dice qué pasa: “Llevar a −14 LUFS”, no “Aceptar”.
- `size="large"` queda para la acción final de una pantalla de una sola tarea.


### Clip

Un bloque de la línea de tiempo: video, texto o audio.

El tipo se reconoce por lo que muestra, no solo por el color: fotogramas, letras u onda. El contenedor define ancho y alto: 64 px para V1, 44 para V2, 34 a 38 para audio, 26 para texto.

`selected` lo rodea en `crimson` y muestra las dos manijas de recorte. Entre clips vecinos van 2 px.


### ColorWheel

Rueda para empujar un rango de tonos hacia un color.

El color está en el borde y el centro queda casi neutro, para no teñir la percepción de la imagen. Se arrastra desde cualquier punto, se mueve con las flechas y vuelve al centro con doble clic. En pantalla van las cuatro juntas: Lift, Gamma, Gain, Offset.


### CropMarks

Escuadras blancas que encuadran la imagen seleccionada.

Son las mismas escuadras del símbolo, y aparecen solo sobre el visor cuando hay un clip que se puede mover o escalar. Siempre blancas, porque viven sobre imagen. No las uses para decorar tarjetas ni títulos.


### Fader

Volumen de una pista, con su medidor al lado.

`level` va de 0 a 1 y lo manda el motor de audio. `value` está en dB, de −60 a +12. Doble clic lo lleva a 0. El medidor pasa a naranja solo arriba de todo, cuando está por saturar.


### Field

Campo de texto o de opciones, con la etiqueta a la izquierda.

Pasá `options` para que sea un menú. La etiqueta se queda siempre a la vista: el texto de ejemplo no la reemplaza. `hideLabel` solo cuando el contexto ya la dice, como el formato 16:9 debajo del visor.


### Icon

Los 25 íconos del producto, en trazo de 1,3 sobre una grilla de 16.

El ícono hereda el color del texto. Va solo únicamente en herramientas de la línea de tiempo y transporte, y ahí lleva `label`. En el resto acompaña a una palabra o no va.

- Tamaños: 16 junto a texto, 18 en herramientas, 20 en reproducir, 22 en la biblioteca.
- Rellenos: `reproducir`, `corte-anterior`, `corte-siguiente` y `transicion`. `fotograma` se rellena con `filled` cuando hay uno en el cursor.
- Si falta uno, dibujalo en la misma grilla, con puntas redondas y sin relleno.


### IconButton

Herramienta de la línea de tiempo o de la barra superior.

`label` es obligatorio: es el nombre que se lee y el que aparece al pasar el cursor. Agrupá por aire, 2 px dentro del grupo y 14 entre grupos, sin líneas. `pressed` marca la herramienta activa o un interruptor prendido, como el imán.


### Logo

Marca de BloodCut: cuatro escuadras de corte alrededor de un cuadro rojo.

Usá la versión horizontal cuando la marca se presenta sola: portadas, sitio, cierre de un video. Dentro del producto va solo el símbolo.

- `small` engrosa las escuadras. Usala siempre a 24 px o menos.
- Toma la tinta del texto que la rodea. Sobre `crimson` pasá `on="crimson"`: escuadras blancas y cuadro negro.
- Dejá libre alrededor el lado de un cuadro central.
- No la deformes, no la gires y no pongas otra cosa en el lugar del cuadro.


### MediaTile

Un clip de la biblioteca, con sus tres estados.

- `ready`: miniatura limpia. El + aparece al pasar el cursor o con el teclado.
- `loading`: miniatura atenuada con su avance.
- `offline`: el nombre lo dice en `signal` y la salida está sobre la miniatura.

El nombre es humano, “Tubo lento”, no el del archivo.


### NodeChain

La cadena de corrección, en el orden en que se aplica.

El punto se prende en `node-on` cuando el nodo cambia algo. Desactivado va tachado. El orden es el del cálculo y no se reordena.


### OptionCard

Opción grande con la forma del cuadro que produce.

Para elegir una entre pocas cuando la forma importa, como el destino de una exportación. `ratio` dibuja la proporción real. Una sola elegida, marcada con contorno `crimson`.


### ProgressBar

Avance de algo que tarda, con su nombre y el porcentaje.

Decí qué está pasando en gerundio: “Exportando”, “Escuchando la voz en off”. Va en ink, no en rojo: el rojo es la acción. Si se puede frenar, acompañala con un botón Cancelar.


### SliderRow

Un ajuste: nombre, recorrido y valor en la misma fila.

La parte clara arranca en el valor neutro (`origin`), así se ve de un vistazo cuánto te apartaste. Doble clic vuelve al neutro.

- Siempre con su valor a la derecha, en cifras tabulares, con coma decimal y signo menos real.
- `format` para valores con palabras: “Centro”, “I 10”.
- Los ajustes de un mismo tema van seguidos, a 14 px. Más de seis pide otra pestaña.


### TextTabs

Pestañas de texto: la actual va en ink, el resto en ink-3.

El contraste alcanza para marcar dónde estás. No lleva fondo, subrayado ni rojo.

- `size="workspace"` para los espacios de la barra superior.
- `icons` para la biblioteca, con ícono de 22 arriba.
- Hasta cinco opciones. Con más, usá un campo con opciones.


### Transport

Tiempo, reproducción y un control a la derecha.

Reproducir es el botón más claro de la pantalla y no compite con Exportar, que es el rojo. El tiempo va en cifras tabulares para que no baile. A la derecha entra un solo control.
