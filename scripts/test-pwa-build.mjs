import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const sw=readFileSync(new URL('../public/sw.js',import.meta.url),'utf8');
const builder=readFileSync(new URL('./build-worker.mjs',import.meta.url),'utf8');
const manifest=JSON.parse(readFileSync(new URL('../public/manifest.webmanifest',import.meta.url),'utf8'));
let groups=0;const test=(name,fn)=>{fn();groups++};

test('service worker usa versao atual e remove caches antigos',()=>{assert.match(sw,/copa-pro-v3-10/);assert.match(sw,/caches\.delete/)});
test('nucleo inclui app, modulo online, icones e compartilhamento',()=>{for(const asset of ['index.html','copa-pro-online-ui.js','copa-pro-resources.js','copa-pro-resources.css','icon-512.png','apple-touch-icon.png','og.png'])assert.ok(sw.includes(asset))});
test('build injeta todos os assets versionados',()=>{assert.match(sw,/__BUILD_ASSETS__/);assert.match(builder,/walk\(assetRoot\)/);assert.match(builder,/replace\('\/\*__BUILD_ASSETS__\*\/'/)});
test('instalacao espera precache completo',()=>assert.match(sw,/cache\.addAll\(\[\.\.\.CORE, \.\.\.BUILD_ASSETS\]\)/));
test('manifesto abre como aplicativo',()=>{assert.equal(manifest.display,'standalone');assert.equal(manifest.lang,'pt-BR');assert.ok(manifest.icons.some(icon=>icon.sizes==='512x512'))});

console.log(`pwa-build: ${groups} contratos de instalação e offline validados com sucesso`);
