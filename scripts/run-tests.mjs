import {readdirSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {dirname,join} from 'node:path';

const scriptsDir=dirname(fileURLToPath(import.meta.url));
const files=readdirSync(scriptsDir).filter(name=>/^test-.*\.mjs$/.test(name)).sort();
let passed=0;

for(const file of files){
  const result=spawnSync(process.execPath,[join(scriptsDir,file)],{stdio:'inherit'});
  if(result.status!==0){
    console.error(`\nFalha em ${file}. Homologacao interrompida.`);
    process.exit(result.status??1);
  }
  passed++;
}

console.log(`\nCopa Pro: ${passed} arquivos de teste aprovados.`);
