import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const htmlPath = path.join(root, 'bloco-3-central-v2.html');
const cssPath = path.join(root, 'copa-pro-editorial.css');
const artPath = path.join(root, 'assets', 'design', 'players', 'central-duel-v1.png');

const html = fs.readFileSync(htmlPath, 'utf8');
const css = fs.readFileSync(cssPath, 'utf8');
const failures = [];
const requiredIds = [
  'prepareBtn', 'rivalBtn', 'playBtn', 'opponent', 'skipBtn', 'toast',
  'readiness', 'readyText', 'liveLabel', 'homeScore', 'awayScore',
  'minute', 'pitch', 'commentary', 'pitchDrawer', 'simClose'
];

for (const id of requiredIds) {
  if (!html.includes(`id="${id}"`)) failures.push(`ID obrigatório ausente: ${id}`);
}

const checks = [
  ['script de informações', /src="\.\/bloco-3-info\.js"/],
  ['arte editorial local', /central-duel-v1\.png/],
  ['ação preparar time', /\$\('prepareBtn'\)\.onclick/],
  ['ação ver rival', /\$\('rivalBtn'\)\.onclick/],
  ['simulação de 90 minutos', /m>=90/],
  ['objetivos diários', /Objetivos diários/],
  ['atividades em andamento', /Em andamento/],
  ['placar ao vivo', /Resultados ao vivo/],
  ['layout móvel', /@media \(max-width: 570px\)/],
  ['foco visível', /:focus-visible/],
  ['movimento reduzido', /prefers-reduced-motion/]
];

for (const [label, pattern] of checks) {
  const source = label === 'layout móvel' || label === 'foco visível' || label === 'movimento reduzido' ? css : html;
  if (!pattern.test(source)) failures.push(`Validação ausente: ${label}`);
}

if (!fs.existsSync(artPath) || fs.statSync(artPath).size < 100_000) {
  failures.push('Arte editorial ausente ou inválida');
}

if (failures.length) {
  console.error(failures.join('\n'));
  process.exit(1);
}

console.log(`Central V2 OK: ${requiredIds.length} IDs, ${checks.length} capacidades e asset editorial validados.`);
