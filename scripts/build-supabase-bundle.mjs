import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';

const files=[
  '07-ranking-temporada.sql','08-elenco-escalacao.sql','09-motor-partida.sql',
  '10-planos-taticos.sql','11-evolucao-colecao.sql','12-estadio-instalacoes.sql',
  '13-social-seguro.sql','14-fechamento-seguranca.sql','15-integracao-produto.sql',
  '16-campeonato-fechamento.sql','17-recuperacao-conta.sql'
];
const header=`-- COPA PRÓ — aplicar camadas 07 a 17\n-- Gerado mecanicamente a partir dos arquivos numerados em supabase/.\n-- O diagnóstico de 31/08/2026 encontrou o backend remoto aplicado até a camada 06.\n-- Faça backup, cole este arquivo INTEIRO no SQL Editor do projeto correto e execute uma vez.\n-- Não execute trechos isolados e não use este pacote se alguma camada 07+ já tiver sido aplicada sem revisar o histórico.\n\n`;
const sections=files.map((file,index)=>{
  const source=readFileSync(join('supabase',file),'utf8').trim();
  return `-- ============================================================================\n-- ${String(index+7).padStart(2,'0')} / 17 — ${file}\n-- ============================================================================\n\n${source}\n`;
});
const footer=`\n-- ============================================================================\n-- FIM DO PACOTE\n-- ============================================================================\nselect 'COPA_PRO_CAMADAS_07_A_17_APLICADAS' as status;\n`;
writeFileSync(join('supabase','APLICAR-07-A-17.sql'),header+sections.join('\n')+footer,'utf8');
console.log(`Bundle Supabase criado com ${files.length} camadas: supabase/APLICAR-07-A-17.sql`);
