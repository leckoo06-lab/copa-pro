import assert from 'node:assert/strict';
import {
  PLACEMENT_MATCHES,
  assignSeasonZones,
  buildLeagueTable,
  buildSeasonRanking,
  calculateRatingExchange,
  createRankingState,
  divisionFromRating,
  getClubRankingSummary,
  hydrateRankingState,
  paginateRanking,
  recordCompletedMatch,
  seasonRewardForPosition,
  selectFairOpponent,
  serializeRankingState
} from '../src/domain/ranking-engine.mjs';

const at = '2026-08-30T12:00:00.000Z';
const clubs = [
  { id: 'a', clubName: 'Turbina FC', nick: 'Mister10', rating: 1240, played: 3, wins: 2, draws: 1, goalsFor: 7, goalsAgainst: 3, points: 7 },
  { id: 'b', clubName: 'Feras FC', nick: 'BolaDeOuro', rating: 1210, played: 3, wins: 2, draws: 0, losses: 1, goalsFor: 6, goalsAgainst: 3, points: 6 },
  { id: 'c', clubName: 'Trovão Azul', nick: 'TheoCraque', rating: 1100, played: 2, wins: 1, draws: 1, goalsFor: 3, goalsAgainst: 2, points: 4 },
  { id: 'd', clubName: 'Clube da Maya', nick: 'Maya10', rating: 980, played: 3, wins: 0, draws: 1, losses: 2, goalsFor: 2, goalsAgainst: 8, points: 1 }
];

let groups = 0;
const test = (name, fn) => { fn(); groups += 1; };

test('divisões têm fronteiras determinísticas', () => {
  assert.equal(divisionFromRating(1099), 'Várzea');
  assert.equal(divisionFromRating(1100), 'Municipal');
  assert.equal(divisionFromRating(1800), 'Mundial');
});

test('troca de rating premia zebra e conserva pontos', () => {
  const favoriteWin = calculateRatingExchange({ rating: 1400, opponentRating: 1000, result: 1, gamesPlayed: 8 });
  const underdogWin = calculateRatingExchange({ rating: 1000, opponentRating: 1400, result: 1, gamesPlayed: 8 });
  assert.ok(underdogWin > favoriteWin);
});

test('partida atualiza estatísticas e histórico uma vez', () => {
  const initial = createRankingState(clubs, at);
  const first = recordCompletedMatch(initial, { id: 'm1', homeId: 'a', awayId: 'b', homeGoals: 2, awayGoals: 1 }, at);
  assert.equal(first.state.entries.a.played, 4);
  assert.equal(first.state.entries.a.points, 10);
  assert.equal(first.state.entries.b.losses, 2);
  assert.equal(first.state.history.length, 2);
  assert.equal(first.state.entries.a.ratingDelta, -first.state.entries.b.ratingDelta);
  const repeated = recordCompletedMatch(first.state, { id: 'm1', homeId: 'a', awayId: 'b', homeGoals: 2, awayGoals: 1 }, at);
  assert.equal(repeated.duplicate, true);
  assert.equal(repeated.state.entries.a.played, 4);
});

test('placar inválido ou clube repetido é rejeitado', () => {
  const state = createRankingState(clubs, at);
  assert.throws(() => recordCompletedMatch(state, { id: 'bad', homeId: 'a', awayId: 'a', homeGoals: 1, awayGoals: 0 }, at), /invalid_match_clubs/);
  assert.throws(() => recordCompletedMatch(state, { id: 'bad2', homeId: 'a', awayId: 'b', homeGoals: -1, awayGoals: 0 }, at), /invalid_score/);
});

test('ranking prioriza elegíveis e usa desempates definidos', () => {
  const state = createRankingState(clubs, at);
  const rows = buildSeasonRanking(state);
  assert.equal(rows[0].id, 'a');
  assert.equal(rows.at(-1).id, 'c');
  assert.equal(rows.at(-1).placementRemaining, PLACEMENT_MATCHES - 2);
  assert.equal(buildSeasonRanking(state, { search: 'maya' })[0].id, 'd');
  assert.equal(buildSeasonRanking(state, { division: 'Municipal' }).length, 3);
});

test('tabela da liga usa pontos antes do rating', () => {
  const state = createRankingState(clubs, at);
  const rows = buildLeagueTable(state);
  assert.deepEqual(rows.map((row) => row.id), ['a', 'b', 'c', 'd']);
});

test('zonas ignoram clubes ainda em colocação', () => {
  const state = createRankingState(clubs, at);
  const zoned = assignSeasonZones(buildSeasonRanking(state), { promotionCount: 1, relegationCount: 1 });
  assert.equal(zoned.find((row) => row.id === 'a').zone, 'promotion');
  assert.equal(zoned.find((row) => row.id === 'c').zone, 'placement');
  assert.equal(zoned.find((row) => row.id === 'd').zone, 'relegation');
});

test('paginação limita 50 e resumo localiza o clube', () => {
  const state = createRankingState(clubs, at);
  const rows = assignSeasonZones(buildSeasonRanking(state));
  const page = paginateRanking(rows, 2, 2);
  assert.equal(page.page, 2);
  assert.equal(page.rows.length, 2);
  assert.equal(paginateRanking(rows, 1, 500).pageSize, 50);
  assert.equal(getClubRankingSummary(rows, 'a').position, 1);
});

test('pareamento evita rivais recentes quando há alternativa', () => {
  let state = createRankingState(clubs, at);
  state = recordCompletedMatch(state, { id: 'm2', homeId: 'a', awayId: 'b', homeGoals: 0, awayGoals: 0 }, at).state;
  assert.notEqual(selectFairOpponent(state, 'a', { recentLimit: 3 }).id, 'b');
});

test('recompensas usam faixas e não apenas pódio', () => {
  assert.equal(seasonRewardForPosition(1, 20).tier, 'champion');
  assert.equal(seasonRewardForPosition(4, 20).tier, 'gold');
  assert.equal(seasonRewardForPosition(18, 20).tier, 'participant');
});

test('estado serializa e hidrata sem duplicar ids processados', () => {
  const state = createRankingState(clubs, at);
  state.processedMatchIds = ['m1', 'm1'];
  const restored = hydrateRankingState(JSON.parse(serializeRankingState(state)), clubs, at);
  assert.deepEqual(restored.processedMatchIds, ['m1']);
  assert.equal(Object.keys(restored.entries).length, 4);
});

console.log(`ranking-engine: ${groups} grupos de regras validados com sucesso`);

