# Ligas com NPCs — base isolada (camada 26)

## Entregue

- Nova estrutura privada `league_v2`, sem mudar tabelas, funções ou resultados do campeonato atual.
- Ligas com dez vagas e calendário completo: nove rodadas, cinco jogos por rodada, 45 pares únicos.
- NPCs explícitos sem usuário, senha, perfil ou carteira. Força por categoria, não ajustada ao placar.
- Entrada idempotente de clube real, sob trava transacional. Vaga só pode ser substituída se TODOS os seus jogos permanecerem sem preparação.
- Nova liga completa quando não há vaga segura; não há fila obrigatória esperando pessoas.
- Revisão da identidade da vaga: tarefa antiga de NPC é recusada depois de uma pessoa ocupar a vaga.
- Tabelas sem acesso direto de clientes; apenas funções de servidor podem inscrever/preparar.

## Não ativar em produção ainda

O arquivo `supabase/26-base-ligas-npcs.sql` é de preparação e homologação. Não está ligado ao app, não cria grupos ao ser aplicado e não faz inscrição automática. Nesta etapa não há alteração visual nem nova pasta para Cloudflare.

Ainda faltam: motor de partidas/fases e decisões dos NPCs, respostas no intervalo, fechamento/recompensas idempotentes, classificação da nova liga, integração de telas, transição entre temporadas, regras de promoção/rebaixamento e ativação gradual. Novos clubes começam na categoria 1; as demais categorias têm estrutura, mas não promoção automática.

Não usar a função interna de preparação como RPC de jogador: ela é um primitivo de servidor, sem decisões individuais ou autorização por participante. A camada futura deve fazer isso antes de chamá-la.

## Validação real

Executado `scripts/verify-npc-leagues-postgres.mjs` contra PostgreSQL temporário no próprio computador, sem Supabase nem dados reais. Nove grupos de cenários: reaplicação; lotação/calendário; vinte inscrições simultâneas do mesmo clube; quinze clubes concorrentes; tarefa NPC obsoleta; preservação de vagas preparadas; rollback; permissões; força por categoria e preservação do legado.

Reexecutar no Windows com `PG_TEST_RUNTIME` apontando para uma instalação isolada de `pg` e `@embedded-postgres/windows-x64`. O script cria seu próprio diretório temporário e encerra o banco ao terminar. Não precisa de credenciais de produção.

Seguir o contrato de locks: inscrição usa trava global e depois grupo; motor deve travar grupo antes de partida. Não conceder DML direto às tabelas nem permitir alteração de vagas históricas. Testes usam tabelas mínimas equivalentes para dependências; a homologação integrada com todas as migrações ainda é necessária.
