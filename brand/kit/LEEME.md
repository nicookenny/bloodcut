# BloodCut, kit de marca

| Carpeta | Qué tiene |
| --- | --- |
| BloodCut brand book.pdf | El libro de marca, 21 páginas |
| Guia de uso.md | Reglas de color, texto, forma y cada componente |
| logos | Horizontal, símbolo y palabra. SVG en curvas y PNG con fondo transparente |
| icono-app | SVG, PNG de 1024 a 128 y favicon |
| iconos | 25 íconos de interfaz en SVG, toman el color del texto |
| tokens | tokens.css, tokens.dtcg.json y tailwind-preset.js |
| componentes | 16 componentes para React 18. Abrí ejemplo.html para verlos andar |
| fonts | Anton, Inter y JetBrains Mono en woff2, con su licencia OFL |

## Llevarlo a código

1. Cargá `tokens/tokens.css`. Trae las tipografías y los dos temas.
2. Poné `data-theme="dark"` o `data-theme="light"` en la raíz.
3. Cargá `componentes/bloodcut.css` y `componentes/bloodcut.js` después de React. Quedan en `window.BloodCut`.

`tokens.css` busca las tipografías en `../fonts`: mové las dos carpetas juntas.

## Llevarlo a Figma

`tokens.dtcg.json` usa el formato de tokens del W3C. Importalo con un plugin que lo lea. Los colores vienen en dos grupos, `dark` y `light`, uno por modo.

## Fotos

Las del libro son de Unsplash y no están incluidas. Usá material propio para comunicar.
