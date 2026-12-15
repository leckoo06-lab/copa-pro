# Camada 24 — coleta única da missão

Preparada em 03/09/2026. Ainda não aplicada em produção pelo assistente.

## Escopo

Altera somente `public.collect_mission()`, a partir da definição exportada do banco pelo usuário. Não muda valores, prazo, assinatura, tipo de retorno, proprietário ou permissões. Não altera tabelas, contas, Turnstile, frontend ou outras funções de recompensa.

A leitura da missão usa `FOR UPDATE`, mantendo a linha bloqueada até o fim da transação. Outra coleta da mesma missão espera; depois que a primeira remove e confirma a missão, a segunda não a encontra e retorna o erro existente `sem missao ativa`, sem nova recompensa. Em isolamento mais forte, um conflito pode produzir erro de serialização em vez desse erro. O incremento de XP e o cálculo do nível usam o valor da própria linha no `UPDATE`, sem uma leitura anterior sujeita a desatualização. Moedas e pontos mantêm seus incrementos existentes. O bloqueio segue o comportamento documentado em [PostgreSQL — SELECT](https://www.postgresql.org/docs/current/sql-select.html) e [isolamento de transações](https://www.postgresql.org/docs/18/transaction-iso.html).

Atualizar o perfil e remover a missão continuam na mesma transação: se houver falha, ambas as operações são revertidas. Isso não é uma chave de idempotência para novas missões: uma nova missão iniciada e terminada pode ser coletada normalmente. Também não corrige outras funções que eventualmente escrevam XP com valores desatualizados.

## Aplicação

1. Confirmar que o projeto é `copa-pro`, a camada 23 já foi aplicada e há backup disponível.
2. Abrir `supabase/24-missoes-coleta-atomica.sql` e copiar todo o conteúdo.
3. No Supabase, clicar em **SQL Editor → New query**, colar e clicar em **Run**.
4. Esperar `MISSOES_COLETA_ATOMICA_OK` e enviar o resultado.

Execute somente o arquivo 24. Não reaplique `schema.sql` nem pacotes antigos, pois podem restaurar a versão vulnerável. Não é necessário publicar o site na Cloudflare.

A migração é transacional e aceita somente o hash do corpo original revisado ou do corpo corrigido. Em caso de `definition_changed` ou `missing_function`, pare e envie o erro: não remova essa proteção. Se o editor mantiver uma transação abortada, execute `ROLLBACK` antes de uma nova operação revisada. A proteção verifica o corpo, não todo o catálogo do banco. Não executar migrações concorrentes enquanto aplica este arquivo.

Não há rollback automático para a versão vulnerável. Uma eventual regressão deve receber correção progressiva. Não tentar reproduzir a duplicação em contas reais.

## Testes locais

- `scripts/test-mission-collection-sql.mjs`: verifica o diff restrito ao bloqueio e incremento de XP, hashes, contrato e ausência de alterações em permissões ou tabelas. Integrado ao `npm test`.
- `scripts/verify-mission-collection-postgres.mjs`: PostgreSQL nativo 18.4, temporário, ouvindo somente em `127.0.0.1`, com dados fictícios e identidade simulada. Sem acesso ao Supabase. O servidor é encerrado no final; dados sintéticos e log ficam na pasta temporária indicada na saída.
- A versão anterior foi testada com duas conexões sobrepostas e duplicou moedas e pontos. A versão corrigida concedeu uma única recompensa; uma atualização concorrente de XP também foi preservada.
- Verificados ainda: repetição de chamadas, usuários independentes, ausência de login, conta diferente, missão não terminada, rollback, falha ao remover a missão, permissões `anon`/`authenticated`, reaplicação, preservação de OID/owner/ACL e bloqueio de definição divergente.

O teste usa schema mínimo e não representa uma homologação integral das políticas RLS, triggers ou de todas as funções do banco de produção. A fixture anterior existe somente para regressão local e nunca deve ser executada em produção.

Para repetir no Windows, instalar `pg@8` e `@embedded-postgres/windows-x64@18.4.0-beta.17` com `--ignore-scripts` em diretório temporário separado, definir `PG_TEST_RUNTIME` para esse diretório e executar `node scripts/verify-mission-collection-postgres.mjs`. O pacote usa esse identificador de versão; os binários reportam PostgreSQL 18.4. Não é necessário instalar dependências no projeto do jogo.
