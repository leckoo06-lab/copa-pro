import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const html=await readFile(new URL('../bloco-8-taticas.html',import.meta.url),'utf8');
const moduleScript=html.match(/<script type="module">([\s\S]*?)<\/script>/)?.[1];assert.ok(moduleScript,'script principal ausente');
assert.match(moduleScript,/lineup-engine\.mjs/);assert.match(moduleScript,/tactics-engine\.mjs/);
for(const id of ['formation','undo','bestTeam','suggest','save','roster','benchDrop','pitch','metrics','styles','sectors','kidExplanation','opponent','duels','analysis','suggestion','validation','payload'])assert.match(html,new RegExp(`id="${id}"`));
for(const behavior of ['dragstart','pointerdown','pointermove','pointerup','dragover','drop'])assert.match(moduleScript,new RegExp(behavior));
assert.match(moduleScript,/data-slot/);assert.match(moduleScript,/data-drop-bench/);assert.match(moduleScript,/suppressClick/);
const withoutImports=moduleScript.replace(/^\s*import\s+\{[^}]*\}\s+from\s+[\x27"][^\x27"]+[\x27"];\s*$/gm,"");new Function(withoutImports);
console.log('bloco-8-taticas: estrutura, drag/toque e sintaxe aprovados');
