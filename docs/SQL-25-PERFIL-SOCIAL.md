# Camada 25 — perfil social concorrente

Preparada em 03/09/2026 a partir da definição exportada pelo usuário. Ainda não aplicada em produção pelo assistente.

## Correção e limites

Altera somente `public.ensure_social_profile()`. A versão anterior capturava `unique_violation` e gerava outro código indefinidamente, inclusive quando o conflito era o próprio usuário já ter um perfil criado por outra chamada.

A nova versão rejeita ausência de autenticação, retorna o perfil existente e usa `INSERT ... ON CONFLICT DO NOTHING RETURNING friend_code`. Se nada foi inserido, faz uma **nova consulta** pelo próprio usuário, retornando o código confirmado pela outra transação. Se ainda não existe perfil próprio, tenta gerar outro código, até 16 tentativas; depois falha com `friend_code_generation_failed`. Não retorna códigos de outros usuários e não atualiza o registro existente.

A consulta separada importa porque, em Read Committed, um conflito pode impedir a inserção mesmo quando o registro concorrente não era visível ao início do comando. Referências: [PostgreSQL — INSERT](https://www.postgresql.org/docs/current/sql-insert.html) e [isolamento de transações](https://www.postgresql.org/docs/16/transaction-iso.html).

Preserva assinatura, retorno `text`, proprietário, permissões, geração criptográfica, formato do código, preferências e timestamps dos perfis existentes. Não altera tabelas, RLS, contas, Turnstile, missões ou arquivos do site. Outras funções que criam perfis sociais, como a inicialização do clube, não são modificadas nem declaradas corrigidas por esta camada.

O limite evita repetição ilimitada de colisões, mas não elimina a espera normal por uma transação concorrente que retenha um bloqueio. Em isolamento Repeatable Read/Serializable, conflitos podem exigir repetição da transação pelo chamador; não há promessa de sucesso sem erro em qualquer isolamento. Erros de chave estrangeira, triggers ou outros erros não são silenciados.

## Aplicação pelo usuário

1. Confirmar projeto `copa-pro`, camada 24 aplicada e backup disponível.
2. Abrir `supabase/25-perfil-social-concorrencia.sql` e copiar o arquivo inteiro.
3. No Supabase, clicar em **SQL Editor → New query**, colar e clicar em **Run**.
4. Enviar o resultado esperado `PERFIL_SOCIAL_CONCORRENCIA_OK`.

Execute somente o 25; não reaplique o schema nem migrações antigas. Não precisa publicar o site na Cloudflare. Depois, validar a área social com uma conta própria e conferir que o código de amizade continua igual após sair e entrar novamente na tela.

A migração inteira é transacional. A verificação inicial aceita apenas o hash do corpo original revisado ou do corrigido, normalizando quebras de linha. `definition_changed` ou `missing_function` exigem parar e revisar a definição atual; não remover a proteção. Se houver uma sessão com transação abortada, executar `ROLLBACK` antes de uma nova operação revisada. A verificação cobre o corpo, não todo o catálogo; não aplicar migrações simultâneas. Uma regressão deve receber correção progressiva, sem restaurar automaticamente a versão que trava.

## Verificação local

- `scripts/test-social-profile-concurrency-sql.mjs`: hashes, assinatura, autenticação, limite, nova consulta, formato original do código, ausência de alterações em permissões e de atualizações/deleções de perfis. Incluído em `npm test`.
- `scripts/verify-social-profile-postgres.mjs`: PostgreSQL nativo 18.4 temporário, limitado a `127.0.0.1`, com conexões independentes, banco fictício, identidade simulada e geração de bytes substituída somente no teste para provocar colisões determinísticas. Não acessa Supabase, não usa contas reais e não testa a criptografia do gerador.
- Cenários: reprodução do timeout antigo após criação concorrente; aplicação/reaplicação; OID/owner/ACL; duas chamadas bloqueadas; rollback do primeiro criador; 20 conexões da mesma conta; preferências/timestamps preservados; colisão temporária e permanente; usuários diferentes; ausência de login/perfil-pai; permissões; rollback e erro de trigger; divergência de definição.

O schema de teste é mínimo: não é homologação integral das triggers, RLS e fluxos sociais de produção. A fixture anterior é exclusiva de testes e nunca deve ser executada em produção.

Para repetir no Windows, usar uma instalação separada de `pg@8` e `@embedded-postgres/windows-x64@18.4.0-beta.17` feita com `--ignore-scripts`, apontar `PG_TEST_RUNTIME` para esse diretório e executar `node scripts/verify-social-profile-postgres.mjs`. O servidor é encerrado ao final; logs e dados sintéticos ficam na pasta temporária indicada na saída. O pacote tem esse identificador de versão e seus binários reportam PostgreSQL 18.4.
