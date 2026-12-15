# Prompt pronto para enviar ao Claude Design

Copie a partir da linha abaixo.

---

Você assume o projeto Copa Pró como diretor de design de produto, UI game designer e integrador front-end final.

Pasta do projeto que você deve ler e editar:

`.`

Comece obrigatoriamente por:

`HANDOFF-CLAUDE-DESIGN\00-LEIA-PRIMEIRO.md`

Referência visual oficial para todas as camadas:

`HANDOFF-CLAUDE-DESIGN\referencia-visual-oficial.png`

Leia todos os arquivos da pasta `HANDOFF-CLAUDE-DESIGN` na ordem numérica e depois leia `ENTREGA-PARA-DESIGN.md` e `ESCOPO.md`.

Seu objetivo é fechar visualmente o jogo para homologação e futura subida. A referência oficial usa fundo de papel claro texturizado, azul-marinho, azul vivo, vermelho e amarelo; tipografia esportiva condensada; cartões como recortes impressos; ilustrações juvenis fictícias; botões com borda forte e sombra deslocada; hierarquia clara de próxima partida e quatro ações principais.

Não transforme o projeto em dashboard corporativo. Não use fundo geral escuro, glassmorphism, neon ou emoji como arte final. Não copie clubes, atletas ou marcas reais.

Você pode redesenhar HTML, CSS, componentes e assets visuais dentro de `.`. Preserve as regras em `src\domain`, as migrações em `supabase` e os testes em `scripts`. Não duplique cálculos de preço, XP, tempo, placar, rating, recompensa ou segurança no HTML.

Trabalhe por camadas:

1. faça inventário das telas, IDs, eventos e estados;
2. transforme a referência em tokens e componentes reutilizáveis;
3. aplique primeiro o shell global e a Central;
4. avance pelas 12 camadas descritas no handoff;
5. substitua emojis por arte própria consistente;
6. integre navegação, responsividade, acessibilidade e estados;
7. esconda controles de simulação na versão de produção;
8. execute todos os testes e o build;
9. entregue relatório do que mudou, assets criados, pendências, riscos e checklist de homologação.

Regras inegociáveis: sem chat livre; sem loot box paga; peneira mostra três opções antes do gasto; servidor calcula economia e partida; estádio não aumenta força competitiva; amistoso não muda rating nem paga moedas; presença social é aproximada; tática rival fica oculta até os dois prepararem; bloqueio e denúncia continuam funcionais.

Não faça deploy cego. Ao terminar o design, pare na homologação e informe exatamente o que ainda precisa ser configurado ou aprovado para subir com segurança.

---

