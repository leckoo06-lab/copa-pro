import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const baseUrl = html.match(/const SUPA_URL='([^']+)'/)?.[1];
const apiKey = html.match(/const SUPA_KEY='([^']+)'/)?.[1];
if (!baseUrl || !apiKey) throw new Error('Configuração pública do Supabase ausente.');

const suffix = Date.now().toString(36).slice(-7);
const accounts = [
  { nick: `qa_${suffix}a`, password: `Qa!${randomBytes(14).toString('hex')}`, clubName: `QA Aurora ${suffix}`, short: 'QAA' },
  { nick: `qa_${suffix}b`, password: `Qb!${randomBytes(14).toString('hex')}`, clubName: `QA Boreal ${suffix}`, short: 'QAB' },
];
const checks = [];
let currentStep = 'inicialização';

async function request(path, { token, body, method = body === undefined ? 'GET' : 'POST' } = {}) {
  const headers = { apikey: apiKey };
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const response = await fetch(`${baseUrl}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const raw = await response.text();
  let data = raw;
  try { data = raw ? JSON.parse(raw) : null; } catch {}
  if (!response.ok) {
    const message = typeof data === 'object' && data ? `${data.code ?? response.status}: ${data.message ?? 'request_failed'}` : `${response.status}: request_failed`;
    const error = new Error(message);
    error.status = response.status;
    error.data = data;
    throw error;
  }
  return data;
}

const rpc = (name, body = {}, token) => request(`/rest/v1/rpc/${name}`, { token, body });
const row = (value) => Array.isArray(value) ? value[0] : value;
const pass = (name) => { checks.push(name); console.log(`OK ${name}`); };

async function login(account, password = account.password) {
  const auth = await request('/auth/v1/token?grant_type=password', {
    body: { email: `${account.nick}@copakyan.app`, password },
  });
  assert.ok(auth?.access_token && auth?.user?.id, 'login_sem_token');
  account.token = auth.access_token;
  account.userId = auth.user.id;
}

async function select(table, params, token) {
  const query = new URLSearchParams(params).toString();
  return request(`/rest/v1/${table}?${query}`, { token });
}

try {
  currentStep = 'cadastro seguro';
  for (const account of accounts) {
    account.recoveryCode = await rpc('register_with_recovery', { p_nick: account.nick, p_pass: account.password });
    assert.match(account.recoveryCode, /^[A-F0-9]{4}(?:-[A-F0-9]{4}){3}$/);
    await login(account);
  }
  pass('cadastro, código de recuperação e login das duas contas');

  currentStep = 'criação dos clubes';
  for (const [index, account] of accounts.entries()) {
    account.club = row(await rpc('create_club', {
      p_name: account.clubName,
      p_short: account.short,
      p_primary: index === 0 ? '#123B68' : '#D62828',
      p_secondary: index === 0 ? '#F4C430' : '#F7F0DF',
    }, account.token));
    assert.ok(account.club?.id);
    const snapshot = await rpc('get_my_game_snapshot', {}, account.token);
    assert.equal(snapshot.club.id, account.club.id);
    assert.ok(snapshot.players.length >= 14);
    assert.ok(snapshot.wallet && snapshot.progress && snapshot.facilities?.length);
    account.snapshot = snapshot;
  }
  pass('criação dos clubes, elenco, carteira, evolução e instalações');

  currentStep = 'presença e amizade';
  for (const account of accounts) await rpc('touch_social_presence', { p_online: true }, account.token);
  const hubA = await rpc('get_my_social_hub', {}, accounts[0].token);
  const hubB = await rpc('get_my_social_hub', {}, accounts[1].token);
  assert.match(hubA.friend_code, /^[A-F0-9]{3}-[A-F0-9]{3}$/);
  assert.match(hubB.friend_code, /^[A-F0-9]{3}-[A-F0-9]{3}$/);
  const friendship = row(await rpc('send_friend_request', { p_friend_code: hubB.friend_code }, accounts[0].token));
  assert.ok(friendship?.id);
  const accepted = row(await rpc('respond_friend_request', { p_friendship_id: friendship.id, p_accept: true }, accounts[1].token));
  assert.equal(accepted.status, 'accepted');
  const acceptedHub = await rpc('get_my_social_hub', {}, accounts[0].token);
  assert.ok(acceptedHub.friends.some((friend) => friend.user_id === accounts[1].userId && friend.status === 'accepted'));
  pass('presença aproximada, código de amigo, convite e aceite');

  currentStep = 'desafio amistoso';
  const challengeId = await rpc('create_friend_challenge', {
    p_friend_user_id: accounts[1].userId,
    p_tactic: 'Equilibrada',
    p_message: 'good_luck',
    p_request_id: randomUUID(),
  }, accounts[0].token);
  const challenge = await rpc('prepare_friend_challenge', {
    p_challenge_id: challengeId,
    p_accept: true,
    p_tactic: 'Equilibrada',
    p_message: 'well_played',
  }, accounts[1].token);
  assert.equal(challenge.status, 'resolved');
  pass('desafio amistoso seguro e resolução sem recompensa competitiva');

  currentStep = 'campeonato compartilhado';
  for (const account of accounts) account.seasonId = await rpc('join_shared_championship', {}, account.token);
  assert.equal(accounts[0].seasonId, accounts[1].seasonId);
  const pair = `(and(home_club_id.eq.${accounts[0].club.id},away_club_id.eq.${accounts[1].club.id}),and(home_club_id.eq.${accounts[1].club.id},away_club_id.eq.${accounts[0].club.id}))`;
  const matches = await select('season_matches', { select: '*', or: pair, order: 'created_at.desc', limit: '1' }, accounts[0].token);
  const match = matches[0];
  assert.ok(match?.id, 'confronto_entre_contas_nao_criado');
  const firstReady = await rpc('ready_for_season_match', { p_match_id: match.id, p_tactic: 'Equilibrada', p_message: 'good_luck' }, accounts[0].token);
  assert.ok(['scheduled', 'waiting'].includes(firstReady.status));

  const lineups = await select('club_lineups', { select: '*', club_id: `eq.${accounts[0].club.id}`, is_active: 'eq.true', limit: '1' }, accounts[0].token);
  assert.ok(lineups[0]?.id);
  await rpc('save_tactical_plan', {
    p_request_id: randomUUID(),
    p_lineup_id: lineups[0].id,
    p_expected_revision: lineups[0].revision,
    p_style: 'balanced',
    p_instructions: { defense: 'hold_shape', midfield: 'support', attack: 'mixed' },
  }, accounts[0].token);

  const halftime = await rpc('ready_for_season_match', { p_match_id: match.id, p_tactic: 'Equilibrada', p_message: 'great_match' }, accounts[1].token);
  assert.equal(halftime.status, 'halftime');
  await rpc('submit_halftime_decision', {
    p_match_id: match.id, p_request_id: randomUUID(), p_mentality: 'balance', p_tactic: 'Equilibrada',
    p_outgoing_player_id: null, p_incoming_player_id: null,
  }, accounts[0].token);
  const completed = await rpc('submit_halftime_decision', {
    p_match_id: match.id, p_request_id: randomUUID(), p_mentality: 'balance', p_tactic: 'Equilibrada',
    p_outgoing_player_id: null, p_incoming_player_id: null,
  }, accounts[1].token);
  assert.equal(completed.status, 'completed');
  assert.ok(Number.isInteger(completed.home_goals) && Number.isInteger(completed.away_goals));
  pass('campeonato, escalação automática, tática, primeiro tempo, intervalo e resultado');

  currentStep = 'ranking e recompensa';
  const leaderboard = await rpc('get_season_leaderboard', {
    p_season_id: accounts[0].seasonId, p_page: 1, p_page_size: 50, p_search: null, p_division: null,
  }, accounts[0].token);
  assert.ok(leaderboard.some((entry) => entry.club_id === accounts[0].club.id));
  assert.ok(leaderboard.some((entry) => entry.club_id === accounts[1].club.id));
  const afterMatch = await rpc('get_my_game_snapshot', {}, accounts[0].token);
  assert.ok(afterMatch.wallet && afterMatch.progress);
  pass('ranking compartilhado e snapshot pós-partida');

  currentStep = 'treino e instalação';
  const trainable = afterMatch.players.find((player) => player.template_id && player.energy >= 8);
  assert.ok(trainable?.id);
  const training = await rpc('start_training', {
    p_club_id: accounts[0].club.id, p_owned_player_id: trainable.id, p_focus: 'passing', p_request_id: randomUUID(),
  }, accounts[0].token);
  assert.equal(training.ok, true);
  const clubLevel = Number(afterMatch.progress.level);
  let facilityMode;
  if (clubLevel >= 6) {
    const upgrade = await rpc('start_facility_upgrade', {
      p_club_id: accounts[0].club.id, p_facility_key: 'training_center', p_request_id: randomUUID(),
    }, accounts[0].token);
    assert.equal(upgrade.ok, true);
    const canceled = await rpc('cancel_facility_upgrade', {
      p_club_id: accounts[0].club.id, p_job_id: upgrade.job_id, p_request_id: randomUUID(),
    }, accounts[0].token);
    assert.equal(canceled.ok, true);
    facilityMode = 'upgrade_started_and_refunded';
    pass('treino persistente e obra com cancelamento/reembolso');
  } else {
    let locked = false;
    try {
      await rpc('start_facility_upgrade', {
        p_club_id: accounts[0].club.id, p_facility_key: 'training_center', p_request_id: randomUUID(),
      }, accounts[0].token);
    } catch (error) {
      locked = /facility_locked/i.test(error.message);
    }
    assert.equal(locked, true, 'instalacao_deveria_exigir_nivel_6');
    facilityMode = 'locked_until_club_level_6';
    pass('treino persistente e bloqueio correto de instalações até o nível 6');
  }

  currentStep = 'denúncia e bloqueio';
  const reportId = await rpc('report_player_name', { p_user_id: accounts[1].userId, p_reason: 'inappropriate_name' }, accounts[0].token);
  assert.ok(reportId);
  await rpc('block_player', { p_user_id: accounts[1].userId }, accounts[0].token);
  const blockedHub = await rpc('get_my_social_hub', {}, accounts[0].token);
  assert.ok(!blockedHub.friends.some((friend) => friend.user_id === accounts[1].userId));
  pass('denúncia, bloqueio e remoção da amizade');

  currentStep = 'recuperação de conta';
  const newPassword = `New!${randomBytes(14).toString('hex')}`;
  const newRecoveryCode = await rpc('reset_password_with_recovery', {
    p_nick: accounts[0].nick, p_code: accounts[0].recoveryCode, p_new_pass: newPassword,
  });
  assert.match(newRecoveryCode, /^[A-F0-9]{4}(?:-[A-F0-9]{4}){3}$/);
  let oldCodeRejected = false;
  try {
    await rpc('reset_password_with_recovery', {
      p_nick: accounts[0].nick, p_code: accounts[0].recoveryCode, p_new_pass: `No!${randomBytes(14).toString('hex')}`,
    });
  } catch (error) {
    oldCodeRejected = /recovery_invalid/i.test(error.message);
  }
  assert.equal(oldCodeRejected, true);
  await login(accounts[0], newPassword);
  pass('troca de senha, rotação do código e rejeição do código antigo');

  for (const account of accounts) await rpc('touch_social_presence', { p_online: false }, account.token);

  const result = {
    status: 'passed',
    executedAt: new Date().toISOString(),
    accounts: accounts.map(({ nick, userId, club }) => ({ nick, userId, clubId: club.id })),
    seasonId: accounts[0].seasonId,
    match: { id: match.id, status: completed.status, homeGoals: completed.home_goals, awayGoals: completed.away_goals },
    challenge: { id: challengeId, status: challenge.status },
    facility: { mode: facilityMode, clubLevel },
    checks,
  };
  console.log(`E2E_RESULT ${JSON.stringify(result)}`);
} catch (error) {
  console.error(`E2E_FAILED step=${currentStep} error=${error.message}`);
  console.error(`E2E_ACCOUNTS ${accounts.map((account) => account.nick).join(',')}`);
  process.exitCode = 1;
}
