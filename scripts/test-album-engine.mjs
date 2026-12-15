import assert from 'node:assert/strict';
import {
  ALBUM_SCHEMA_VERSION,
  advanceMatch,
  calculateSquadSummary,
  comparePlayers,
  createAlbumState,
  evaluateUnlocks,
  filterAndSortPlayers,
  hydrateAlbumState,
  refreshEnergy,
  renewContract,
  selectForComparison,
  serializeAlbumState,
  toggleFavorite,
  trainPlayer,
  xpRequired
} from '../src/domain/album-engine.mjs';

const players = Array.from({ length: 12 }, (_, index) => ({
  id: index + 1,
  name: index === 0 ? 'Kauã Silva' : `Jogador ${index + 1}`,
  pos: index === 0 ? 'MEI' : index < 4 ? 'ATA' : index < 8 ? 'DEF' : 'GOL',
  rarity: index % 2 ? 'raro' : 'comum',
  level: index === 0 ? 4 : 2,
  xp: index === 0 ? xpRequired(4) - 40 : 0,
  overall: 70 + index,
  potential: 85 + Math.min(index, 5),
  energy: 10,
  contract: 20,
  stats: { Passe: 70 + index, Velocidade: 80 - index },
  unlock: index === 11 ? { type: 'wins', value: 1 } : null
}));

const now = new Date('2026-08-30T12:00:00-03:00');

{
  const state = createAlbumState(players, now);
  assert.equal(state.schemaVersion, ALBUM_SCHEMA_VERSION);
  assert.equal(Object.keys(state.players).length, 12);
  assert.equal(state.players[12].unlocked, false);
  assert.equal(state.profile.trainingTokens, 3);
}

{
  let state = createAlbumState(players, now);
  ({ state } = toggleFavorite(state, 1));
  assert.equal(state.players[1].favorite, true);
  const favorites = filterAndSortPlayers(players, state, { favoritesOnly: true });
  assert.deepEqual(favorites.map(player => player.id), [1]);
  const search = filterAndSortPlayers(players, state, { search: 'kau' });
  assert.deepEqual(search.map(player => player.id), [1]);
  const attack = filterAndSortPlayers(players, state, { position: 'ATA' });
  assert.equal(attack.every(player => player.pos === 'ATA'), true);
}

{
  const initial = createAlbumState(players, now);
  const result = trainPlayer(initial, players, 1, 'balanced', now);
  assert.equal(result.ok, true);
  assert.equal(result.levelsGained, 1);
  assert.equal(result.overallGained, 1);
  assert.equal(result.state.profile.trainingTokens, 2);
  assert.equal(result.state.players[1].energy, 8);
}

{
  let state = createAlbumState(players, now);
  state.profile.trainingTokens = 0;
  const result = trainPlayer(state, players, 1, 'balanced', now);
  assert.equal(result.ok, false);
  assert.equal(result.reason, 'NO_TRAINING_TOKENS');
}

{
  let state = createAlbumState(players, now);
  state.profile.energy = 6;
  const later = new Date(now.getTime() + 31 * 60 * 1000);
  const result = refreshEnergy(state, later);
  assert.equal(result.recovered, 2);
  assert.equal(result.state.profile.energy, 8);
}

{
  const state = createAlbumState(players, now);
  const lineup = players.slice(0, 11).map(player => player.id);
  const result = advanceMatch(state, players, lineup, 'win', now);
  assert.equal(result.ok, true);
  assert.equal(result.ratingDelta, 24);
  assert.equal(result.state.progress.wins, 1);
  assert.equal(result.state.profile.energy, 7);
  assert.equal(result.state.players[1].contractMatches, 19);
  assert.deepEqual(result.unlockedIds, [12]);
}

{
  let state = createAlbumState(players, now);
  ({ state } = selectForComparison(state, 1));
  ({ state } = selectForComparison(state, 2));
  const result = comparePlayers(players, state);
  assert.equal(result.ready, true);
  assert.equal(result.rows.find(row => row.key === 'overall').winner, 'right');
}

{
  let state = createAlbumState(players, now);
  state.progress.wins = 1;
  const result = evaluateUnlocks(state, players);
  assert.deepEqual(result.unlockedIds, [12]);
  assert.equal(result.state.players[12].unlocked, true);
}

{
  let state = createAlbumState(players, now);
  state.profile.coins = 100;
  const result = renewContract(state, 1, 20);
  assert.equal(result.ok, true);
  assert.equal(result.cost, 40);
  assert.equal(result.state.profile.coins, 60);
  assert.equal(result.state.players[1].contractMatches, 40);
}

{
  const state = createAlbumState(players, now);
  const summary = calculateSquadSummary(players, state, players.slice(0, 11).map(player => player.id));
  assert.equal(summary.overall > 0, true);
  assert.equal(summary.energy, 100);
  assert.equal(summary.chemistry >= 60, true);
}

{
  let state = createAlbumState(players, now);
  ({ state } = toggleFavorite(state, 1));
  const serialized = serializeAlbumState(state);
  const hydrated = hydrateAlbumState(serialized, players, now);
  assert.equal(hydrated.players[1].favorite, true);
  const migrated = hydrateAlbumState({ favorites: [2] }, players, now);
  assert.equal(migrated.players[2].favorite, true);
}

console.log('album-engine: 10 grupos de regras validados com sucesso');
