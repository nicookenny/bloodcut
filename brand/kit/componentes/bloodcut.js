/* @ds-bundle: {"format":4,"namespace":"BloodCut","components":[{"name":"Logo"},{"name":"Icon"},{"name":"Button"},{"name":"IconButton"},{"name":"TextTabs"},{"name":"Field"},{"name":"SliderRow"},{"name":"ProgressBar"},{"name":"OptionCard"},{"name":"CropMarks"},{"name":"MediaTile"},{"name":"Clip"},{"name":"Transport"},{"name":"NodeChain"},{"name":"ColorWheel"},{"name":"Fader"}]} */
(function () {
  var R = window.React, h = R.createElement;
  var ICONS = {"media": "M2.5 3.5h11v9h-11zM6.6 6v4l3.4-2z", "audio": "M6 12V4.2l6.5-1.4v7.6M6 12a1.8 1.8 0 1 1-3.6 0A1.8 1.8 0 0 1 6 12zM12.5 10.4a1.8 1.8 0 1 1-3.6 0 1.8 1.8 0 0 1 3.6 0z", "texto": "M3.5 4.8V3.5h9v1.3M8 3.5v9M6.4 12.5h3.2", "subtitulos": "M2.5 3.5h11v9h-11zM5 9.8h2.5M9.2 9.8H11M5 7.5h1.2M8 7.5h3", "efectos": "M8 2.5l1.3 4.2 4.2 1.3-4.2 1.3L8 13.5 6.7 9.3 2.5 8l4.2-1.3z", "seleccionar": "M4 2.5l8 6-3.6.6 2 3.8-1.6.8-2-3.8L4 12.5z", "cuchilla": "M6 4.5a1.5 1.5 0 1 1-3 0 1.5 1.5 0 0 1 3 0zM6 11.5a1.5 1.5 0 1 1-3 0 1.5 1.5 0 0 1 3 0zM5.7 5.5 13 12.5M5.7 10.5 13 3.5", "dividir": "M8 2v12M5.5 4.5h-3v7h3M10.5 4.5h3v7h-3", "eliminar": "M3.5 4.5h9M6.5 4.5V3h3v1.5M4.5 4.5l.6 8.5h5.8l.6-8.5", "iman": "M4 3v5a4 4 0 0 0 8 0V3H9.5v5a1.5 1.5 0 0 1-3 0V3zM4 5.5h2.5M9.5 5.5H12", "deshacer": "M5.5 3.5 3 6l2.5 2.5M3 6h6a3.5 3.5 0 0 1 0 7H6.5", "rehacer": "M10.5 3.5 13 6l-2.5 2.5M13 6H7a3.5 3.5 0 0 0 0 7h2.5", "reproducir": "M5.8 3.8v8.4L12.4 8z", "pausar": "M5.5 4v8M10.5 4v8", "corte-anterior": "M12 4.5 7 8l5 3.5zM4.5 4v8", "corte-siguiente": "M4 4.5 9 8l-5 3.5zM11.5 4v8", "ver": "M1.8 8s2.3-4 6.2-4 6.2 4 6.2 4-2.3 4-6.2 4-6.2-4-6.2-4zM9.7 8a1.7 1.7 0 1 1-3.4 0 1.7 1.7 0 0 1 3.4 0z", "ocultar": "M2.5 2.5l11 11M6.3 4.3A6.6 6.6 0 0 1 8 4c3.9 0 6.2 4 6.2 4a10 10 0 0 1-1.7 2.1M10.6 11.4A6.3 6.3 0 0 1 8 12c-3.9 0-6.2-4-6.2-4a10 10 0 0 1 2.3-2.6", "sonido": "M3 6.5h2l3-2.5v8l-3-2.5H3zM10.5 6a3 3 0 0 1 0 4M12.2 4.5a5.2 5.2 0 0 1 0 7", "silencio": "M3 6.5h2l3-2.5v8l-3-2.5H3zM10.5 6.5l3 3M13.5 6.5l-3 3", "fotograma": "M8 1.5 14.5 8 8 14.5 1.5 8z", "transicion": "M2 3.5 8 8l-6 4.5zM14 3.5 8 8l6 4.5z", "cortina": "M6 4.5 2.5 8 6 11.5M10 4.5 13.5 8 10 11.5", "agregar": "M8 3v10M3 8h10", "quitar": "M4 4l8 8M12 4l-8 8"};
  var SOLID = ["reproducir", "corte-anterior", "corte-siguiente", "transicion"];
  var MARK = { large: "M8.75 18L8.75 8.75L18 8.75L18 11.25L11.25 11.25L11.25 18ZM39.25 18L39.25 8.75L30 8.75L30 11.25L36.75 11.25L36.75 18ZM39.25 30L39.25 39.25L30 39.25L30 36.75L36.75 36.75L36.75 30ZM8.75 30L8.75 39.25L18 39.25L18 36.75L11.25 36.75L11.25 30Z", small: "M8.3 18L8.3 8.3L18 8.3L18 11.7L11.7 11.7L11.7 18ZM39.7 18L39.7 8.3L30 8.3L30 11.7L36.3 11.7L36.3 18ZM39.7 30L39.7 39.7L30 39.7L30 36.3L36.3 36.3L36.3 30ZM8.3 30L8.3 39.7L18 39.7L18 36.3L11.7 36.3L11.7 30Z" }, WORD = "M56 39.25V8.75H64.27Q67.59 8.75 69.11 10.37Q70.63 11.99 70.63 15.72V17.05Q70.63 19.2 69.85 20.53Q69.08 21.87 67.51 22.28Q69.57 22.8 70.27 24.72Q70.97 26.63 70.97 29.39Q70.97 32.35 70.42 34.57Q69.86 36.79 68.41 38.02Q66.95 39.25 64.27 39.25ZM61.96 20.24H63.21Q64.06 20.24 64.3 19.58Q64.54 18.92 64.54 18V14.94Q64.54 13.46 63.24 13.46H61.96ZM62.57 33.88Q64.94 33.88 64.94 31.62V27.81Q64.94 26.51 64.55 25.76Q64.16 25.01 63.09 25.01H61.96V33.84Q62.34 33.88 62.57 33.88ZM74.05 39.25V8.75H80.15V34.05H86.42V39.25ZM96.5 39.53Q92.84 39.53 90.91 37.32Q88.98 35.11 88.98 30.93V16.44Q88.98 12.53 90.89 10.5Q92.81 8.47 96.5 8.47Q100.19 8.47 102.1 10.5Q104.02 12.53 104.02 16.44V30.93Q104.02 35.11 102.09 37.32Q100.15 39.53 96.5 39.53ZM96.55 33.91Q97.94 33.91 97.94 31.23V16.34Q97.94 14.09 96.58 14.09Q95.06 14.09 95.06 16.39V31.26Q95.06 32.68 95.41 33.3Q95.75 33.91 96.55 33.91ZM114.82 39.53Q111.17 39.53 109.23 37.32Q107.3 35.11 107.3 30.93V16.44Q107.3 12.53 109.22 10.5Q111.13 8.47 114.82 8.47Q118.51 8.47 120.43 10.5Q122.34 12.53 122.34 16.44V30.93Q122.34 35.11 120.41 37.32Q118.48 39.53 114.82 39.53ZM114.87 33.91Q116.26 33.91 116.26 31.23V16.34Q116.26 14.09 114.91 14.09Q113.38 14.09 113.38 16.39V31.26Q113.38 32.68 113.73 33.3Q114.08 33.91 114.87 33.91ZM125.87 39.25V8.75H134.26Q137.55 8.75 139.21 10.58Q140.88 12.41 140.88 15.92V30.2Q140.88 34.54 139.36 36.89Q137.84 39.25 134.05 39.25ZM132 33.86H133.06Q134.74 33.86 134.74 32.23V16.5Q134.74 14.97 134.33 14.53Q133.93 14.09 132.68 14.09H132ZM151.54 39.53Q148.23 39.53 146.21 37.47Q144.19 35.4 144.19 31.69V17.62Q144.19 13.19 145.95 10.83Q147.71 8.47 151.68 8.47Q153.85 8.47 155.54 9.27Q157.23 10.07 158.2 11.65Q159.17 13.24 159.17 15.65V20.92H153.1V16.41Q153.1 15.04 152.75 14.56Q152.41 14.09 151.68 14.09Q150.83 14.09 150.54 14.7Q150.24 15.32 150.24 16.34V31.61Q150.24 32.87 150.61 33.39Q150.99 33.91 151.68 33.91Q152.46 33.91 152.78 33.27Q153.1 32.63 153.1 31.61V26.11H159.24V31.88Q159.24 35.91 157.21 37.72Q155.18 39.53 151.54 39.53ZM169.38 39.53Q165.57 39.53 163.77 37.39Q161.96 35.25 161.96 31.09V8.75H167.89V30.85Q167.89 31.61 167.98 32.31Q168.06 33.01 168.38 33.46Q168.69 33.91 169.38 33.91Q170.09 33.91 170.4 33.47Q170.72 33.03 170.79 32.32Q170.87 31.61 170.87 30.85V8.75H176.8V31.09Q176.8 35.25 175 37.39Q173.19 39.53 169.38 39.53ZM182.82 39.25V14.61H179.2V8.75H192.54V14.61H188.92V39.25Z", WORD_END = 192.54;
  function cx() { return Array.prototype.filter.call(arguments, Boolean).join(' '); }
  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
  // Controlled when `value` is given, otherwise keeps its own state from `defaultValue`.
  function useValue(value, defaultValue, onChange) {
    var s = R.useState(defaultValue), own = value === undefined;
    return [own ? s[0] : value, function (v) { if (own) s[1](v); if (onChange) onChange(v); }];
  }
  function num(v, decimals) { return v.toFixed(decimals || 0).replace('.', ',').replace('-', '\u2212'); }

  function Logo(p) {
    var small = p.small, mark = p.variant === 'mark', on = p.on === 'crimson', ink = on ? 'var(--on-crimson)' : 'currentColor', gate = on ? '#0a0a0a' : 'var(--crimson)', o = small ? 8.3 : 8.75, e = 48 - 2 * o;
    return h('svg', { className: 'bc-logo', viewBox: [o, o, mark ? e : WORD_END - o, e].join(' '), height: p.height || 32, role: 'img', 'aria-label': 'BloodCut' },
      h('path', { d: small ? MARK.small : MARK.large, fill: ink }), h('rect', { x: 18, y: 18, width: 12, height: 12, rx: small ? 2 : 1.5, fill: gate }), mark ? null : h('path', { d: WORD, fill: ink }));
  }
  function Icon(p) {
    var s = p.size || 18;
    return h('svg', { width: s, height: s, viewBox: '0 0 16 16', fill: p.filled || SOLID.indexOf(p.name) >= 0 ? 'currentColor' : 'none', stroke: 'currentColor', strokeWidth: 1.3, strokeLinecap: 'round', strokeLinejoin: 'round', role: p.label ? 'img' : undefined, 'aria-label': p.label, 'aria-hidden': p.label ? undefined : true, style: { flex: 'none' } }, h('path', { d: ICONS[p.name] }));
  }
  Icon.names = Object.keys(ICONS);
  function Button(p) {
    var T = p.href ? 'a' : 'button', cls = cx('bc-btn', 'bc-btn--' + (p.variant || 'secondary'), p.size === 'large' && 'bc-btn--large', p.block && 'bc-btn--block');
    return h(T, { className: cls, href: p.href, type: p.href ? undefined : 'button', disabled: p.disabled, onClick: p.onClick, 'aria-pressed': p.pressed }, p.icon ? h(Icon, { name: p.icon, size: 16 }) : null, p.children, p.goes ? h('span', { 'aria-hidden': true, className: 'bc-btn__goes' }, '\u203a') : null);
  }
  function IconButton(p) { return h('button', { type: 'button', className: 'bc-btn bc-btn--quiet bc-btn--icon', 'aria-label': p.label, title: p.label, 'aria-pressed': p.pressed, disabled: p.disabled, onClick: p.onClick }, h(Icon, { name: p.icon })); }
  function TextTabs(p) {
    var v = useValue(p.value, p.defaultValue || p.options[0].id, p.onChange);
    return h('div', { role: 'group', 'aria-label': p.label, className: cx('bc-tabs', p.icons && 'bc-tabs--icons', p.size === 'workspace' && 'bc-tabs--workspace') }, p.options.map(function (o) {
      return h('button', { key: o.id, type: 'button', className: 'bc-tab', 'aria-pressed': v[0] === o.id, onClick: function () { v[1](o.id); } }, o.icon ? h(Icon, { name: o.icon, size: 22 }) : null, o.label);
    }));
  }
  function Field(p) {
    var v = useValue(p.value, p.defaultValue || '', p.onChange), set = function (e) { v[1](e.target.value); };
    var control = p.options ? h('select', { className: 'bc-field', value: v[0], onChange: set, disabled: p.disabled, 'aria-label': p.hideLabel ? p.label : undefined }, p.options.map(function (o) { return h('option', { key: o.id, value: o.id }, o.label); })) : h('input', { className: 'bc-field', value: v[0], onChange: set, disabled: p.disabled, placeholder: p.placeholder, 'aria-label': p.hideLabel ? p.label : undefined });
    return p.hideLabel ? control : h('label', { className: 'bc-field-row' }, h('span', null, p.label), control);
  }
  function fill(v, min, max, origin) { var at = function (x) { return clamp((x - min) / (max - min) * 100, 0, 100); }, a = at(origin), b = at(v); return { '--from': Math.min(a, b) + '%', '--to': Math.max(a, b) + '%' }; }
  function SliderRow(p) {
    var min = p.min === undefined ? 0 : p.min, max = p.max === undefined ? 100 : p.max, origin = p.origin === undefined ? (min < 0 && max > 0 ? 0 : min) : p.origin, v = useValue(p.value, p.defaultValue === undefined ? origin : p.defaultValue, p.onChange);
    var text = p.format ? p.format(v[0]) : (min < 0 && v[0] > 0 ? '+' : '') + num(v[0], p.decimals) + (p.unit ? ' ' + p.unit : '');
    return h('label', { className: 'bc-slider' }, h('span', { className: 'bc-slider__label' }, p.label), h('input', { type: 'range', min: min, max: max, step: p.step || 1, value: v[0], disabled: p.disabled, 'aria-valuetext': text, onChange: function (e) { v[1](+e.target.value); }, onDoubleClick: function () { v[1](origin); }, style: fill(v[0], min, max, origin) }), h('output', { className: 'bc-slider__value' }, text));
  }
  function ProgressBar(p) { return h('div', { className: 'bc-progress' }, h('div', { className: 'bc-progress__text' }, h('span', null, p.label), h('span', { className: 'bc-mono' }, p.value + ' %')), h('div', { role: 'progressbar', 'aria-label': p.label, 'aria-valuemin': 0, 'aria-valuemax': 100, 'aria-valuenow': p.value, className: 'bc-progress__rail' }, h('div', { style: { width: p.value + '%' } }))); }
  function OptionCard(p) {
    var r = p.ratio || 16 / 9, w = r >= 1 ? 32 : Math.round(32 * r), t = r >= 1 ? Math.round(32 / r) : 32;
    return h('button', { type: 'button', className: 'bc-option', 'aria-pressed': !!p.selected, disabled: p.disabled, onClick: p.onClick }, h('span', { 'aria-hidden': true, className: 'bc-option__shape' }, h('span', { style: { width: w, height: t } })), h('span', null, h('strong', null, p.title), h('span', null, p.detail)));
  }
  function CropMarks(p) { var s = p.size || 24, b = 'solid ' + (p.weight || 3) + 'px'; return h('div', { className: 'bc-crop' }, p.children, ['tl', 'tr', 'bl', 'br'].map(function (k) { return h('span', { key: k, 'aria-hidden': true, className: 'bc-crop__' + k, style: { width: s, height: s, '--w': (p.weight || 3) + 'px' } }); })); }
  function MediaTile(p) {
    var st = p.status || 'ready';
    return h('div', { className: 'bc-tile' }, h('div', { className: 'bc-tile__frame' }, h('img', { src: p.src, alt: '', style: { opacity: st === 'ready' ? 1 : .3 } }),
      st === 'ready' ? h('span', { className: 'bc-tile__time' }, p.duration) : null,
      st === 'ready' ? h('button', { type: 'button', className: 'bc-tile__add', 'aria-label': 'Agregar ' + p.name + ' a la l\u00ednea de tiempo', onClick: p.onAdd }, h(Icon, { name: 'agregar', size: 22 })) : null,
      st === 'offline' ? h('button', { type: 'button', className: 'bc-tile__fix', onClick: p.onReconnect }, 'Reconectar') : null,
      st === 'loading' ? h('div', { role: 'progressbar', 'aria-label': 'Preparando ' + p.name, 'aria-valuenow': p.progress || 0, 'aria-valuemin': 0, 'aria-valuemax': 100, className: 'bc-tile__load' }, h('div', { style: { width: (p.progress || 0) + '%' } })) : null),
      h('div', { className: cx('bc-tile__name', st === 'offline' && 'is-signal') }, st === 'offline' ? p.name + ', sin conexi\u00f3n' : p.name));
  }
  function Clip(p) {
    var kind = p.kind || 'video', wave = null;
    if (kind === 'audio') { var d = 'M0 40', n = 240, lv = p.levels || []; for (var i = 0; i <= n; i++) { var x = lv.length ? lv[Math.floor(i / n * (lv.length - 1))] : 0; d += 'L' + i + ' ' + (40 - Math.max(1, x * 38)).toFixed(1); } wave = h('svg', { className: 'bc-clip__wave', viewBox: '0 0 240 40', preserveAspectRatio: 'none', 'aria-hidden': true }, h('path', { d: d + 'L240 40Z', fill: 'currentColor' })); }
    return h('button', { type: 'button', className: cx('bc-clip', 'bc-clip--' + kind), 'aria-pressed': !!p.selected, onClick: p.onClick },
      h('span', { className: 'bc-clip__head' }, h('span', null, p.name), h('span', { className: 'bc-clip__time' }, p.duration)),
      kind === 'video' ? h('span', { className: 'bc-clip__strip', style: { backgroundImage: 'url("' + p.src + '")' } }) : null, wave,
      p.selected ? h('span', { 'aria-hidden': true, className: 'bc-clip__edge bc-clip__edge--in' }) : null, p.selected ? h('span', { 'aria-hidden': true, className: 'bc-clip__edge bc-clip__edge--out' }) : null);
  }
  function Transport(p) {
    var v = useValue(p.playing, false, p.onToggle);
    return h('div', { role: 'toolbar', 'aria-label': 'Transporte', className: 'bc-transport' }, h('div', { className: 'bc-mono' }, h('span', null, p.time), h('span', { className: 'bc-transport__total' }, p.total)),
      h('div', { className: 'bc-transport__keys' }, h(IconButton, { icon: 'corte-anterior', label: 'Corte anterior', onClick: p.onPrevious }), h('button', { type: 'button', className: 'bc-play', 'aria-label': v[0] ? 'Pausar' : 'Reproducir', onClick: function () { v[1](!v[0]); } }, h(Icon, { name: v[0] ? 'pausar' : 'reproducir', size: 20 })), h(IconButton, { icon: 'corte-siguiente', label: 'Corte siguiente', onClick: p.onNext })), h('div', null, p.children));
  }
  function NodeChain(p) {
    var v = useValue(p.value, p.defaultValue || p.nodes[0].id, p.onChange);
    return h('ol', { 'aria-label': 'Nodos', className: 'bc-nodes' }, p.nodes.map(function (n) { return h('li', { key: n.id }, h('button', { type: 'button', className: cx('bc-btn bc-btn--quiet', n.off && 'is-off'), 'aria-pressed': v[0] === n.id, onClick: function () { v[1](n.id); } }, h('span', { 'aria-hidden': true, className: cx('bc-dot', n.changed && !n.off && 'is-on') }), n.label)); }));
  }
  function ColorWheel(p) {
    var v = useValue(p.value, p.defaultValue || { x: 0, y: 0 }, p.onChange), drag = R.useRef(false);
    function put(x, y) { var m = Math.hypot(x, y); if (m > 1) { x /= m; y /= m; } if (m < .05) { x = 0; y = 0; } v[1]({ x: x, y: y }); }
    function at(e) { var b = e.currentTarget.getBoundingClientRect(); put((e.clientX - b.left) / b.width * 2 - 1, (e.clientY - b.top) / b.height * 2 - 1); }
    return h('div', { className: 'bc-wheel' }, h('span', null, p.label), h('button', { type: 'button', 'aria-label': 'Rueda ' + p.label + '. Arrastr\u00e1 o us\u00e1 las flechas', title: 'Doble clic para centrar', className: 'bc-wheel__disc',
      onPointerDown: function (e) { drag.current = true; e.currentTarget.setPointerCapture(e.pointerId); at(e); }, onPointerMove: function (e) { if (drag.current) at(e); }, onPointerUp: function () { drag.current = false; }, onDoubleClick: function () { v[1]({ x: 0, y: 0 }); },
      onKeyDown: function (e) { var k = { ArrowUp: [0, -.06], ArrowDown: [0, .06], ArrowLeft: [-.06, 0], ArrowRight: [.06, 0] }[e.key]; if (!k) return; e.preventDefault(); put(v[0].x + k[0], v[0].y + k[1]); } },
      h('span', { 'aria-hidden': true, className: 'bc-wheel__face' }), h('span', { 'aria-hidden': true, className: 'bc-wheel__tint' }), h('span', { 'aria-hidden': true, className: 'bc-wheel__puck', style: { left: 50 + v[0].x * 43 + '%', top: 50 + v[0].y * 43 + '%' } })));
  }
  function Fader(p) {
    var v = useValue(p.value, p.defaultValue === undefined ? 0 : p.defaultValue, p.onChange), text = (v[0] > 0 ? '+' : '') + num(v[0], 1) + ' dB';
    return h('div', { className: 'bc-fader' }, h('span', { className: 'bc-fader__name' }, p.label), h('div', { className: 'bc-fader__body' }, h('div', { role: 'img', 'aria-label': 'Nivel de ' + p.label, className: 'bc-fader__meter' }, h('div', { style: { clipPath: 'inset(' + (100 - clamp(p.level || 0, 0, 1) * 100) + '% 0 0 0)' } })), h('div', { className: 'bc-fader__slot' }, h('input', { type: 'range', 'aria-label': 'Volumen de ' + p.label, 'aria-valuetext': text, min: -60, max: 12, step: .5, value: v[0], onChange: function (e) { v[1](+e.target.value); }, onDoubleClick: function () { v[1](0); }, style: fill(v[0], -60, 12, -60) }))), h('span', { className: 'bc-mono bc-fader__value' }, text));
  }
  window.BloodCut = { Logo: Logo, Icon: Icon, Button: Button, IconButton: IconButton, TextTabs: TextTabs, Field: Field, SliderRow: SliderRow, ProgressBar: ProgressBar, OptionCard: OptionCard, CropMarks: CropMarks, MediaTile: MediaTile, Clip: Clip, Transport: Transport, NodeChain: NodeChain, ColorWheel: ColorWheel, Fader: Fader };
})();
