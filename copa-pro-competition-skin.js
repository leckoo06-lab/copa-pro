const page = location.pathname.toLowerCase();
const isAlbum = page.includes('bloco-4-album');
const isRanking = page.includes('bloco-5-ranking');

if (isAlbum || isRanking) {
  document.body.classList.add('competition-editorial', isAlbum ? 'album-editorial' : 'ranking-editorial');
  installModeNavigation();
  installIntro();
  if (isAlbum) installAlbumPortraits();
  if (isRanking) installRankingExperience();
}

function installModeNavigation() {
  if (document.querySelector('.competition-mode')) return;
  const nav = document.createElement('nav');
  nav.className = 'competition-mode';
  nav.setAttribute('aria-label', 'Coleção e campeonato');
  nav.innerHTML = `
    <a href="./bloco-4-album.html" ${isAlbum ? 'aria-current="page"' : ''}><span aria-hidden="true">★</span> Álbum dos Craques</a>
    <a href="./bloco-5-ranking.html" ${isRanking ? 'aria-current="page"' : ''}><span aria-hidden="true">▲</span> Ranking Online</a>`;
  const anchor = document.querySelector('.head, .top, header');
  anchor?.insertAdjacentElement('afterend', nav);
}

function installIntro() {
  if (document.querySelector('.competition-intro')) return;
  const box = document.createElement('section');
  box.className = 'competition-intro';
  box.setAttribute('aria-label', isAlbum ? 'Objetivo da coleção' : 'Objetivo do campeonato');
  box.innerHTML = isAlbum
    ? '<div><strong>Cada craque conta uma história</strong><p>Descubra, favorite e compare jogadores. As cartas mais raras exigem evolução, não sorte injusta.</p></div><span>12 de 60</span>'
    : '<div><strong>Suba no seu ritmo</strong><p>Você enfrenta técnicos reais da mesma temporada. Veja seu próximo alvo e o que falta para a promoção.</p></div><span>Temporada 1</span>';
  const nav = document.querySelector('.competition-mode');
  nav?.insertAdjacentElement('afterend', box);
}

function installAlbumPortraits() {
  const portraitSheet = 'url("./assets/design/players/roster-portraits-v1.png")';
  const slots = [
    ['Nico Santos', '0% 0%'], ['Gui Falcão', '33.333% 0%'], ['João Trovão', '66.666% 0%'], ['Breno Luz', '100% 0%'],
    ['Kauã Silva', '0% 100%'], ['Theo Reis', '33.333% 100%'], ['Davi Rocha', '66.666% 100%'], ['Léo Vidal', '100% 100%']
  ];
  const byName = new Map(slots.map(([name, position]) => [normalize(name), position]));

  const decorate = (root = document) => {
    root.querySelectorAll?.('.player-card').forEach((card, index) => {
      const name = card.querySelector('.player-name')?.textContent || '';
      const position = byName.get(normalize(name)) || slots[index % slots.length][1];
      const art = card.querySelector('.card-art');
      if (!art) return;
      art.classList.add('has-portrait');
      art.style.setProperty('--cp-portrait-image', portraitSheet);
      art.style.setProperty('--cp-portrait-position', position);
    });

    root.querySelectorAll?.('.dossier-badge').forEach((badge) => {
      const name = document.querySelector('#modalTitle')?.textContent || badge.closest('.dialog, .modal-card')?.textContent || '';
      const found = slots.find(([player]) => normalize(name).includes(normalize(player)));
      badge.classList.add('has-portrait');
      badge.style.setProperty('--cp-portrait-image', portraitSheet);
      badge.style.setProperty('--cp-portrait-position', found?.[1] || slots[0][1]);
    });
  };

  decorate();
  const grid = document.querySelector('#playerGrid');
  if (grid) new MutationObserver(() => decorate(grid)).observe(grid, { childList: true, subtree: true });
  const modal = document.querySelector('#modal');
  if (modal) new MutationObserver(() => decorate(modal)).observe(modal, { childList: true, subtree: true, attributes: true });
}

function installRankingExperience() {
  const summary = document.querySelector('.summary');
  const podium = document.createElement('section');
  podium.className = 'ranking-podium';
  podium.setAttribute('aria-label', 'Pódio atual');
  const renderPodium = () => {
    const rows = [...document.querySelectorAll('#rankingRows tr')].slice(0, 3);
    const fallback = [
      ['1º', 'Falcões da Serra', '1.486 pontos'],
      ['2º', 'Estrela do Norte', '1.421 pontos'],
      ['3º', 'Raio Azul FC', '1.250 pontos']
    ];
    const leaders = rows.length === 3 ? rows.map((row, index) => {
      const cells = row.querySelectorAll('td');
      const name = row.querySelector('b, strong')?.textContent?.trim() || cells[1]?.textContent?.trim() || fallback[index][1];
      const score = [...cells].at(-1)?.textContent?.trim() || fallback[index][2];
      return [`${index + 1}º`, name, score];
    }) : fallback;
    podium.innerHTML = leaders.map(([place, name, score]) => `<article class="podium-card"><span class="place">${place}</span><strong>${escapeHtml(name)}</strong><small>${escapeHtml(score)}</small></article>`).join('');
  };
  renderPodium();
  summary?.insertAdjacentElement('beforebegin', podium);
  const rowsRoot = document.querySelector('#rankingRows');
  if (rowsRoot) new MutationObserver(renderPodium).observe(rowsRoot, { childList: true, subtree: true });

  const form = document.querySelector('#matchForm');
  const panel = form?.closest('.panel');
  if (panel) {
    panel.classList.add('simulator-panel', 'is-collapsed');
    const head = panel.querySelector('.panel-head');
    if (head) {
      const title = head.querySelector('h2, h3, strong, span') || head;
      if (title !== head) title.textContent = 'Simulador de homologação';
      const toggle = document.createElement('button');
      toggle.type = 'button';
      toggle.className = 'toggle-simulator';
      toggle.setAttribute('aria-expanded', 'false');
      toggle.textContent = 'Abrir';
      toggle.addEventListener('click', () => {
        const collapsed = panel.classList.toggle('is-collapsed');
        toggle.setAttribute('aria-expanded', String(!collapsed));
        toggle.textContent = collapsed ? 'Abrir' : 'Fechar';
      });
      head.append(toggle);
    }
  }
}

function normalize(value) {
  return String(value).normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim().toLowerCase();
}

function escapeHtml(value) {
  return String(value).replace(/[&<>'"]/g, (character) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;' }[character]));
}
