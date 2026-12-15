import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const pages = [
  'bloco-3-central.html', 'bloco-2-clube.html', 'bloco-2-estudio.html',
  'bloco-4-album.html', 'bloco-5-ranking.html', 'bloco-6-elenco.html',
  'bloco-7-partida.html', 'bloco-8-taticas.html', 'bloco-10-evolucao.html',
  'bloco-11-estadio.html', 'bloco-12-social.html'
];
const shell = fs.readFileSync(path.join(root, 'copa-pro-shell.js'), 'utf8');
const css = fs.readFileSync(path.join(root, 'copa-pro-shell.css'), 'utf8');
const failures = [];

for (const page of pages) {
  const html = fs.readFileSync(path.join(root, page), 'utf8');
  const count = (html.match(/copa-pro-shell\.js/g) || []).length;
  if (count !== 1) failures.push(`${page}: integração esperada 1 vez, encontrada ${count}`);
}

for (const route of ['screen=home', 'screen=squad', 'screen=play', 'screen=club', 'screen=rank']) {
  if (!shell.includes(route)) failures.push(`Rota principal online ausente: ${route}`);
}
for (const route of ['screen=album', 'screen=evolution', 'screen=facilities', 'screen=social']) {
  if (!shell.includes(route)) failures.push(`Módulo online ausente: ${route}`);
}
for (const editor of ['bloco-8-taticas.html', 'bloco-2-estudio.html']) {
  if (!shell.includes(editor)) failures.push(`Editor especializado ausente: ${editor}`);
}

for (const feature of ['aria-current', 'aria-modal', 'Escape', 'sessionStorage', 'prefers-reduced-motion']) {
  if (!shell.includes(feature) && !css.includes(feature)) failures.push(`Capacidade ausente: ${feature}`);
}

if (!css.includes('@media (max-width: 620px)')) failures.push('Layout móvel ausente');
if (!css.includes(':focus-visible')) failures.push('Foco visível ausente');

if (failures.length) {
  console.error(failures.join('\n'));
  process.exit(1);
}

console.log(`Shell global OK: ${pages.length} páginas, 5 rotas principais online, 4 módulos online, 2 editores e acessibilidade validadas.`);
