const route = location.pathname.toLowerCase();
const isStudio = route.includes('bloco-2-estudio');
const isClub = route.includes('bloco-2-clube');
const isFacilities = route.includes('bloco-11-estadio');

if (isStudio || isClub || isFacilities) {
  document.body.classList.add('clubhouse-editorial');
  if (isStudio) document.body.classList.add('studio-editorial');
  if (isClub) document.body.classList.add('club-editorial');
  if (isFacilities) document.body.classList.add('facilities-editorial');
  installNavigation();
  installGuide();
  if (isStudio) installIdentityCheck();
  if (isFacilities) installFacilityDetails();
}

function installNavigation() {
  if (document.querySelector('.clubhouse-nav')) return;
  const nav = document.createElement('nav');
  nav.className = 'clubhouse-nav';
  nav.setAttribute('aria-label', 'Áreas do clube');
  nav.innerHTML = `
    <a href="./bloco-2-clube.html" ${isClub ? 'aria-current="page"' : ''}>Identidade rápida</a>
    <a href="./bloco-2-estudio.html" ${isStudio ? 'aria-current="page"' : ''}>Estúdio completo</a>
    <a href="./bloco-11-estadio.html" ${isFacilities ? 'aria-current="page"' : ''}>Estádio e obras</a>`;
  document.querySelector('.topbar, .top, header')?.insertAdjacentElement('afterend', nav);
}

function installGuide() {
  const guide = document.createElement('section');
  guide.className = 'clubhouse-guide';
  const content = isFacilities
    ? ['03', 'Construa sem vantagem injusta', 'Veja custo, prazo e benefício antes de cada obra. O estádio aumenta renda e identidade, nunca força escondida.', '4 áreas · 5 níveis']
    : isStudio
      ? ['02', 'Sua identidade em cada partida', 'Brasão, três uniformes, personalidade, torcida e Paint livre ficam reunidos num estúdio que salva suas escolhas.', 'Salvamento local']
      : ['01', 'Comece simples e aprofunde quando quiser', 'Monte a base do clube aqui e use o Estúdio completo quando quiser desenhar cada detalhe.', 'Modo guiado'];
  guide.innerHTML = `<b class="clubhouse-guide-index">${content[0]}</b><div><strong>${content[1]}</strong><p>${content[2]}</p></div><span class="clubhouse-guide-state">${content[3]}</span>`;
  document.querySelector('.clubhouse-nav')?.insertAdjacentElement('afterend', guide);
}

function installIdentityCheck() {
  const preview = document.querySelector('.preview-stats, .preview-stage');
  if (!preview || document.querySelector('.identity-check')) return;
  const check = document.createElement('aside');
  check.className = 'identity-check';
  check.setAttribute('aria-live', 'polite');
  preview.insertAdjacentElement('afterend', check);

  const update = () => {
    const styles = getComputedStyle(document.documentElement);
    const a = styles.getPropertyValue('--club-a').trim() || '#175a91';
    const b = styles.getPropertyValue('--club-b').trim() || '#ffd447';
    const ratio = contrast(a, b);
    const good = ratio >= 3;
    check.classList.toggle('warn', !good);
    check.innerHTML = `<b>${good ? 'OK' : '!'}</b><div><strong>${good ? 'Brasão legível em jogo' : 'Cores muito parecidas'}</strong><span>Contraste ${ratio.toFixed(1)}:1 · ${good ? 'funciona em cartas pequenas e placares' : 'troque uma das cores para destacar o símbolo'}</span></div>`;
  };
  document.addEventListener('click', (event) => { if (event.target.closest('.swatch, #random')) requestAnimationFrame(update); });
  document.addEventListener('input', (event) => { if (event.target.matches('input[type="color"]')) requestAnimationFrame(update); });
  update();
}

function installFacilityDetails() {
  const dialog = document.createElement('dialog');
  dialog.className = 'clubhouse-dialog';
  dialog.innerHTML = '<div class="clubhouse-dialog-head"><strong id="facilityDialogTitle">Detalhes da instalação</strong><button type="button" aria-label="Fechar">Fechar</button></div><div class="clubhouse-dialog-body" id="facilityDialogBody"></div>';
  document.body.append(dialog);
  dialog.querySelector('button').addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', (event) => { if (event.target === dialog) dialog.close(); });

  const decorate = () => {
    document.querySelectorAll('.facility').forEach((facility) => {
      if (facility.querySelector('.facility-more')) return;
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'facility-more';
      button.textContent = 'Ver impacto completo';
      button.addEventListener('click', () => {
        const title = facility.querySelector('h3')?.textContent?.trim() || 'Instalação';
        const benefit = facility.querySelector('.quote strong')?.textContent?.trim() || 'Benefício calculado pelo nível atual.';
        const level = facility.querySelector('.level')?.textContent?.trim() || '';
        dialog.querySelector('#facilityDialogTitle').textContent = title;
        dialog.querySelector('#facilityDialogBody').innerHTML = `<strong>${escapeHtml(level)}</strong><p>${escapeHtml(benefit)}</p><p>Antes de confirmar, o jogo mostra o custo, o tempo de conclusão e o efeito exato. Nenhuma instalação adiciona força secreta ao time.</p>`;
        dialog.showModal();
      });
      facility.append(button);
    });
  };
  decorate();
  const root = document.querySelector('#facilities');
  if (root) new MutationObserver(decorate).observe(root, { childList: true });
}

function contrast(a, b) {
  const l1 = luminance(a);
  const l2 = luminance(b);
  return (Math.max(l1, l2) + .05) / (Math.min(l1, l2) + .05);
}

function luminance(hex) {
  const clean = hex.replace('#', '');
  const full = clean.length === 3 ? clean.split('').map((c) => c + c).join('') : clean.padEnd(6, '0');
  const values = [0, 2, 4].map((i) => parseInt(full.slice(i, i + 2), 16) / 255).map((v) => v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4);
  return .2126 * values[0] + .7152 * values[1] + .0722 * values[2];
}

function escapeHtml(value) {
  return String(value).replace(/[&<>'"]/g, (character) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', "'": '&#39;', '"': '&quot;' }[character]));
}
