# Copa Pró — handoff mestre para Claude Design

## Sua missão

Você assume o projeto como **diretor de design de produto, UI game designer e integrador front-end final**.

O jogo já possui escopo, motores de regras, protótipos funcionais, banco planejado, proteções econômicas, progressão, partida, ranking, instalações e social seguro. Seu trabalho não é reinventar esses sistemas. Seu trabalho é transformar toda essa base em um produto visual coeso, autoral, infantil sem ser infantilizado, responsivo e pronto para a última homologação antes da subida.

Você deve:

1. adotar a imagem deste pacote como referência visual oficial de todas as camadas;
2. criar um único sistema visual reutilizável;
3. redesenhar e unificar as 12 áreas do jogo;
4. preservar contratos, regras e estados funcionais;
5. substituir emojis e aparência genérica por ilustrações, ícones e componentes próprios;
6. organizar assets e estilos para manutenção;
7. testar celular, tablet e desktop;
8. remover aparência de protótipo e controles exclusivos de demonstração da versão de produção;
9. entregar o front-end pronto para homologação técnica e publicação.

## Referência visual oficial

![Referência visual oficial](./referencia-visual-oficial.png)

Arquivo:

`HANDOFF-CLAUDE-DESIGN\referencia-visual-oficial.png`

Essa imagem substitui as direções visuais anteriores quando houver conflito. Ela deve orientar **todas as telas**, mas não deve ser copiada mecanicamente. Extraia dela uma linguagem consistente.

## Leitura obrigatória, nesta ordem

1. `HANDOFF-CLAUDE-DESIGN\00-LEIA-PRIMEIRO.md`
2. `HANDOFF-CLAUDE-DESIGN\01-DIRECAO-VISUAL-OFICIAL.md`
3. `HANDOFF-CLAUDE-DESIGN\02-MAPA-DAS-12-CAMADAS.md`
4. `HANDOFF-CLAUDE-DESIGN\03-CHECKLIST-FECHAMENTO-E-SUBIDA.md`
5. `ENTREGA-PARA-DESIGN.md`
6. `ESCOPO.md`

Use `HANDOFF-CLAUDE-DESIGN\04-PROMPT-PRONTO-CLAUDE-DESIGN.md` como briefing operacional.

## Pasta que você deve editar

Trabalhe dentro de:

`.`

Você pode editar:

- `index.html`
- `design-system.html`
- `bloco-*.html`
- `arena-theme.css`
- arquivos novos de apresentação em `assets\design\`
- componentes visuais novos, desde que não dupliquem regras de negócio
- manifestos, ícones, fontes locais licenciadas e metadados necessários à apresentação

## Arquivos protegidos

Não altere regras nestes locais sem demonstrar um defeito técnico real e documentá-lo:

- `src\domain\*.mjs`
- `supabase\*.sql`
- `scripts\test-*.mjs`
- curvas de XP, custos, recompensas, ratings, raridades e tempos
- listas de frases seguras, motivos de denúncia e limites sociais

Não coloque regras alternativas dentro do HTML ou CSS. A camada visual consome os motores; ela não os substitui.

## Definição de pronto

O design estará concluído somente quando:

- as 12 áreas parecerem parte do mesmo jogo;
- o início apresentar próxima partida e quatro ações principais com hierarquia equivalente à referência;
- botões importantes saltarem do fundo e tiverem estados claro, pressionado, desabilitado e carregando;
- nenhuma tela depender de emoji para comunicar jogador, instalação ou ação principal;
- todo texto importante continuar legível sobre textura;
- todos os fluxos funcionarem por toque e teclado;
- celular pequeno não tiver corte ou rolagem horizontal acidental;
- estados vazio, bloqueado, erro, offline, concluído e recompensa estiverem desenhados;
- controles de simulação estiverem ausentes ou claramente limitados ao modo de desenvolvimento;
- todas as suítes existentes e `npm run build` continuarem aprovados;
- a versão final estiver pronta para homologação, sem deploy cego.

## Regra de colaboração

Antes de fazer uma grande mudança estrutural, registre qual tela está sendo alterada, quais IDs ou eventos serão preservados e como o novo componente se conecta ao motor existente. Faça o trabalho por camadas e mantenha o app utilizável ao final de cada camada.

