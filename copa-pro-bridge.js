const MAIN_PREFIX = 'copaProV2:';
const page = location.pathname.split('/').pop() || '';

const moduleToScreen = new Map([
  ['bloco-3-central.html', 'home'],
  ['bloco-6-elenco.html', 'squad'],
  ['bloco-8-taticas.html', 'squad'],
  ['bloco-7-partida.html', 'play'],
  ['bloco-2-clube.html', 'club'],
  ['bloco-2-estudio.html', 'club'],
  ['bloco-4-album.html', 'club'],
  ['bloco-10-evolucao.html', 'club'],
  ['bloco-11-estadio.html', 'club'],
  ['bloco-12-social.html', 'club'],
  ['bloco-5-ranking.html', 'rank']
]);

const rosterNames = Object.freeze({
  p1:'Caio Muralha',p2:'Iago Lima',p3:'Davi Rocha',p4:'Léo Vidal',p5:'Enzo Melo',p6:'Ravi Veloz',p7:'Noah Costa',p8:'Breno Luz',
  p9:'Kauã Silva',p10:'Theo Reis',p11:'Gui Falcão',p12:'Nico Santos',p13:'João Trovão',p14:'Lucca Dias',p15:'Maya Freire',p16:'Samuel Pires',p17:'Tomás Reis',p18:'Pedro Sol'
});

function safeJson(value, fallback = null) {
  try { return value ? JSON.parse(value) : fallback; } catch { return fallback; }
}

function candidateKeys() {
  const remembered = sessionStorage.getItem('copaPro:activeClubKey');
  const keys = Object.keys(localStorage).filter((key) => key.startsWith(MAIN_PREFIX));
  const preferred = [remembered, ...keys.filter((key) => key !== `${MAIN_PREFIX}visitante`), `${MAIN_PREFIX}visitante`, ...keys].filter(Boolean);
  return [...new Set(preferred)];
}

function activeRecord() {
  for (const key of candidateKeys()) {
    const club = safeJson(localStorage.getItem(key));
    if (club?.name && Array.isArray(club.players)) {
      sessionStorage.setItem('copaPro:activeClubKey', key);
      return { key, club };
    }
  }
  return null;
}

function saveClub(next, message = 'Alteração sincronizada com o jogo principal.') {
  const record = activeRecord();
  if (!record) return false;
  localStorage.setItem(record.key, JSON.stringify(next));
  window.dispatchEvent(new CustomEvent('copa-pro:club-updated', { detail: next }));
  notify(message);
  return true;
}

function patchClub(partial, message) {
  const record = activeRecord();
  if (!record) return false;
  return saveClub({ ...record.club, ...partial }, message);
}

function markServerSync(kind) {
  const record = activeRecord();
  if (!record) return;
  const pending = { ...(record.club._pending_server_sync || {}), [kind]: true, updatedAt: new Date().toISOString() };
  localStorage.setItem(record.key, JSON.stringify({ ...record.club, _pending_server_sync: pending }));
}

function syncIdentity() {
  const record = activeRecord();
  if (!record) return;
  const { club } = record;
  document.documentElement.style.setProperty('--club-a', club.primary_color || '#175a91');
  document.documentElement.style.setProperty('--club-b', club.secondary_color || '#ffd447');
  document.documentElement.style.setProperty('--kit-a', club.primary_color || '#175a91');
  document.documentElement.style.setProperty('--kit-b', club.secondary_color || '#ffd447');
  ['headerName','headName','previewName'].forEach((id) => { const element = document.getElementById(id); if (element) element.textContent = club.name; });
  document.querySelectorAll('.club-head strong').forEach((element) => { element.textContent = club.name; });
}

function installSessionBar() {
  if (document.querySelector('.cp-session-bridge')) return;
  const record = activeRecord();
  const bar = document.createElement('aside');
  bar.className = 'cp-session-bridge';
  bar.setAttribute('aria-label', 'Sessão atual do jogo');
  const targetScreen = moduleToScreen.get(page) || 'home';
  bar.innerHTML = `<div class="cp-session-identity"><small>${record ? 'Clube conectado' : 'Modo visitante'}</small><strong>${escapeHtml(record?.club?.name || 'Conheça o módulo e volte ao jogo')}</strong></div><a class="cp-session-return" href="./index.html?arena=1&screen=${targetScreen}">Voltar ao jogo</a>`;
  document.body.insertAdjacentElement('afterbegin', bar);
}

function installStyles() {
  if (document.querySelector('link[data-copa-pro-bridge]')) return;
  const link = document.createElement('link');
  link.rel = 'stylesheet';
  link.href = './copa-pro-bridge.css';
  link.dataset.copaProBridge = '';
  document.head.append(link);
}

function installStudioSync() {
  if (page !== 'bloco-2-estudio.html') return;
  const button = document.getElementById('save');
  if (!button) return;
  button.addEventListener('click', () => setTimeout(() => {
    const studio = safeJson(localStorage.getItem('copa-pro-club-studio'));
    if (!studio) return;
    const shape = String(studio.shape || '').split(/\s+/).filter(Boolean).at(-1) || 'classic';
    const emblem = String(studio.icon || '').replace('#i-', '') || 'star';
    const kitPattern = String(studio.jersey || '').split(/\s+/).filter(Boolean).at(-1) || 'solid';
    patchClub({
      name: studio.name,
      primary_color: String(studio.clubA || '').trim(),
      secondary_color: String(studio.clubB || '').trim(),
      crest_shape: shape,
      crest_emblem: emblem,
      kit_pattern: kitPattern,
      club_soul: studio.soul,
      city: studio.city,
      motto: studio.motto
    }, 'Identidade salva no clube principal.');
    markServerSync('identity');
    syncIdentity();
  }, 0));
}

function installLineupSync() {
  if (!['bloco-6-elenco.html','bloco-8-taticas.html'].includes(page)) return;
  const button = document.getElementById('save');
  if (!button) return;
  button.addEventListener('click', () => setTimeout(() => {
    const lineup = safeJson(localStorage.getItem('copa-pro-shared-lineup-v1'));
    const record = activeRecord();
    if (!lineup || !record) return;
    const starterNames = new Set(Object.values(lineup.slots || {}).filter(Boolean).map((id) => rosterNames[id] || record.club.players.find((player) => String(player.id) === String(id))?.name).filter(Boolean));
    const players = record.club.players.map((player) => ({ ...player, starter: starterNames.has(player.name) }));
    const patch = { players, formation: lineup.formationId || '4-3-3', tactic: lineup.tactic || record.club.tactic };
    if (page === 'bloco-8-taticas.html') patch.tactical_plan = safeJson(localStorage.getItem('copa-pro-shared-tactics-v1'));
    patchClub(patch, page.includes('taticas') ? 'Plano tático sincronizado com o clube.' : 'Escalação sincronizada com o clube.');
    markServerSync(page.includes('taticas') ? 'tactics' : 'lineup');
  }, 0));
}

let notifyTimer;
function notify(message) {
  let box = document.querySelector('.cp-save-state');
  if (!box) { box = document.createElement('div'); box.className = 'cp-save-state'; box.setAttribute('role', 'status'); document.body.append(box); }
  box.textContent = message;
  box.classList.add('show');
  clearTimeout(notifyTimer);
  notifyTimer = setTimeout(() => box.classList.remove('show'), 2600);
}

function escapeHtml(value) {
  return String(value).replace(/[&<>'"]/g, (character) => ({ '&':'&amp;','<':'&lt;','>':'&gt;',"'":'&#39;','"':'&quot;' }[character]));
}

installStyles();
installSessionBar();
syncIdentity();
installStudioSync();
installLineupSync();

if ('serviceWorker' in navigator && location.protocol !== 'file:') {
  window.addEventListener('load', () => navigator.serviceWorker.register('./sw.js').catch(() => {}), { once: true });
}

window.CopaProBridge = Object.freeze({ activeRecord, patchClub, syncIdentity });
