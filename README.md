# Copa Pró

RPG online de futebol para crianças. Cada jogador cria o seu clube, monta o elenco, treina, disputa campeonatos e sobe no ranking contra os amigos, num ambiente seguro: sem chat livre, sem nomes reais e sem compras com dinheiro real.

<p>
<img src="assets/og-copa-pro.png" width="520" alt="Copa Pró">
<img src="docs/prints/tela-inicial-celular.png" width="220" alt="Tela inicial no celular">
</p>

## O problema

As crianças queriam um jogo de futebol para competir entre si. Os jogos do mercado têm chat com estranhos, compras com dinheiro real e caixas de recompensa pagas. Não havia uma opção segura, simples para uma criança de 7 anos e profunda o bastante para durar semanas.

## A solução

Um RPG de futebol no navegador, instalável no celular, com conta, clube próprio, elenco de jogadores fictícios, partidas com tática, campeonato online e ranking por temporada. Toda a lógica que vale pontos roda no servidor.

## Números do projeto

| Item | Número |
| --- | --- |
| Linhas de código (JS, SQL, HTML, CSS) | ~15,9 mil |
| Scripts de teste automatizado | 55 (todos aprovados) |
| Arquivos de banco (migrações SQL em camadas) | 28 |
| Telas | 12 |

## Funcionalidades entregues

- Conta por nick e senha, com código secreto de recuperação de uso único.
- Clube com estúdio de brasão e uniforme, elenco, escalação e táticas sincronizados.
- Campeonato online compartilhado: preparação assíncrona, dois tempos, intervalo e resolução automática em 24 h.
- Ranking e calendário só com dados reais: uma falha de conexão não inventa adversário.
- Evolução, treinos, missões, mercado, peneira, álbum e recompensas calculados no servidor.
- Estádio e instalações, com proteção contra pagamento duplicado.
- Amigos por código, desafios sem chat livre, presença aproximada, bloqueio e denúncia.
- PWA instalável, cache offline versionado, navegação por teclado, redução de movimento e estados de erro.

## Arquitetura e stack

| Camada | Tecnologia | Papel |
| --- | --- | --- |
| Interface | JavaScript, HTML, CSS, Vite | 12 telas: central, clube, elenco, partida, táticas, álbum, ranking, evolução, estádio, social… |
| App no celular | PWA com service worker | Instala sem loja e funciona offline |
| Banco e contas | Supabase (Postgres, Auth, RLS) | Dados protegidos por regras de acesso linha a linha |
| Regras do jogo | Funções no servidor (RPC em SQL) | Atributos, moedas e resultados nunca são alterados pelo navegador |
| Partidas e publicação | Cloudflare Worker | Motor de partida e hospedagem |
| Anti-robô | Cloudflare Turnstile | Protege o cadastro |

## Problemas reais resolvidos

| Problema | Solução |
| --- | --- |
| Numa versão só no navegador, dava para editar atributos e moedas | Toda a progressão passou para funções no servidor com RLS; a verificação remota confirmou zero acesso anônimo às tabelas sensíveis |
| Jogo online com crianças | Sem chat livre, sem nomes reais e sem compras; amizade por código, bloqueio e denúncia |
| Banco que cresceu em 28 mudanças | Migrações numeradas, com ordem documentada (`supabase/README-ORDEM.md`) e conferência de cada camada |
| Garantir que tudo funciona junto | `npm run check` roda os testes, gera o build e valida páginas, assets, links, PWA e worker; homologação com duas contas reais |

## Como rodar

```bash
npm install
npm test        # 55 testes
npm run dev     # http://127.0.0.1:8765
npm run check   # testes + build + verificação
```

Banco: aplique os arquivos de `supabase/` na ordem descrita em `supabase/README-ORDEM.md`. A URL e a chave publicável do Supabase ficam em `index.html`. Essa chave foi feita para ir no navegador e a segurança fica nas regras RLS e nas funções do servidor.

## Método

Documento mestre de escopo (`ESCOPO.md`) antes do código, construção em blocos com teste para cada um, revisão de produto, handoff para design e checklist de publicação (`RELEASE-FINAL.md`, `HOMOLOGACAO-RESULTADO.md`).

---

Desenvolvido por **Francisco Alisson Rannov Rodrigues**.
