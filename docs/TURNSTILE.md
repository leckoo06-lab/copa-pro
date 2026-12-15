# Turnstile — cadastro e recuperação

## Estado

Integração preparada no código local. A Secret Key foi salva pelo usuário em **Supabase → Edge Functions → Secrets**, como `TURNSTILE_SECRET_KEY`. Não copiar seu valor para arquivos, chat ou frontend.

Ainda é necessário aplicar a preparação SQL, publicar a Edge Function, publicar o frontend, testar e aplicar o corte final. Criar o widget ou salvar o segredo, isoladamente, não protege as RPCs antigas.

## Ordem de ativação (não inverter)

1. Conferir projeto Supabase `copa-pro` (`efwbycbehomlbmqfkdnn`). Fazer backup antes das migrações. As camadas 01–19 já foram aplicadas; não reaplicar o pacote antigo.
2. `supabase/20-hardening-advisor.sql` registra as correções manuais já mostradas no chat: view invoker, search paths, citext em extensions e remoção do acesso authenticated às duas RPCs. Não reabre acesso anon após o corte final.
3. Executar **`supabase/21-turnstile-preparacao.sql`** inteiro no SQL Editor. Deve retornar `TURNSTILE_PREPARACAO_OK`. O cliente antigo continua funcionando nesse ponto.
4. Em Edge Functions, criar/publicar **`account-access`**. No editor, substituir o conteúdo de `index.ts` pelo arquivo **`supabase/functions/account-access/index.ts`** inteiro. Desativar a verificação JWT da plataforma para esta função: o endpoint atende visitantes ainda sem login e valida Turnstile no próprio código. Não remover a validação do handler. A configuração equivalente está em `supabase/config.toml` (`verify_jwt = false`).
5. Confirmar que o segredo `TURNSTILE_SECRET_KEY` existe. `SUPABASE_URL` e `SUPABASE_SERVICE_ROLE_KEY` são segredos padrão do ambiente Edge; a função retorna erro fechado se estiverem ausentes. Nunca usar service role no navegador.
6. Confirmar no widget Cloudflare o hostname **`copa-pro.leckoo06.workers.dev`**, sem protocolo/caminho, e a Site Key pública **`0x4AAAAAAEkrfbGju33XCCi-`**. O modo Managed pode ser mantido.
7. Publicar o frontend atualizado no Worker **`copa-pro`**, mantendo o endereço atual. `npm run check` prepara e verifica `dist`; `scripts/deploy-cloudflare.ps1` é o fluxo existente de publicação. Não publicar só `index.html`: o arquivo `copa-pro-turnstile.js` e o novo `sw.js` também são necessários.
8. Reabrir/recarregar o jogo e testar com uma conta de teste autorizada: cadastro, guardar código, sair, recuperar com código, entrar com a nova senha, confirmar que o código antigo não funciona. Não compartilhar senhas/códigos nos prints. O login normal não exige o novo widget.
9. Só após essas validações, executar **`supabase/22-turnstile-corte-final.sql`** inteiro. Esperado nas duas linhas: `anon_executa=false`, `autenticado_executa=false`, `servidor_executa=true`. Isso fecha o bypass por RPC direta. Não declarar a proteção concluída antes deste corte.
10. Repetir cadastro/recuperação pelo site depois do corte, confirmar bloqueio de chamadas RPC diretas sem criar contas adicionais desnecessárias e revisar o Security Advisor. Não tentar zerar avisos SECURITY DEFINER cegamente.

Publicação via CLI, se já houver acesso autenticado ao projeto:

```powershell
supabase functions deploy account-access --project-ref efwbycbehomlbmqfkdnn --no-verify-jwt
```

O editor do Dashboard permite publicar o único arquivo `index.ts` sem instalar CLI. Nunca cole a Secret Key dentro dele.

## Testes e limites

- `npm test`: testes do handler com Cloudflare/banco simulados, ciclo do widget sem navegador, sintaxe do HTML e testes existentes do jogo. Isso não substitui teste real do widget e do PostgreSQL remoto.
- `supabase/tests/turnstile-rate-limit.sql`: teste SQL transacional, depois da camada 21, idealmente em staging; não cria usuários e termina em rollback. Não executar junto com tráfego real de cadastro/recuperação.
- O servidor exige sucesso de Siteverify, hostname exato e action `register` ou `recover`; token inválido/expirado não chega à RPC. O frontend nunca volta à chamada direta quando a Edge falha.
- Limite inicial para este beta: **5 tentativas por nick e ação a cada 15 minutos**, mais **300 por ação globalmente por janela de 15 minutos**. Contagem só ocorre após Turnstile válido. Contadores usam nick normalizado com SHA-256, sem senha/token/código. Hash de nick não equivale a anonimização forte.
- Contadores são gravados numa chamada RPC separada, antes da operação de conta. Na migração 17, um `raise exception` desfazia também a tentativa registrada; aquele contador não demonstrava proteção contra erros repetidos.
- A janela é fixa a partir da primeira tentativa. Operações da mesma ação são serializadas no banco. Expirados daquela ação são removidos na próxima tentativa; não se cria histórico permanente. Limite global também pode bloquear usuários legítimos sob ataque e exige acompanhamento/ajuste antes de ampliar o público.
- Não há rate limit confiável por IP nesta versão: headers fornecidos pelo cliente não são usados como identidade. Turnstile não substitui proteção contra DDoS, monitoramento, política de senha e segurança das sessões.
- O endpoint aceita somente a origem de produção atual. Testes localhost/preview precisam de configuração separada e deliberada de origem/hostname/chaves; não há bypass de teste no código de produção.
- Senhas: 8–40 caracteres, até 72 bytes UTF-8 para evitar truncamento silencioso no bcrypt existente.

## Se algo falhar

Não reenviar automaticamente um cadastro/recuperação após timeout: o banco pode ter concluído a operação mesmo sem a resposta chegar. Tentar entrar com a senha escolhida; depois de entrar, gerar/guardar novo código na central Segurança. O código recebido é preservado na tela mesmo se o login automático do cadastro falhar.

Antes do corte final, o fluxo antigo ainda é um bypass aberto temporário. Depois do corte, não restaurar grants anônimos como fallback automático: corrigir/republicar a Edge mantendo a proteção ou pausar cadastro/recuperação. O login existente não depende dessas RPCs. Aplicativos abertos ou cache antigo precisam atualizar.

Escopo: esta mudança não audita todas as RPCs SECURITY DEFINER e não altera o mecanismo legado que atualiza `auth.users`. A invalidação de sessões já existentes após recuperação permanece uma verificação separada, não garantida pela integração Turnstile.

Referências: [validação server-side Cloudflare](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/), [configuração de Edge Functions](https://supabase.com/docs/guides/functions/function-configuration), [segredos Edge](https://supabase.com/docs/guides/functions/secrets).
