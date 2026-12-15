import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const html = await readFile(new URL('../bloco-5-ranking.html', import.meta.url), 'utf8');
const moduleScript = html.match(/<script type="module">([\s\S]*?)<\/script>/)?.[1];
assert.ok(moduleScript, 'script principal ausente');
assert.match(moduleScript, /from '\.\/src\/domain\/ranking-engine\.mjs'/);
assert.match(html, /id="rankingRows"/);
assert.match(html, /id="matchForm"/);
assert.match(html, /id="history"/);
assert.match(html, /type="search"/);
assert.match(html, /id="division"/);

const withoutImport = moduleScript.replace(/^\s*import[\s\S]*?from\s+['"][^'"]+['"];\s*/m, '');
new Function(withoutImport);
console.log('bloco-5-ranking: estrutura e sintaxe do módulo aprovadas');
