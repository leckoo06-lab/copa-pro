import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const html=await readFile(new URL('../bloco-6-elenco.html',import.meta.url),'utf8');
const moduleScript=html.match(/<script type="module">([\s\S]*?)<\/script>/)?.[1];
assert.ok(moduleScript,'script principal ausente');
assert.match(moduleScript,/lineup-engine\.mjs/);
for(const id of ['formation','tactic','best','pitch','players','captain','freeKick','penalty','validation','save','payload'])assert.match(html,new RegExp(`id="${id}"`));
const withoutImport=moduleScript.replace(/^\s*import[\s\S]*?from\s+['"][^'"]+['"];\s*/m,'');
new Function(withoutImport);
console.log('bloco-6-elenco: estrutura e sintaxe do módulo aprovadas');
