export const ALBUM_SCHEMA_VERSION = 1;
export const ENERGY_REGEN_MS = 15 * 60 * 1000;

const clamp = (value, min, max) => Math.min(max, Math.max(min, Number(value) || 0));
const clone = value => JSON.parse(JSON.stringify(value));

export function xpRequired(level) {
  return 200 + Math.max(1, level) * 50;
}

export function createAlbumState(players, now = new Date()) {
  const playerState = {};
  for (const player of players) {
    playerState[player.id] = {
      unlocked: player.unlock == null,
      favorite: false,
      level: player.level,
      xp: player.xp || 0,
      overall: player.overall,
      energy: player.energy ?? 10,
      contractMatches: player.contract ?? 30,
      trainingSessions: 0,
      lastTrainingAt: null
    };
  }
  return {
    schemaVersion: ALBUM_SCHEMA_VERSION,
    updatedAt: now.toISOString(),
    profile: {
      trainingTokens: 3,
      coins: 130,
      energy: 8,
      maxEnergy: 10,
      lastEnergyAt: now.toISOString()
    },
    progress: {
      matches: 0,
      wins: 0,
      draws: 0,
      losses: 0,
      rating: 1250,
      completedTrainings: 0
    },
    players: playerState,
    comparison: []
  };
}

function migrateLegacy(raw, players, now) {
  const state = createAlbumState(players, now);
  if (Array.isArray(raw?.favorites)) {
    for (const id of raw.favorites) {
      if (state.players[id]) state.players[id].favorite = true;
    }
  }
  return state;
}

export function hydrateAlbumState(raw, players, now = new Date()) {
  let parsed = raw;
  if (typeof raw === 'string') {
    try { parsed = JSON.parse(raw); } catch { return createAlbumState(players, now); }
  }
  if (!parsed || parsed.schemaVersion !== ALBUM_SCHEMA_VERSION) {
    return migrateLegacy(parsed, players, now);
  }
  const base = createAlbumState(players, now);
  const state = clone(base);
  state.updatedAt = parsed.updatedAt || base.updatedAt;
  state.profile = { ...base.profile, ...(parsed.profile || {}) };
  state.profile.trainingTokens = clamp(state.profile.trainingTokens, 0, 99);
  state.profile.coins = Math.max(0, Number(state.profile.coins) || 0);
  state.profile.maxEnergy = clamp(state.profile.maxEnergy, 1, 99);
  state.profile.energy = clamp(state.profile.energy, 0, state.profile.maxEnergy);
  state.progress = { ...base.progress, ...(parsed.progress || {}) };
  state.progress.rating = clamp(state.progress.rating, 0, 9999);
  for (const player of players) {
    const incoming = parsed.players?.[player.id];
    if (!incoming) continue;
    const current = state.players[player.id];
    Object.assign(current, incoming);
    current.level = clamp(current.level, 1, 100);
    current.overall = clamp(current.overall, 1, player.potential);
    current.energy = clamp(current.energy, 0, 10);
    current.contractMatches = clamp(current.contractMatches, 0, 999);
    current.xp = clamp(current.xp, 0, xpRequired(current.level));
    current.unlocked = Boolean(current.unlocked);
    current.favorite = Boolean(current.favorite);
  }
  state.comparison = Array.isArray(parsed.comparison)
    ? parsed.comparison.filter(id => state.players[id]?.unlocked).slice(0, 2)
    : [];
  return refreshEnergy(state, now).state;
}

export function serializeAlbumState(state) {
  return JSON.stringify({ ...state, schemaVersion: ALBUM_SCHEMA_VERSION });
}

export function refreshEnergy(inputState, now = new Date()) {
  const state = clone(inputState);
  const last = new Date(state.profile.lastEnergyAt || now);
  const elapsed = Math.max(0, now.getTime() - last.getTime());
  const recovered = Math.floor(elapsed / ENERGY_REGEN_MS);
  if (recovered > 0) {
    state.profile.energy = clamp(state.profile.energy + recovered, 0, state.profile.maxEnergy);
    state.profile.lastEnergyAt = new Date(last.getTime() + recovered * ENERGY_REGEN_MS).toISOString();
  }
  state.updatedAt = now.toISOString();
  const nextAt = new Date(new Date(state.profile.lastEnergyAt).getTime() + ENERGY_REGEN_MS);
  return { state, recovered, nextEnergyAt: nextAt.toISOString() };
}

export function toggleFavorite(inputState, playerId) {
  const state = clone(inputState);
  const player = state.players[playerId];
  if (!player?.unlocked) return { state, changed: false, reason: 'PLAYER_LOCKED' };
  player.favorite = !player.favorite;
  return { state, changed: true, favorite: player.favorite };
}

export function filterAndSortPlayers(players, state, options = {}) {
  const search = String(options.search || '').trim().toLocaleLowerCase('pt-BR');
  const position = options.position || 'all';
  const rarity = options.rarity || 'all';
  const favoritesOnly = Boolean(options.favoritesOnly);
  const includeLocked = options.includeLocked !== false;
  const result = players.filter(player => {
    const saved = state.players[player.id];
    if (!saved) return false;
    if (!includeLocked && !saved.unlocked) return false;
    if (search && !player.name.toLocaleLowerCase('pt-BR').includes(search)) return false;
    if (position !== 'all' && player.pos !== position) return false;
    if (rarity !== 'all' && player.rarity !== rarity) return false;
    if (favoritesOnly && !saved.favorite) return false;
    return true;
  });
  const sort = options.sort || 'overall';
  const value = player => {
    const saved = state.players[player.id];
    if (sort === 'potential') return player.potential;
    if (sort === 'energy') return saved.energy;
    if (sort === 'level') return saved.level;
    return saved.overall;
  };
  result.sort((a, b) => sort === 'name'
    ? a.name.localeCompare(b.name, 'pt-BR')
    : value(b) - value(a) || a.name.localeCompare(b.name, 'pt-BR'));
  return result;
}

export function trainPlayer(inputState, players, playerId, trainingType = 'balanced', now = new Date()) {
  const state = clone(inputState);
  const saved = state.players[playerId];
  const player = players.find(item => item.id === playerId);
  if (!saved || !player) return { state, ok: false, reason: 'PLAYER_NOT_FOUND' };
  if (!saved.unlocked) return { state, ok: false, reason: 'PLAYER_LOCKED' };
  if (state.profile.trainingTokens < 1) return { state, ok: false, reason: 'NO_TRAINING_TOKENS' };
  if (saved.energy < 2) return { state, ok: false, reason: 'LOW_PLAYER_ENERGY' };
  if (saved.overall >= player.potential && saved.level >= 100) {
    return { state, ok: false, reason: 'MAX_POTENTIAL' };
  }
  const gains = { light: 45, balanced: 80, intense: 120 };
  const costs = { light: 1, balanced: 2, intense: 3 };
  const xpGain = gains[trainingType] || gains.balanced;
  const energyCost = costs[trainingType] || costs.balanced;
  if (saved.energy < energyCost) return { state, ok: false, reason: 'LOW_PLAYER_ENERGY' };
  state.profile.trainingTokens -= 1;
  state.progress.completedTrainings += 1;
  saved.trainingSessions += 1;
  saved.lastTrainingAt = now.toISOString();
  saved.energy -= energyCost;
  saved.xp += xpGain;
  let levelsGained = 0;
  let overallGained = 0;
  while (saved.xp >= xpRequired(saved.level) && saved.level < 100) {
    saved.xp -= xpRequired(saved.level);
    saved.level += 1;
    levelsGained += 1;
    if (saved.overall < player.potential) {
      saved.overall += 1;
      overallGained += 1;
    }
  }
  state.updatedAt = now.toISOString();
  return { state, ok: true, xpGain, energyCost, levelsGained, overallGained };
}

export function selectForComparison(inputState, playerId) {
  const state = clone(inputState);
  if (!state.players[playerId]?.unlocked) return { state, ok: false, reason: 'PLAYER_LOCKED' };
  if (state.comparison.includes(playerId)) return { state, ok: false, reason: 'ALREADY_SELECTED' };
  state.comparison = [...state.comparison, playerId].slice(-2);
  return { state, ok: true, ready: state.comparison.length === 2 };
}

export function comparePlayers(players, state) {
  if (state.comparison.length !== 2) return { ready: false, rows: [] };
  const [leftId, rightId] = state.comparison;
  const left = players.find(item => item.id === leftId);
  const right = players.find(item => item.id === rightId);
  if (!left || !right) return { ready: false, rows: [] };
  const keys = [...new Set([...Object.keys(left.stats || {}), ...Object.keys(right.stats || {})])];
  const rows = [
    { key: 'overall', left: state.players[leftId].overall, right: state.players[rightId].overall },
    { key: 'potential', left: left.potential, right: right.potential },
    ...keys.map(key => ({ key, left: left.stats?.[key] || 0, right: right.stats?.[key] || 0 }))
  ].map(row => ({ ...row, winner: row.left === row.right ? 'tie' : row.left > row.right ? 'left' : 'right' }));
  return { ready: true, left, right, rows };
}

export function advanceMatch(inputState, players, lineupIds, result, now = new Date()) {
  const state = clone(inputState);
  const uniqueLineup = [...new Set(lineupIds)].filter(id => state.players[id]?.unlocked).slice(0, 11);
  if (uniqueLineup.length !== 11) return { state, ok: false, reason: 'INVALID_LINEUP' };
  if (state.profile.energy < 1) return { state, ok: false, reason: 'NO_TEAM_ENERGY' };
  state.profile.energy -= 1;
  state.progress.matches += 1;
  const ratingDelta = result === 'win' ? 24 : result === 'draw' ? 3 : -16;
  if (result === 'win') state.progress.wins += 1;
  else if (result === 'draw') state.progress.draws += 1;
  else state.progress.losses += 1;
  state.progress.rating = Math.max(0, state.progress.rating + ratingDelta);
  for (const id of uniqueLineup) {
    const saved = state.players[id];
    saved.contractMatches = Math.max(0, saved.contractMatches - 1);
    saved.energy = Math.max(0, saved.energy - 1);
    saved.xp = Math.min(xpRequired(saved.level), saved.xp + (result === 'win' ? 35 : 20));
  }
  state.updatedAt = now.toISOString();
  const unlocks = evaluateUnlocks(state, players);
  return { state: unlocks.state, ok: true, ratingDelta, unlockedIds: unlocks.unlockedIds };
}

export function renewContract(inputState, playerId, matches = 20) {
  const state = clone(inputState);
  const player = state.players[playerId];
  if (!player?.unlocked) return { state, ok: false, reason: 'PLAYER_NOT_AVAILABLE' };
  const amount = clamp(matches, 1, 100);
  const cost = Math.ceil(amount / 5) * 10;
  if (state.profile.coins < cost) return { state, ok: false, reason: 'NOT_ENOUGH_COINS', cost };
  state.profile.coins -= cost;
  player.contractMatches += amount;
  return { state, ok: true, cost, contractMatches: player.contractMatches };
}

function criterionMet(unlock, state) {
  if (!unlock) return true;
  if (unlock.type === 'wins') return state.progress.wins >= unlock.value;
  if (unlock.type === 'rating') return state.progress.rating >= unlock.value;
  if (unlock.type === 'trainings') return state.progress.completedTrainings >= unlock.value;
  if (unlock.type === 'matches') return state.progress.matches >= unlock.value;
  return false;
}

export function evaluateUnlocks(inputState, players) {
  const state = clone(inputState);
  const unlockedIds = [];
  for (const player of players) {
    const saved = state.players[player.id];
    if (!saved || saved.unlocked || !criterionMet(player.unlock, state)) continue;
    saved.unlocked = true;
    unlockedIds.push(player.id);
  }
  return { state, unlockedIds };
}

export function calculateSquadSummary(players, state, lineupIds) {
  const lineup = lineupIds
    .map(id => players.find(player => player.id === id))
    .filter(Boolean)
    .slice(0, 11);
  if (!lineup.length) return { overall: 0, energy: 0, chemistry: 0, expiringContracts: 0 };
  const saved = lineup.map(player => state.players[player.id]);
  const overall = Math.round(saved.reduce((sum, item) => sum + item.overall, 0) / saved.length);
  const energy = Math.round(saved.reduce((sum, item) => sum + item.energy, 0) / saved.length * 10);
  const naturalPositions = new Set(lineup.map(player => player.pos)).size;
  const chemistry = clamp(60 + naturalPositions * 5 + Math.min(20, state.progress.matches * 2), 0, 100);
  const expiringContracts = saved.filter(item => item.contractMatches <= 5).length;
  return { overall, energy, chemistry, expiringContracts };
}
