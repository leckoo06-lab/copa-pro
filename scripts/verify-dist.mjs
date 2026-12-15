import assert from 'node:assert/strict';
import {existsSync,readFileSync,readdirSync,statSync} from 'node:fs';
import {dirname,join,normalize} from 'node:path';

const root='dist';
const htmlPages=[
  'index.html','bloco-3-central.html','bloco-2-clube.html','bloco-2-estudio.html',
  'bloco-4-album.html','bloco-5-ranking.html','bloco-6-elenco.html','bloco-7-partida.html',
  'bloco-8-taticas.html','bloco-10-evolucao.html','bloco-11-estadio.html','bloco-12-social.html'
];
const required=[...htmlPages,'manifest.webmanifest','sw.js','icon-512.png','apple-touch-icon.png','og.png','copa-pro-online-ui.js','copa-pro-turnstile.js','copa-pro-resources.js','copa-pro-resources.css','copa-pro-friendly.js','copa-pro-friendly.css','copa-pro-audio.js','copa-pro-audio.css','copa-pro-journey.js','copa-pro-journey.css','copa-pro-coach.css','professor-bola-v1.png','copa-pro-npc-league.js','copa-pro-npc-league.css','server/index.js'];
for(const file of required)assert.ok(existsSync(join(root,file)),`Arquivo de produção ausente: ${file}`);

const localRefs=(html)=>[...html.matchAll(/(?:src|href)=["']([^"']+)["']/g)].map(match=>match[1]).filter(ref=>!ref.includes('${')&&!ref.startsWith('data:')&&!ref.startsWith('http:')&&!ref.startsWith('https:')&&!ref.startsWith('#'));
for(const page of htmlPages){
  const file=join(root,page),html=readFileSync(file,'utf8');
  for(const raw of localRefs(html)){
    const ref=raw.split(/[?#]/)[0];if(!ref)continue;
    const target=ref.startsWith('/')?join(root,ref.slice(1)):normalize(join(dirname(file),ref));
    assert.ok(existsSync(target),`${page} aponta para arquivo ausente: ${raw}`);
  }
}

const manifest=JSON.parse(readFileSync(join(root,'manifest.webmanifest'),'utf8'));
assert.equal(manifest.display,'standalone');
assert.ok(manifest.icons.some(icon=>icon.sizes==='512x512'));
assert.ok(statSync(join(root,'icon-512.png')).size>1000);

const sw=readFileSync(join(root,'sw.js'),'utf8');
assert.doesNotMatch(sw,/__BUILD_ASSETS__/);
assert.match(sw,/\.\/assets\//);
const builtAssets=readdirSync(join(root,'assets'),{recursive:true}).filter(name=>!statSync(join(root,'assets',name)).isDirectory());
assert.ok(builtAssets.length>=10,'Poucos assets gerados foram encontrados');

console.log(`verify-dist: ${htmlPages.length} páginas, ${builtAssets.length} assets e PWA de produção validados`);
