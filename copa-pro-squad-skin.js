(() => {
  const source = document.currentScript?.src || location.href;
  const asset = file => new URL(file, source).href;
  if (!document.querySelector('link[data-copa-pro-squad]')) {
    const link = document.createElement('link'); link.rel = 'stylesheet'; link.href = asset('copa-pro-squad.css'); document.head.appendChild(link);
  }
  const current = location.pathname.includes('bloco-8') ? 'tactics' : 'squad';
  const top = document.querySelector('.top');
  if (top && !document.querySelector('.squad-mode')) {
    const nav = document.createElement('nav'); nav.className = 'squad-mode'; nav.setAttribute('aria-label', 'Elenco e táticas');
    const shirt = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m8 4-5 3 3 5 2-1v10h8V11l2 1 3-5-5-3a4 4 0 0 1-8 0z" fill="none" stroke="currentColor" stroke-width="2"/></svg>';
    const board = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 3h16v18H4zM12 3v18M4 12h16M8 7h2M14 16h2" fill="none" stroke="currentColor" stroke-width="2"/></svg>';
    nav.innerHTML = `<a class="${current === 'squad' ? 'current' : ''}" href="${asset('bloco-6-elenco.html')}">${shirt}Elenco e contratos</a><a class="${current === 'tactics' ? 'current' : ''}" href="${asset('bloco-8-taticas.html')}">${board}Táticas e escalação</a>`;
    top.after(nav);
  }
  const modal = document.createElement('div'); modal.className = 'squad-modal'; modal.innerHTML = '<section class="squad-dialog" role="dialog" aria-modal="true" aria-labelledby="squadPlayerTitle"><header class="squad-dialog-head"><h2 id="squadPlayerTitle">Ficha do jogador</h2><button class="squad-close" aria-label="Fechar ficha">×</button></header><div class="squad-dialog-body" id="squadPlayerBody"></div></section>'; document.body.appendChild(modal);
  const toast = document.createElement('div'); toast.className = 'squad-toast'; toast.setAttribute('role', 'status'); toast.setAttribute('aria-live', 'polite'); document.body.appendChild(toast);
  let toastTimer;
  const say = text => { toast.textContent = text; clearTimeout(toastTimer); toast.classList.add('show'); toastTimer = setTimeout(() => toast.classList.remove('show'), 1800); };
  const close = () => modal.classList.remove('open'); modal.querySelector('.squad-close').onclick = close; modal.onclick = e => { if (e.target === modal) close(); }; document.addEventListener('keydown', e => { if (e.key === 'Escape') close(); });
  const portraitPosition = id => ({p1:'0 0',p2:'33.333% 0',p3:'66.666% 0',p4:'100% 0',p5:'0 100%',p6:'33.333% 100%',p7:'66.666% 100%',p8:'100% 100%',p9:'0 0',p10:'33.333% 0',p11:'66.666% 0',p12:'100% 0',p13:'0 100%',p14:'33.333% 100%',p15:'66.666% 100%',p16:'100% 100%',p17:'0 0',p18:'33.333% 0'}[id] || '0 0');
  const openPlayer = card => {
    const id = card.dataset.player || 'p1', name = card.querySelector('b')?.textContent || 'Jogador', meta = [...card.querySelectorAll('span')].map(x => x.textContent.trim()).find(x => x.includes('condição')) || 'Condição disponível', overall = card.querySelector('.ovr')?.textContent || '—', position = card.querySelector('.avatar,.pos-badge')?.textContent.trim() || 'Jogador';
    document.getElementById('squadPlayerTitle').textContent = name;
    document.getElementById('squadPlayerBody').innerHTML = `<div class="player-summary"><div class="player-big-portrait" style="background-position:${portraitPosition(id)}"></div><div><h3>${name}</h3><p>${position} · Turbina FC</p><p>${meta}</p><p>Toque no jogador e depois em uma posição do campo para escalá-lo.</p></div></div><div class="player-data"><div><b>${overall}</b><span>Força geral</span></div><div><b>${meta.match(/\d+%/)?.[0] || '—'}</b><span>Condição</span></div><div><b>8</b><span>Jogos de contrato</span></div></div>`;
    modal.classList.add('open');
  };
  const decorate = () => document.querySelectorAll('[data-player]').forEach(card => {
    if (card.querySelector('.card-info')) return;
    const info = document.createElement('span'); info.className = 'card-info'; info.textContent = 'i'; info.setAttribute('role', 'button'); info.setAttribute('tabindex', '0'); info.setAttribute('aria-label', 'Abrir ficha do jogador');
    info.addEventListener('click', e => { e.preventDefault(); e.stopPropagation(); openPlayer(card); });
    info.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); e.stopPropagation(); openPlayer(card); } });
    card.appendChild(info);
  });
  new MutationObserver(decorate).observe(document.body, { childList: true, subtree: true }); decorate();
  document.addEventListener('click', e => { if (e.target.closest('#save')) setTimeout(() => say(current === 'tactics' ? 'Plano salvo e enviado ao elenco.' : 'Escalação salva e disponível nas táticas.'), 30); });
})();

