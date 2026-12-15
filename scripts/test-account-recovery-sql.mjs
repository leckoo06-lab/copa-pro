import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const sql=readFileSync(new URL('../supabase/17-recuperacao-conta.sql',import.meta.url),'utf8');
const oldRegister=[
  readFileSync(new URL('../supabase/02-register.sql',import.meta.url),'utf8'),
  readFileSync(new URL('../supabase/03-corrige-cadastro.sql',import.meta.url),'utf8')
].join('\n');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('migracoes nunca apagam contas existentes',()=>assert.doesNotMatch(oldRegister,/delete\s+from\s+auth\.users/i));
test('codigo secreto fica armazenado somente como hash',()=>{assert.match(sql,/digest\(v_code,'sha256'\)/);assert.doesNotMatch(sql,/account_recovery_codes\(user_id,\s*code\b/i)});
test('codigo e rotacionado depois de recuperar',()=>{assert.match(sql,/set used_at=now\(\)/);assert.match(sql,/v_new_code=public\.new_recovery_code\(\)/)});
test('erro nao revela se o nick existe',()=>assert.match(sql,/recovery_invalid/));
test('tentativas possuem janela e limite',()=>{assert.match(sql,/interval '15 minutes'/);assert.match(sql,/recovery_rate_limited/)});
test('senha nova exige oito caracteres',()=>assert.match(sql,/length\(coalesce\(p_new_pass,''\)\)<8/));
test('apelidos que imitam equipe oficial sao bloqueados',()=>assert.match(sql,/admin\|moderador\|moderacao\|suporte\|oficial/));
test('cadastro antigo nao fica chamavel pelo cliente',()=>assert.match(sql,/revoke execute on function public\.register\(text,text\) from anon,authenticated/));
test('tabelas privadas usam rls e nao sao legiveis pelo cliente',()=>{assert.match(sql,/enable row level security/g);assert.match(sql,/revoke all on public\.account_recovery_codes,public\.account_recovery_attempts/)});
test('rotacao exige usuario autenticado',()=>{assert.match(sql,/auth\.uid\(\) is null/);assert.match(sql,/rotate_my_recovery_code\(\) to authenticated/)});

console.log(`account-recovery-sql: ${groups} protecoes de conta validadas com sucesso`);
