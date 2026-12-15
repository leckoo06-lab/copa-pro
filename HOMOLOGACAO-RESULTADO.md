# Copa Pro — resultado da homologação local

Data: 31/08/2026

## Resultado local

Status: **APROVADO**.

- 39 arquivos de teste aprovados.
- 12 páginas geradas pelo build.
- 26 assets validados.
- PWA, manifest, service worker e worker de partida validados.
- Integrações de navegação, acessibilidade, presença, campeonato, evolução, instalações, social, álbum e segurança cobertas pela suíte local.
- Nenhuma publicação foi executada.

Comando de homologação:

```powershell
npm run check
```

## Estado do Supabase conectado

Status: **CAMADAS 01–19 APLICADAS E SEGURANÇA REMOTA APROVADA**.

O SQL Editor confirmou as camadas 07–17, `COPA_PRO_CAMADA_18_PERMISSOES_APLICADA` e `COPA_PRO_CAMADA_19_RANKING_APLICADA`. A verificação remota posterior à camada 19 confirmou 9 tabelas, 7 RPCs privadas bloqueadas para `anon` e zero linhas anônimas nas tabelas sensíveis de progresso, social e estádio.

Comando de conferência sem alteração de dados:

```powershell
node scripts/verify-remote-schema.mjs
```

O pacote `supabase/APLICAR-07-A-17.sql` fica preservado como artefato de migração; não deve ser reaplicado sem revisão do histórico.

## Critério para o “finalizado” definitivo

- [x] Aplicar as migrações 07 a 17 no Supabase correto.
- [x] Confirmar o status final sem erro.
- [x] Confirmar tabelas e RPCs remotamente, somente leitura.
- [x] Aplicar a camada 18 e confirmar que RPCs privadas retornam acesso negado para `anon`.
- [x] Rodar novamente `npm run check`.
- [x] Aplicar a camada 19 que corrige o retorno `citext`/`text` do ranking.
- [x] Testar cadastro, recuperação, campeonato, partida, ranking, presença e interação social com duas contas reais.
- [x] Aprovar tecnicamente a versão para uma futura etapa de publicação; nenhuma publicação foi executada.

Status final: **APROVADO TECNICAMENTE E NÃO PUBLICADO**.

