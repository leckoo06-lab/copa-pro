# Camada 23 — autorização de partidas

Preparada em 03/09/2026 a partir das quatro definições do CSV exportado pelo usuário. Aplicação em produção ainda depende da execução pelo usuário e da confirmação do resultado.

## Escopo

- `ready_for_season_match(uuid,text,text)`
- `send_season_match_message(uuid,text)`
- `submit_halftime_decision(uuid,uuid,text,text,uuid,uuid)`
- `resolve_expired_halftime(uuid)`

Após buscar o clube pelo `auth.uid()`, todas passam a rejeitar `NULL` com `club_missing`, antes de consultar/bloquear a partida. A checagem de participação exige uma igualdade verdadeira com um dos clubes; `NULL` não permite prosseguir. As assinaturas, regras de jogo, locks existentes, recompensas e permissões são preservadas. O retorno foi explicitamente qualificado como `public.season_matches` sem mudança de tipo.

Não há alteração no Turnstile, frontend, contas, tabelas, missões ou perfil social. Não há revogação global nem necessidade de publicar o site novamente. Os avisos SECURITY DEFINER podem continuar: a migração corrige autorização, não elimina a característica sinalizada pelo Advisor.

## Aplicação pelo usuário

1. Confirmar projeto `copa-pro`, com as camadas anteriores aplicadas, e disponibilidade de backup.
2. Abrir `supabase/23-partidas-autorizacao.sql` e copiar o arquivo inteiro.
3. Supabase → SQL Editor → New query → colar → Run.
4. Resultado esperado: `PARTIDAS_ACESSO_CORRIGIDO_OK`.
5. Enviar o resultado, sem credenciais ou dados de contas.

Tudo ocorre em uma transação. Uma verificação inicial aceita apenas os hashes dos corpos originais exportados ou dos corpos corrigidos, normalizando quebras de linha. Se aparecer `definition_changed` ou `missing_function`, não retirar a proteção nem executar partes soltas: exportar novamente as definições para revisão. Em caso de sessão ainda em transação abortada, executar `ROLLBACK` antes de repetir uma operação revisada.

Depois do sucesso, testar uma partida normal com contas de teste participantes. Não tentar reproduzir a falha em partidas de terceiros. Não reaplicar camadas antigas, pois podem restaurar o corpo vulnerável. Rollback operacional não deve restaurar a brecha automaticamente: em caso de regressão, analisar o erro e aplicar correção progressiva.

## Verificação local

- `scripts/test-match-access-sql.mjs`: confirma que somente os dois controles de autorização de cada corpo mudaram; verifica assinaturas-alvo, hashes de proteção e ausência de alterações em grants.
- `scripts/verify-match-access-postgres.mjs`: execução real de PL/pgSQL em PGlite 0.5.8, instalado separadamente numa pasta temporária; banco em memória, com schema mínimo, identidade simulada e simulador de partida substituído por um registro de chamadas. Não acessa Supabase nem cria contas reais.
- A versão anterior permitiu a alteração da mensagem da partida por uma identidade sem clube nesse ambiente. Após aplicar a migração, foram verificados: ausência de login, ausência de clube, terceiro com clube, partida inexistente, lado nulo, leitura antecipada de partida finalizada, jogadores mandante/visitante, preparo e decisões de intervalo, prazo de 24h, reaplicação, preservação de OIDs/owners/ACLs e aborto por divergência no corpo.
- Não é homologação completa das triggers, RLS, limites e simulação do banco de produção. Esses componentes não foram substituídos pela migração e não são declarados auditados por este teste.

Para repetir o teste PostgreSQL, instalar `@electric-sql/pglite@0.5.8` em um diretório separado, definir `PGLITE_TEST_RUNTIME` para esse diretório e executar `node scripts/verify-match-access-postgres.mjs`. O conjunto padrão `npm test` executa o teste estrutural, não instala dependências nem se conecta à produção.
