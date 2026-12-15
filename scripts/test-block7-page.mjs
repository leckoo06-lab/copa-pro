import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const html=await readFile(new URL('../bloco-7-partida.html',import.meta.url),'utf8');
const moduleScript=html.match(/<script type="module">([\s\S]*?)<\/script>/)?.[1];
assert.ok(moduleScript,'script principal ausente');assert.match(moduleScript,/match-engine\.mjs/);
for(const id of ['seed','homeTactic','awayTactic','start','score','stats','events','decision','mentality','halfTactic','outPlayer','inPlayer','secondHalf','audit','highlight'])assert.match(html,new RegExp(`id="${id}"`));
const withoutImport=moduleScript.replace(/^\s*import[\s\S]*?from\s+['"][^'"]+['"];\s*/m,'');new Function(withoutImport);
console.log('bloco-7-partida: estrutura e sintaxe do módulo aprovadas');
