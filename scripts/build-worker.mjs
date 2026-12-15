import {copyFileSync,existsSync,mkdirSync,readFileSync,readdirSync,writeFileSync} from 'node:fs';
import {join,relative,sep} from 'node:path';

mkdirSync('dist/server', { recursive: true });
copyFileSync('worker/index.js', 'dist/server/index.js');

const walk=directory=>readdirSync(directory,{withFileTypes:true}).flatMap(entry=>entry.isDirectory()?walk(join(directory,entry.name)):[join(directory,entry.name)]);
const assetRoot='dist/assets';
const assets=existsSync(assetRoot)?walk(assetRoot).map(file=>'./'+relative('dist',file).split(sep).join('/')).sort():[];
const swPath='dist/sw.js';
if(existsSync(swPath)){
  const serialized=assets.map(asset=>JSON.stringify(asset)).join(',');
  const source=readFileSync(swPath,'utf8');
  if(!source.includes('/*__BUILD_ASSETS__*/'))throw new Error('Marcador de precache ausente em dist/sw.js');
  writeFileSync(swPath,source.replace('/*__BUILD_ASSETS__*/',serialized),'utf8');
}
