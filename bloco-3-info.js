(() => {
  const style = document.createElement('style');
  style.textContent = `
    .info-click{position:relative;cursor:pointer;transition:transform .12s ease,box-shadow .12s ease,border-color .12s ease}
    .info-click:hover{transform:translateY(-2px);border-color:#175a91!important;box-shadow:0 7px 0 #9fcce1,0 15px 26px #0b355b20!important}
    .info-click:focus-visible{outline:4px solid #ffd447;outline-offset:4px}
    .info-chevron{position:absolute;right:9px;top:8px;width:20px;height:20px;display:grid;place-items:center;color:#fff;border:2px solid #fff;border-radius:7px;background:#175a91;box-shadow:0 3px 0 #0b355b;font-size:16px;font-weight:950;line-height:1}
    .resource.info-click{padding-right:34px}.resource.info-click .info-chevron{right:7px;top:9px}
    .season.info-click .info-chevron{right:10px;top:9px}.position.info-click .info-chevron{top:15px;right:15px}
    .team.info-click{padding:9px;border:1px solid transparent;border-radius:12px}.team.info-click .info-chevron{right:3px;top:3px}
    .online.info-click{padding-right:34px}.online.info-click .info-chevron{right:5px;top:4px;width:19px;height:19px}
    .game-modal{position:fixed;inset:0;z-index:200;display:none;place-items:center;padding:18px;background:#0b355b52;backdrop-filter:blur(8px)}
    .game-modal.open{display:grid}.game-dialog{width:min(600px,100%);max-height:min(760px,92vh);overflow:auto;border:2px solid #fff;border-radius:19px;background:#fff;box-shadow:0 9px 0 #0b355b,0 28px 58px #0b355b4d}
    .game-modal-head{position:sticky;top:0;z-index:2;display:flex;align-items:center;justify-content:space-between;gap:12px;padding:17px 19px;color:#fff;background:#175a91}
    .game-modal-head h2{margin:0;font:italic 25px Impact,Haettenschweiler,"Arial Narrow Bold",sans-serif;letter-spacing:.04em;text-transform:uppercase}
    .game-close{width:39px;height:39px;color:#fff;border:2px solid #fff;border-radius:9px;background:#ffffff17;font-size:22px;cursor:pointer}.game-modal-body{padding:19px}
    .info-summary{display:grid;grid-template-columns:1fr auto;align-items:center;gap:16px;padding:17px;border:1px solid #175a9133;border-radius:14px;background:#eff8fc}
    .info-summary small{display:block;color:#57758b;font-size:10px;font-weight:900;text-transform:uppercase}.info-summary strong{display:block;margin-top:3px;color:#175a91;font:italic 46px Impact,Haettenschweiler,"Arial Narrow Bold",sans-serif}.info-summary-badge{padding:10px 12px;color:#126f32;border:1px solid #35b85a66;border-radius:11px;background:#35b85a17;font-size:11px;font-weight:950;text-align:center}
    .info-countdown{margin:13px 0;padding:14px;color:#0b355b;border:1px solid #d2a600;border-radius:12px;background:#fff7cc;text-align:center}.info-countdown small{display:block;color:#76631e;font-size:9px;font-weight:950;text-transform:uppercase}.info-countdown b{display:block;margin-top:4px;font:italic 25px Impact,Haettenschweiler,"Arial Narrow Bold",sans-serif;letter-spacing:.04em}
    .info-section{margin-top:16px}.info-section h3{margin:0 0 9px;color:#175a91;font-size:11px;letter-spacing:.11em;text-transform:uppercase}.detail-list{display:grid;gap:8px}.detail-row{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:11px 12px;border:1px solid #175a912b;border-radius:10px;background:#fff}.detail-row span{color:#57758b;font-size:11px}.detail-row b{font-size:12px;text-align:right}
    .timeline{display:grid;gap:0}.timeline-row{display:grid;grid-template-columns:78px 1fr auto;align-items:center;gap:10px;padding:11px 0;border-bottom:1px solid #175a9129}.timeline-row:last-child{border-bottom:0}.timeline-row time{color:#175a91;font-size:10px;font-weight:950}.timeline-row span{font-size:11px}.timeline-row b{font-size:10px}.positive{color:#147d34}.negative{color:#a33127}
    .schedule-list{display:grid;gap:8px}.schedule-row{display:grid;grid-template-columns:78px 1fr auto;align-items:center;gap:10px;padding:11px 12px;border:1px solid #175a912d;border-radius:11px;background:#f8fcfe}.schedule-date{color:#175a91;font-size:10px;font-weight:950}.schedule-rival b{display:block;font-size:12px}.schedule-rival span{display:block;margin-top:2px;color:#57758b;font-size:9px}.schedule-status{padding:5px 7px;border-radius:999px;background:#35b85a17;color:#126f32;font-size:8px;font-weight:950;text-transform:uppercase}
    .club-mini-grid{display:grid;grid-template-columns:repeat(2,1fr);gap:9px}.club-mini{padding:12px;border:1px solid #175a912e;border-radius:11px;background:#f8fcfe}.club-mini b{display:block;font-size:12px}.club-mini span{display:block;margin-top:3px;color:#57758b;font-size:9px}
    @media(max-width:560px){.info-chevron{transform:scale(.85)}.game-modal{padding:9px}.game-modal-body{padding:14px}.info-summary strong{font-size:38px}.timeline-row,.schedule-row{grid-template-columns:64px 1fr}.timeline-row b,.schedule-status{grid-column:2}.club-mini-grid{grid-template-columns:1fr}}
  `;
  document.head.appendChild(style);

  const modal = document.createElement('div');
  modal.className = 'game-modal';
  modal.innerHTML = '<div class="game-dialog" role="dialog" aria-modal="true"><div class="game-modal-head"><h2 id="gameModalTitle">Detalhes</h2><button class="game-close" aria-label="Fechar">×</button></div><div class="game-modal-body" id="gameModalBody"></div></div>';
  document.body.appendChild(modal);
  const title = modal.querySelector('#gameModalTitle');
  const body = modal.querySelector('#gameModalBody');
  const close = () => modal.classList.remove('open');
  modal.querySelector('.game-close').onclick = close;
  modal.onclick = e => { if (e.target === modal) close(); };
  document.addEventListener('keydown', e => { if (e.key === 'Escape') close(); });

  const seasonEnd = new Date('2026-09-11T23:59:59-03:00');
  const nextMatch = new Date('2026-09-06T18:30:00-03:00');
  const energyReset = new Date(Date.now() + 15 * 60 * 1000);
  const pad = n => String(Math.max(0, n)).padStart(2, '0');
  const countdown = target => {
    const seconds = Math.max(0, Math.floor((target - new Date()) / 1000));
    const d = Math.floor(seconds / 86400);
    const h = Math.floor((seconds % 86400) / 3600);
    const m = Math.floor((seconds % 3600) / 60);
    const s = seconds % 60;
    return d > 0 ? `${d}d ${pad(h)}h ${pad(m)}m` : `${pad(h)}:${pad(m)}:${pad(s)}`;
  };

  const data = {
    rating: () => ({
      title: 'Rating e classificação',
      html: `<div class="info-summary"><div><small>Rating atual</small><strong>1.250</strong></div><div class="info-summary-badge">7º lugar<br>Divisão Prata</div></div><div class="info-countdown"><small>Fechamento da temporada</small><b data-count="season">${countdown(seasonEnd)}</b></div><section class="info-section"><h3>Como o rating muda</h3><div class="detail-list"><div class="detail-row"><span>Vitória contra rival próximo</span><b class="positive">+18 a +30</b></div><div class="detail-row"><span>Empate</span><b>−4 a +8</b></div><div class="detail-row"><span>Derrota</span><b class="negative">−12 a −24</b></div><div class="detail-row"><span>Próxima divisão</span><b>1.400 pontos</b></div></div></section><section class="info-section"><h3>Últimas partidas</h3><div class="timeline"><div class="timeline-row"><time>28 AGO</time><span>2–1 · Estrela Norte</span><b class="positive">+24</b></div><div class="timeline-row"><time>26 AGO</time><span>0–0 · Real Horizonte</span><b class="positive">+3</b></div><div class="timeline-row"><time>24 AGO</time><span>1–2 · União Azul</span><b class="negative">−16</b></div></div></section>`
    }),
    energy: () => ({
      title: 'Energia do time',
      html: `<div class="info-summary"><div><small>Disponível agora</small><strong>8/10</strong></div><div class="info-summary-badge">8 partidas<br>possíveis</div></div><div class="info-countdown"><small>Próximo ponto de energia</small><b data-count="energy">${countdown(energyReset)}</b></div><section class="info-section"><h3>Consumo e recuperação</h3><div class="detail-list"><div class="detail-row"><span>Partida da liga</span><b>−1 energia</b></div><div class="detail-row"><span>Copa especial</span><b>−2 energia</b></div><div class="detail-row"><span>Recuperação automática</span><b>+1 a cada 15 min</b></div><div class="detail-row"><span>Energia cheia</span><b>em cerca de 30 min</b></div></div></section><section class="info-section"><h3>Importante</h3><div class="detail-row"><span>Treinos leves não consomem energia. Você nunca perde progresso por ficar sem energia.</span></div></section>`
    }),
    season: () => ({
      title: 'Temporada 1 · Calendário',
      html: `<div class="info-summary"><div><small>Rodada atual</small><strong>6/10</strong></div><div class="info-summary-badge">63%<br>concluída</div></div><div class="info-countdown"><small>A temporada termina em</small><b data-count="season">${countdown(seasonEnd)}</b></div><section class="info-section"><h3>Datas oficiais</h3><div class="detail-list"><div class="detail-row"><span>Início da temporada</span><b>24/08/2026 · 10:00</b></div><div class="detail-row"><span>Última rodada</span><b>11/09/2026 · 21:00</b></div><div class="detail-row"><span>Entrega das recompensas</span><b>12/09/2026 · 09:00</b></div></div></section><section class="info-section"><h3>Próximas rodadas</h3><div class="schedule-list"><div class="schedule-row"><div class="schedule-date">06 SET<br>18:30</div><div class="schedule-rival"><b>Vila Lunar</b><span>Casa · Arena do Turbina</span></div><i class="schedule-status">Próxima</i></div><div class="schedule-row"><div class="schedule-date">08 SET<br>20:00</div><div class="schedule-rival"><b>Ferroviário 12</b><span>Fora · Estádio Central</span></div><i class="schedule-status">Agendada</i></div><div class="schedule-row"><div class="schedule-date">11 SET<br>21:00</div><div class="schedule-rival"><b>União Azul</b><span>Casa · Última rodada</span></div><i class="schedule-status">Final</i></div></div></section>`
    }),
    position: () => ({
      title: 'Sua posição na tabela',
      html: `<div class="info-summary"><div><small>Classificação atual</small><strong>7º</strong></div><div class="info-summary-badge">Subiu 2<br>nesta semana</div></div><section class="info-section"><h3>Times próximos</h3><div class="detail-list"><div class="detail-row"><span>5º · Atlético Aurora</span><b>1.306</b></div><div class="detail-row"><span>6º · Real Horizonte</span><b>1.288</b></div><div class="detail-row"><span><strong>7º · Turbina FC</strong></span><b class="positive">1.250</b></div><div class="detail-row"><span>8º · Estrela Norte</span><b>1.239</b></div><div class="detail-row"><span>9º · Vila Lunar</span><b>1.218</b></div></div></section><section class="info-section"><h3>Próximo objetivo</h3><div class="info-countdown"><small>Faltam para o 6º lugar</small><b>38 pontos</b></div></section>`
    }),
    schedule: () => ({
      title: 'Próximo jogo',
      html: `<div class="info-summary"><div><small>Domingo · 06/09/2026</small><strong>18:30</strong></div><div class="info-summary-badge">Em casa<br>Liga</div></div><div class="info-countdown"><small>A partida começa em</small><b data-count="match">${countdown(nextMatch)}</b></div><section class="info-section"><h3>Agenda da partida</h3><div class="detail-list"><div class="detail-row"><span>Escalação pode ser alterada até</span><b>18:25</b></div><div class="detail-row"><span>Entrada dos times</span><b>18:28</b></div><div class="detail-row"><span>Início da simulação</span><b>18:30</b></div><div class="detail-row"><span>Duração estimada</span><b>2 a 3 minutos</b></div></div></section><section class="info-section"><h3>Local</h3><div class="detail-row"><span>Arena do Turbina · Público estimado</span><b>12.400</b></div></section>`
    }),
    opponent: () => ({
      title: 'Raio-X do Vila Lunar',
      html: `<div class="info-summary"><div><small>Força geral</small><strong>76</strong></div><div class="info-summary-badge">9º lugar<br>1.218 rating</div></div><section class="info-section"><h3>Características</h3><div class="club-mini-grid"><div class="club-mini"><b>Ataque · 79</b><span>Finaliza bastante pelo centro.</span></div><div class="club-mini"><b>Meio · 74</b><span>Perde posse sob pressão.</span></div><div class="club-mini"><b>Defesa · 75</b><span>Forte nas bolas aéreas.</span></div><div class="club-mini"><b>Energia · 7/10</b><span>Pode cansar após 70 minutos.</span></div></div></section><section class="info-section"><h3>Dica do técnico</h3><div class="detail-row"><span>Use velocidade pela direita e pressão equilibrada. Não é garantia de vitória: formação e força continuam contando.</span></div></section>`
    }),
    online: () => ({
      title: 'Técnicos conectados',
      html: `<div class="info-summary"><div><small>Online agora</small><strong>142</strong></div><div class="info-summary-badge">38 na sua<br>divisão</div></div><section class="info-section"><h3>Atividade ao vivo</h3><div class="detail-list"><div class="detail-row"><span>Jogando partidas</span><b>54 técnicos</b></div><div class="detail-row"><span>Montando elenco</span><b>31 técnicos</b></div><div class="detail-row"><span>No mercado</span><b>22 técnicos</b></div><div class="detail-row"><span>Disponíveis para amistoso</span><b>35 técnicos</b></div></div></section><div class="info-countdown"><small>Próxima atualização</small><b>em menos de 1 minuto</b></div>`
    })
  };

  const open = key => {
    const d = data[key]();
    title.textContent = d.title;
    body.innerHTML = d.html;
    modal.classList.add('open');
  };

  const makeClickable = (el, key, label) => {
    if (!el) return;
    el.classList.add('info-click');
    el.setAttribute('role', 'button');
    el.setAttribute('tabindex', '0');
    el.setAttribute('aria-label', label);
    const chevron = document.createElement('span');
    chevron.className = 'info-chevron';
    chevron.setAttribute('aria-hidden', 'true');
    chevron.textContent = '›';
    el.appendChild(chevron);
    el.addEventListener('click', e => { e.stopPropagation(); open(key); });
    el.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); open(key); } });
  };

  const resources = document.querySelectorAll('.resource');
  makeClickable(resources[0], 'rating', 'Abrir detalhes do rating');
  makeClickable(resources[1], 'energy', 'Abrir detalhes da energia');
  makeClickable(document.querySelector('.season'), 'season', 'Abrir calendário da temporada');
  makeClickable(document.querySelector('.position'), 'position', 'Abrir classificação completa');
  makeClickable(document.querySelector('.match .tag'), 'schedule', 'Abrir data e horário do próximo jogo');
  makeClickable(document.querySelector('.team.away'), 'opponent', 'Abrir análise do adversário');
  makeClickable(document.querySelector('.online'), 'online', 'Abrir atividade dos técnicos online');

  setInterval(() => {
    const season = modal.querySelector('[data-count="season"]');
    const match = modal.querySelector('[data-count="match"]');
    const energy = modal.querySelector('[data-count="energy"]');
    if (season) season.textContent = countdown(seasonEnd);
    if (match) match.textContent = countdown(nextMatch);
    if (energy) energy.textContent = countdown(energyReset);
  }, 1000);
})();
