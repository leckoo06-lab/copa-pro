export const RANKING_SCHEMA_VERSION = 1;
export const PLACEMENT_MATCHES = 3;

export const DIVISIONS = Object.freeze([
  { name: 'Várzea', minRating: 0 },
  { name: 'Municipal', minRating: 1100 },
  { name: 'Estadual', minRating: 1250 },
  { name: 'Nacional', minRating: 1400 },
  { name: 'Continental', minRating: 1600 },
  { name: 'Mundial', minRating: 1800 }
]);

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const finite = (value, fallback = 0) => Number.isFinite(Number(value)) ? Number(value) : fallback;
const asIso = (value, fallback = new Date().toISOString()) => {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? fallback : date.toISOString();
};

export function divisionFromRating(rating) {
  const safeRating = Math.max(0, Math.round(finite(rating)));
  return [...DIVISIONS].reverse().find((division) => safeRating >= division.minRating)?.name ?? 'Várzea';
}

export function expectedScore(rating, opponentRating) {
  return 1 / (1 + (10 ** ((finite(opponentRating) - finite(rating)) / 400)));
}

export function calculateRatingExchange({ rating, opponentRating, result, gamesPlayed = 0, goalDifference = 0 }) {
  if (![0, 0.5, 1].includes(result)) throw new Error('invalid_result');
  const k = gamesPlayed < PLACEMENT_MATCHES ? 40 : rating >= 1800 ? 16 : 24;
  const margin = 1 + Math.min(0.5, Math.max(0, Math.abs(finite(goalDifference)) - 1) * 0.12);
  return Math.round(k * margin * (result - expectedScore(rating, opponentRating)));
}

function normalizeEntry(row, now) {
  const id = String(row.id ?? row.clubId ?? row.club_id ?? '');
  if (!id) throw new Error('club_id_required');
  const played = Math.max(0, Math.round(finite(row.played)));
  const wins = Math.max(0, Math.round(finite(row.wins)));
  const draws = Math.max(0, Math.round(finite(row.draws)));
  const losses = Math.max(0, Math.round(finite(row.losses)));
  const rating = Math.max(0, Math.round(finite(row.rating, 1000)));
  return {
    id,
    clubName: String(row.clubName ?? row.club_name ?? row.name ?? 'Clube sem nome'),
    nick: String(row.nick ?? 'Técnico'),
    rating,
    division: divisionFromRating(rating),
    played,
    wins,
    draws,
    losses,
    goalsFor: Math.max(0, Math.round(finite(row.goalsFor ?? row.goals_for))),
    goalsAgainst: Math.max(0, Math.round(finite(row.goalsAgainst ?? row.goals_against))),
    points: Math.max(0, Math.round(finite(row.points, wins * 3 + draws))),
    peakRating: Math.max(rating, Math.round(finite(row.peakRating ?? row.peak_rating, rating))),
    ratingDelta: Math.round(finite(row.ratingDelta ?? row.rating_delta)),
    ratingReachedAt: asIso(row.ratingReachedAt ?? row.rating_reached_at, now),
    lastMatchAt: row.lastMatchAt ?? row.last_match_at ? asIso(row.lastMatchAt ?? row.last_match_at, now) : null,
    form: Array.isArray(row.form) ? row.form.filter((item) => ['W', 'D', 'L'].includes(item)).slice(-5) : []
  };
}

export function createRankingState(entries = [], now = new Date().toISOString()) {
  const at = asIso(now);
  const mapped = Object.fromEntries(entries.map((entry) => {
    const normalized = normalizeEntry(entry, at);
    return [normalized.id, normalized];
  }));
  return {
    schemaVersion: RANKING_SCHEMA_VERSION,
    updatedAt: at,
    entries: mapped,
    matches: [],
    history: [],
    processedMatchIds: [],
    finalized: false
  };
}

export function hydrateRankingState(raw, fallbackEntries = [], now = new Date().toISOString()) {
  const base = createRankingState(fallbackEntries, now);
  if (!raw || typeof raw !== 'object') return base;
  const sourceEntries = Array.isArray(raw.entries) ? raw.entries : Object.values(raw.entries ?? {});
  const hydrated = createRankingState(sourceEntries.length ? sourceEntries : fallbackEntries, now);
  return {
    ...hydrated,
    updatedAt: asIso(raw.updatedAt, hydrated.updatedAt),
    matches: Array.isArray(raw.matches) ? raw.matches.slice(-500) : [],
    history: Array.isArray(raw.history) ? raw.history.slice(-2000) : [],
    processedMatchIds: [...new Set(Array.isArray(raw.processedMatchIds) ? raw.processedMatchIds.map(String) : [])].slice(-1000),
    finalized: Boolean(raw.finalized)
  };
}

export function serializeRankingState(state) {
  return JSON.stringify({ ...state, schemaVersion: RANKING_SCHEMA_VERSION });
}

function validateMatch(state, match) {
  const id = String(match.id ?? '');
  const homeId = String(match.homeId ?? match.home_club_id ?? '');
  const awayId = String(match.awayId ?? match.away_club_id ?? '');
  const homeGoals = finite(match.homeGoals ?? match.home_goals, NaN);
  const awayGoals = finite(match.awayGoals ?? match.away_goals, NaN);
  if (!id) throw new Error('match_id_required');
  if (!homeId || !awayId || homeId === awayId) throw new Error('invalid_match_clubs');
  if (!state.entries[homeId] || !state.entries[awayId]) throw new Error('club_not_enrolled');
  if (!Number.isInteger(homeGoals) || !Number.isInteger(awayGoals) || homeGoals < 0 || awayGoals < 0 || homeGoals > 30 || awayGoals > 30) throw new Error('invalid_score');
  return { id, homeId, awayId, homeGoals, awayGoals };
}

function outcome(goalsFor, goalsAgainst) {
  if (goalsFor > goalsAgainst) return { score: 1, form: 'W', points: 3, wins: 1, draws: 0, losses: 0 };
  if (goalsFor < goalsAgainst) return { score: 0, form: 'L', points: 0, wins: 0, draws: 0, losses: 1 };
  return { score: 0.5, form: 'D', points: 1, wins: 0, draws: 1, losses: 0 };
}

export function recordCompletedMatch(state, match, now = new Date().toISOString()) {
  const safe = validateMatch(state, match);
  if (state.processedMatchIds.includes(safe.id)) return { state, duplicate: true, ratingExchange: 0 };

  const at = asIso(match.completedAt ?? match.resolved_at ?? now);
  const next = structuredClone(state);
  const home = next.entries[safe.homeId];
  const away = next.entries[safe.awayId];
  const homeOutcome = outcome(safe.homeGoals, safe.awayGoals);
  const awayOutcome = outcome(safe.awayGoals, safe.homeGoals);
  const rawExchange = calculateRatingExchange({
    rating: home.rating,
    opponentRating: away.rating,
    result: homeOutcome.score,
    gamesPlayed: Math.min(home.played, away.played),
    goalDifference: safe.homeGoals - safe.awayGoals
  });
  const exchange = clamp(rawExchange, -50, 50);

  const update = (entry, result, goalsFor, goalsAgainst, delta) => {
    entry.played += 1;
    entry.wins += result.wins;
    entry.draws += result.draws;
    entry.losses += result.losses;
    entry.goalsFor += goalsFor;
    entry.goalsAgainst += goalsAgainst;
    entry.points += result.points;
    entry.rating = Math.max(0, entry.rating + delta);
    entry.ratingDelta = delta;
    entry.peakRating = Math.max(entry.peakRating, entry.rating);
    entry.division = divisionFromRating(entry.rating);
    entry.ratingReachedAt = at;
    entry.lastMatchAt = at;
    entry.form = [...entry.form, result.form].slice(-5);
  };

  const beforeHome = home.rating;
  const beforeAway = away.rating;
  update(home, homeOutcome, safe.homeGoals, safe.awayGoals, exchange);
  update(away, awayOutcome, safe.awayGoals, safe.homeGoals, -exchange);
  next.matches.push({ ...safe, completedAt: at });
  next.history.push(
    { matchId: safe.id, clubId: home.id, opponentId: away.id, before: beforeHome, delta: exchange, after: home.rating, at },
    { matchId: safe.id, clubId: away.id, opponentId: home.id, before: beforeAway, delta: -exchange, after: away.rating, at }
  );
  next.processedMatchIds.push(safe.id);
  next.updatedAt = at;
  return { state: next, duplicate: false, ratingExchange: exchange };
}

const goalDifference = (entry) => entry.goalsFor - entry.goalsAgainst;
const reachedTime = (entry) => new Date(entry.ratingReachedAt).getTime();

export function buildSeasonRanking(state, options = {}) {
  const { search = '', division = 'Todas', includePlacement = true, previousPositions = {} } = options;
  const needle = String(search).trim().toLocaleLowerCase('pt-BR');
  const rows = Object.values(state.entries)
    .filter((entry) => includePlacement || entry.played >= PLACEMENT_MATCHES)
    .filter((entry) => division === 'Todas' || entry.division === division)
    .filter((entry) => !needle || `${entry.clubName} ${entry.nick}`.toLocaleLowerCase('pt-BR').includes(needle))
    .sort((a, b) => {
      const eligibility = Number(b.played >= PLACEMENT_MATCHES) - Number(a.played >= PLACEMENT_MATCHES);
      return eligibility || b.rating - a.rating || b.wins - a.wins || goalDifference(b) - goalDifference(a) || reachedTime(a) - reachedTime(b) || a.id.localeCompare(b.id);
    });

  return rows.map((entry, index) => {
    const position = index + 1;
    const previous = finite(previousPositions[entry.id], position);
    return {
      ...entry,
      goalDifference: goalDifference(entry),
      eligible: entry.played >= PLACEMENT_MATCHES,
      placementRemaining: Math.max(0, PLACEMENT_MATCHES - entry.played),
      position,
      movement: previous > position ? 'up' : previous < position ? 'down' : 'same'
    };
  });
}

function headToHeadPoints(state, firstId, secondId) {
  let first = 0;
  let second = 0;
  for (const match of state.matches) {
    if (!([match.homeId, match.awayId].includes(firstId) && [match.homeId, match.awayId].includes(secondId))) continue;
    const homePoints = match.homeGoals > match.awayGoals ? 3 : match.homeGoals === match.awayGoals ? 1 : 0;
    const awayPoints = match.homeGoals < match.awayGoals ? 3 : match.homeGoals === match.awayGoals ? 1 : 0;
    if (match.homeId === firstId) { first += homePoints; second += awayPoints; }
    else { first += awayPoints; second += homePoints; }
  }
  return first - second;
}

export function buildLeagueTable(state) {
  const rows = Object.values(state.entries).sort((a, b) =>
    b.points - a.points ||
    goalDifference(b) - goalDifference(a) ||
    b.goalsFor - a.goalsFor ||
    headToHeadPoints(state, b.id, a.id) ||
    a.clubName.localeCompare(b.clubName, 'pt-BR')
  );
  return rows.map((entry, index) => ({ ...entry, goalDifference: goalDifference(entry), position: index + 1 }));
}

export function assignSeasonZones(rankedRows, options = {}) {
  const promotionCount = Math.max(0, Math.round(finite(options.promotionCount, 2)));
  const relegationCount = Math.max(0, Math.round(finite(options.relegationCount, 2)));
  const eligible = rankedRows.filter((row) => row.eligible);
  const eligibleIds = new Set(eligible.map((row) => row.id));
  const promotionIds = new Set(eligible.slice(0, promotionCount).map((row) => row.id));
  const relegationIds = new Set(eligible.slice(Math.max(promotionCount, eligible.length - relegationCount)).map((row) => row.id));
  return rankedRows.map((row) => ({
    ...row,
    zone: !eligibleIds.has(row.id) ? 'placement' : promotionIds.has(row.id) ? 'promotion' : relegationIds.has(row.id) ? 'relegation' : 'neutral'
  }));
}

export function paginateRanking(rows, page = 1, pageSize = 20) {
  const safeSize = clamp(Math.round(finite(pageSize, 20)), 1, 50);
  const total = rows.length;
  const pages = Math.max(1, Math.ceil(total / safeSize));
  const safePage = clamp(Math.round(finite(page, 1)), 1, pages);
  const start = (safePage - 1) * safeSize;
  return { rows: rows.slice(start, start + safeSize), page: safePage, pageSize: safeSize, pages, total };
}

export function getClubRankingSummary(rankedRows, clubId) {
  const row = rankedRows.find((item) => item.id === String(clubId));
  if (!row) throw new Error('club_not_ranked');
  return {
    position: row.position,
    total: rankedRows.length,
    percentile: rankedRows.length <= 1 ? 100 : Math.round((1 - (row.position - 1) / rankedRows.length) * 100),
    rating: row.rating,
    ratingDelta: row.ratingDelta,
    division: row.division,
    zone: row.zone ?? 'neutral',
    placementRemaining: row.placementRemaining
  };
}

export function selectFairOpponent(state, clubId, options = {}) {
  const club = state.entries[String(clubId)];
  if (!club) throw new Error('club_not_enrolled');
  const recentLimit = clamp(Math.round(finite(options.recentLimit, 3)), 0, 10);
  const recent = state.matches
    .filter((match) => match.homeId === club.id || match.awayId === club.id)
    .slice(-recentLimit)
    .map((match) => match.homeId === club.id ? match.awayId : match.homeId);
  const candidates = Object.values(state.entries).filter((entry) => entry.id !== club.id);
  if (!candidates.length) return null;
  candidates.sort((a, b) => {
    const aRecent = recent.includes(a.id) ? 1 : 0;
    const bRecent = recent.includes(b.id) ? 1 : 0;
    const aDivision = a.division === club.division ? 0 : 1;
    const bDivision = b.division === club.division ? 0 : 1;
    return aRecent - bRecent || aDivision - bDivision || Math.abs(a.rating - club.rating) - Math.abs(b.rating - club.rating) || a.id.localeCompare(b.id);
  });
  return candidates[0];
}

export function seasonRewardForPosition(position, total) {
  if (total <= 0 || position < 1 || position > total) throw new Error('invalid_position');
  const percentile = position / total;
  if (position === 1) return { tier: 'champion', coins: 1200, tokens: 120, cosmetic: 'Moldura Campeão' };
  if (percentile <= 0.1) return { tier: 'elite', coins: 800, tokens: 80, cosmetic: 'Uniforme Elite' };
  if (percentile <= 0.3) return { tier: 'gold', coins: 500, tokens: 50, cosmetic: null };
  if (percentile <= 0.6) return { tier: 'silver', coins: 300, tokens: 30, cosmetic: null };
  return { tier: 'participant', coins: 150, tokens: 15, cosmetic: null };
}
