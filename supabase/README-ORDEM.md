# Copa Pró — ordem das migrações

O banco é a autoridade para conta, elenco oficial, campeonato, partida, economia, evolução, instalações e social. Não exponha uma chave `service_role` no navegador.

Em um projeto Supabase novo, execute no SQL Editor exatamente nesta ordem:

1. `schema.sql`
2. `02-register.sql`
3. `03-corrige-cadastro.sql`
4. `04-clubes-elenco-v2.sql`
5. `05-identidade-progressao-v21.sql`
6. `06-campeonato-online.sql`
7. `07-ranking-temporada.sql`
8. `08-elenco-escalacao.sql`
9. `09-motor-partida.sql`
10. `10-planos-taticos.sql`
11. `11-evolucao-colecao.sql`
12. `12-estadio-instalacoes.sql`
13. `13-social-seguro.sql`
14. `14-fechamento-seguranca.sql`
15. `15-integracao-produto.sql`
16. `16-campeonato-fechamento.sql`
17. `17-recuperacao-conta.sql`
18. `18-permissoes-rpc.sql`
19. `19-ranking-retorno.sql`
20. `20-hardening-advisor.sql` — registro das correcoes manuais; nao reabre anon.
21. `21-turnstile-preparacao.sql` — aplicar antes de publicar a Edge Function.
22. `22-turnstile-corte-final.sql` — SOMENTE apos publicar e testar Edge + frontend.
23. `23-partidas-autorizacao.sql` — exige clube e participacao nas quatro RPCs de partidas; instrucoes em `docs/SQL-23-PARTIDAS.md`.
24. `24-missoes-coleta-atomica.sql` — impede recompensa duplicada na coleta simultanea da mesma missao; instrucoes em `docs/SQL-24-MISSOES.md`.
25. `25-perfil-social-concorrencia.sql` — reutiliza o perfil social criado em paralelo e limita tentativas de codigo; instrucoes em `docs/SQL-25-PERFIL-SOCIAL.md`.

Para as camadas 20–22, seguir `docs/TURNSTILE.md`. Nao incluir o corte final no pacote automatico das migracoes antigas. Enquanto 22 nao for aplicado, RPCs anonimas antigas ainda permitem contornar o widget.

## Estado do projeto conectado em 31/08/2026

As camadas 07–19 foram aplicadas com sucesso no SQL Editor. A verificação remota posterior à camada 19 confirmou 9 tabelas, 7 RPCs privadas bloqueadas para `anon` e zero linhas anônimas nas tabelas sensíveis verificadas por RLS.

A primeira homologação com duas contas encontrou uma incompatibilidade `citext`/`text` na RPC paginada do ranking. A camada 19 corrigiu o contrato, foi aplicada e o cenário completo foi repetido com sucesso com uma nova dupla de contas temporárias.

`APLICAR-07-A-17.sql` fica preservado como pacote reproduzível das migrações. Não o reaplique em banco atualizado sem revisar o histórico. Para conferir o schema sem alterar dados, execute `node scripts/verify-remote-schema.mjs`.
## Regras de aplicação

- Em banco existente, aplique somente as camadas ainda não executadas e registre o histórico.
- Faça backup antes de qualquer alteração de produção.
- Nunca copie apenas uma função isolada: cada arquivo pode depender de tabelas, índices, triggers, políticas RLS e permissões criadas antes.
- A camada 17 é obrigatória antes de abrir novos cadastros: ela entrega recuperação por código, exige senha de 8 caracteres e revoga o cadastro público antigo.
- As migrações não apagam contas de usuários.

## Verificação mínima depois da camada 17

- Criar uma conta e guardar o código de recuperação.
- Entrar, criar um clube e confirmar 11 titulares.
- Abrir Campeonato Online e preparar uma partida.
- Enviar uma decisão de intervalo e confirmar atualização do placar.
- Iniciar e coletar um treino; conferir carteira e XP.
- Iniciar uma obra; conferir prazo e coleta.
- Adicionar duas contas por código, desafiar, bloquear e denunciar nome.
- Trocar a senha com o código e confirmar que o código anterior não funciona novamente.

Os testes estáticos locais, as migrações 01–19, a verificação remota de permissões e a homologação completa com duas contas foram aprovados no projeto Supabase conectado. A publicação continua sendo uma etapa separada e não foi executada.
