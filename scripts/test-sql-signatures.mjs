import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const ranking = readFileSync(new URL('../supabase/07-ranking-temporada.sql', import.meta.url), 'utf8');

assert.match(
  ranking,
  /returns\s+table\(\s*"position"\s+bigint/i,
  'get_season_leaderboard deve citar o identificador reservado "position" sem alterar o contrato público',
);

assert.doesNotMatch(
  ranking,
  /returns\s+table\(\s*position\s+bigint/i,
  'position sem aspas causa erro de sintaxe 42601 no PostgreSQL',
);

assert.match(ranking, /l\.nick::text/i, 'citext precisa ser convertido para o tipo text declarado pela RPC');

const migrationFiles = [
  '07-ranking-temporada.sql', '08-elenco-escalacao.sql', '09-motor-partida.sql',
  '10-planos-taticos.sql', '11-evolucao-colecao.sql', '12-estadio-instalacoes.sql',
  '13-social-seguro.sql', '14-fechamento-seguranca.sql', '15-integracao-produto.sql',
  '16-campeonato-fechamento.sql', '17-recuperacao-conta.sql',
];
const migrations = migrationFiles
  .map((file) => readFileSync(new URL(`../supabase/${file}`, import.meta.url), 'utf8'))
  .join('\n');

assert.doesNotMatch(
  migrations,
  /(^|[^.\w])(?:gen_random_bytes|digest|crypt|gen_salt)\s*\(/im,
  'funções pgcrypto devem usar o schema extensions explicitamente no Supabase',
);
assert.match(migrations, /extensions\.gen_random_bytes\s*\(/i);
assert.match(migrations, /extensions\.digest\s*\(/i);
assert.match(migrations, /extensions\.crypt\s*\(/i);
assert.match(migrations, /extensions\.gen_salt\s*\(/i);

console.log('Assinaturas SQL: identificadores reservados e pgcrypto protegidos.');
