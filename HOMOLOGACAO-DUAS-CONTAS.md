# Copa Pro — homologação funcional com duas contas

Data: 31/08/2026

## Primeira execução

Contas criadas no Supabase:

- `qa_thy82q5a`
- `qa_thy82q5b`

Não foram gravadas senhas nem códigos de recuperação no workspace.

Fluxos aprovados antes da interrupção:

- cadastro seguro, código de recuperação e login;
- criação dos dois clubes, elencos, carteiras, evolução e instalações;
- presença, código de amigo, convite e aceite;
- desafio amistoso e resolução sem recompensa competitiva;
- campeonato compartilhado, escalação automática, tática, primeiro tempo, intervalo e resultado.

A execução encontrou erro real na RPC de ranking: `profiles.nick` é `citext`, enquanto a função declarava `text` sem conversão explícita. A correção foi aplicada por `supabase/19-ranking-retorno.sql` e confirmada no SQL Editor em 31/08/2026.

Após a aplicação, a verificação remota confirmou que as RPCs privadas continuam bloqueadas para acesso anônimo e que as tabelas sensíveis não vazam linhas via RLS. A suíte local completa também passou com 39 arquivos de teste, 12 páginas e 26 assets.

## Execução final após a camada 19

Contas temporárias:

- `qa_ti0etl4a`
- `qa_ti0etl4b`

Resultado aprovado:

- cadastro seguro, login e códigos de recuperação;
- clubes, elencos, carteiras, evolução e instalações;
- presença, convite, aceite e desafio amistoso seguro;
- campeonato compartilhado, escalação, tática, primeiro tempo, intervalo e encerramento;
- partida concluída em 2–1 e as duas equipes presentes no ranking corrigido;
- treino iniciado e bloqueio de obra confirmado para clube nível 1, respeitando o desbloqueio no nível 6;
- denúncia, bloqueio, remoção da amizade e recuperação de conta com invalidação do código antigo.

As contas `qa_ti0afapa` e `qa_ti0afapb` pertencem à tentativa intermediária interrompida no teste de instalação. Nenhuma senha ou código de recuperação foi salvo no workspace.

Status: **APROVADO — HOMOLOGAÇÃO COMPLETA COM DUAS CONTAS**.
