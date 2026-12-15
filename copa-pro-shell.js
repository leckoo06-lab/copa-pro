import './copa-pro-bridge.js';
(() => {
  if (document.querySelector('.cp-global-nav')) return;

  const base = new URL('.', document.currentScript?.src || location.href);
  const asset = file => new URL(file, base).href;
  const currentFile = location.pathname.split('/').pop() || 'index.html';
  const icons = {
    home: '<path d="M3 11 12 3l9 8v10h-6v-6H9v6H3z" fill="none" stroke="currentColor" stroke-width="2"/>',
    squad: '<path d="M8 4 3 7l3 5 2-1v10h8V11l2 1 3-5-5-3a4 4 0 0 1-8 0z" fill="none" stroke="currentColor" stroke-width="2"/>',
    play: '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="2"/><path d="m10 8 6 4-6 4z" fill="currentColor"/>',
    club: '<path d="M4 21V8l8-5 8 5v13M2 21h20M8 21v-6h8v6M7 10h2M11 10h2M15 10h2" fill="none" stroke="currentColor" stroke-width="2"/>',
    rank: '<path d="M8 4h8v5a4 4 0 0 1-8 0zM8 6H4v2a4 4 0 0 0 4 4M16 6h4v2a4 4 0 0 1-4 4M12 13v4M8 21h8M9 17h6v4" fill="none" stroke="currentColor" stroke-width="2"/>',
    grid: '<path d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z" fill="none" stroke="currentColor" stroke-width="2"/>',
    tactics: '<path d="M5 5h14v14H5zM8 8h3v3H8zM13 13h3v3h-3zM11 11l2 2" fill="none" stroke="currentColor" stroke-width="2"/>',
    album: '<path d="M5 3h12a2 2 0 0 1 2 2v16H7a2 2 0 0 1-2-2zM5 18a2 2 0 0 1 2-2h12M9 7h6M9 11h5" fill="none" stroke="currentColor" stroke-width="2"/>',
    evolve: '<path d="M4 19 9 9l4 4 7-9M14 4h6v6" fill="none" stroke="currentColor" stroke-width="2"/>',
    stadium: '<path d="M3 10c3-5 15-5 18 0v8c-4 4-14 4-18 0zM3 10c4 4 14 4 18 0M8 13v7M16 13v7" fill="none" stroke="currentColor" stroke-width="2"/>',
    social: '<path d="M8 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8ZM16 11a3 3 0 1 0 0-6M2 21v-3a6 6 0 0 1 12 0v3M14 15a5 5 0 0 1 8 4v2" fill="none" stroke="currentColor" stroke-width="2"/>'
  };
  const svg = name => `<svg viewBox="0 0 24 24" aria-hidden="true">${icons[name]}</svg>`;
  const main = [
    ['home', 'Início', 'index.html?arena=1&screen=home'],
    ['squad', 'Elenco', 'index.html?arena=1&screen=squad'],
    ['play', 'Jogar', 'index.html?arena=1&screen=play'],
    ['club', 'Clube', 'index.html?arena=1&screen=club'],
    ['rank', 'Ranking', 'index.html?arena=1&screen=rank']
  ];
  const modules = [
    ['home', 'Central', 'Próximo jogo e atividades', 'index.html?arena=1&screen=home'],
    ['club', 'Meu Clube', 'Identidade e administração', 'index.html?arena=1&screen=club'],
    ['squad', 'Elenco', 'Jogadores e contratos', 'index.html?arena=1&screen=squad'],
    ['tactics', 'Táticas', 'Formação e instruções', 'bloco-8-taticas.html'],
    ['play', 'Partida', 'Campeonato e decisões', 'index.html?arena=1&screen=play'],
    ['rank', 'Ranking', 'Tabela e temporada', 'index.html?arena=1&screen=rank'],
    ['album', 'Álbum', 'Coleção dos craques', 'index.html?arena=1&screen=album'],
    ['evolve', 'Evolução', 'Missões e treinamentos', 'index.html?arena=1&screen=evolution'],
    ['stadium', 'Estádio', 'Instalações e receitas', 'index.html?arena=1&screen=facilities'],
    ['social', 'Social', 'Liga, torcida e amigos', 'index.html?arena=1&screen=social'],
    ['club', 'Estúdio', 'Brasão, uniforme e cores', 'bloco-2-estudio.html']
  ];

  const routeFor = file => {
    if (file.includes('bloco-3')) return 'home';
    if (file.includes('bloco-6') || file.includes('bloco-8')) return 'squad';
    if (file.includes('bloco-7')) return 'play';
    if (file.includes('bloco-2') || file.includes('bloco-11')) return 'club';
    if (file.includes('bloco-5') || file.includes('bloco-4') || file.includes('bloco-10') || file.includes('bloco-12')) return 'rank';
    return 'home';
  };
  const active = routeFor(currentFile);

  if (!document.querySelector('link[data-copa-pro-shell]')) {
    const style = document.createElement('link');
    style.rel = 'stylesheet';
    style.href = asset('copa-pro-shell.css');
    document.head.appendChild(style);
  }

  const nav = document.createElement('nav');
  nav.className = 'cp-global-nav';
  nav.setAttribute('aria-label', 'Navegação principal do jogo');
  nav.innerHTML = main.map(([route, label, href]) => `<a href="${asset(href)}" data-route="${route}" ${route === active ? 'aria-current="page"' : ''}>${svg(route)}<span>${label}</span></a>`).join('');

  const trigger = document.createElement('button');
  trigger.className = 'cp-module-trigger';
  trigger.type = 'button';
  trigger.setAttribute('aria-expanded', 'false');
  trigger.setAttribute('aria-controls', 'cpModuleLayer');
  trigger.innerHTML = `${svg('grid')}<span>Todos os módulos</span>`;

  const layer = document.createElement('div');
  layer.className = 'cp-module-layer';
  layer.id = 'cpModuleLayer';
  layer.innerHTML = `<section class="cp-module-panel" role="dialog" aria-modal="true" aria-labelledby="cpModuleTitle"><header class="cp-module-head"><h2 id="cpModuleTitle">Mapa do clube</h2><button class="cp-module-close" type="button" aria-label="Fechar mapa">×</button></header><p class="cp-module-copy">Acesse qualquer área sem perder o caminho de volta.</p><div class="cp-module-grid">${modules.map(([icon, title, desc, href]) => `<a class="cp-module-card ${currentFile === href ? 'current' : ''}" href="${asset(href)}">${svg(icon)}<span><b>${title}</b><span>${desc}</span></span></a>`).join('')}</div></section>`;

  const curtain = document.createElement('div');
  curtain.className = 'cp-route-curtain';
  curtain.setAttribute('aria-hidden', 'true');

  const setOpen = open => {
    layer.classList.toggle('open', open);
    trigger.setAttribute('aria-expanded', String(open));
    if (open) layer.querySelector('.cp-module-close').focus(); else trigger.focus();
  };
  trigger.addEventListener('click', () => setOpen(true));
  layer.querySelector('.cp-module-close').addEventListener('click', () => setOpen(false));
  layer.addEventListener('click', event => { if (event.target === layer) setOpen(false); });
  document.addEventListener('keydown', event => {
    if (!layer.classList.contains('open')) return;
    if (event.key === 'Escape') { event.preventDefault(); setOpen(false); return; }
    if (event.key !== 'Tab') return;
    const focusable = [...layer.querySelectorAll('button:not([disabled]),a[href],[tabindex]:not([tabindex="-1"])')];
    const first = focusable[0], last = focusable[focusable.length - 1];
    if (!first) return;
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  });
  document.addEventListener('click', event => {
    const link = event.target.closest('.cp-global-nav a, .cp-module-card');
    if (!link || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const target = new URL(link.href);
    if (target.origin !== location.origin || target.pathname === location.pathname) return;
    event.preventDefault();
    curtain.classList.add('go');
    sessionStorage.setItem('copaPro:lastRoute', location.pathname);
    setTimeout(() => { location.href = link.href; }, matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 160);
  });

  document.body.append(nav, trigger, layer, curtain);
})();

