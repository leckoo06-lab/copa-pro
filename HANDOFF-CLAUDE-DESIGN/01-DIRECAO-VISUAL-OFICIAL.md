# Direção visual oficial — Copa Pró

## Conceito

**Caderno tático de um jovem craque + revista esportiva colecionável + recortes de arquibancada.**

O resultado deve parecer impresso, enérgico e humano. A criança precisa sentir que está montando a própria história no futebol. Não usar aparência de dashboard corporativo, cassino, aplicativo financeiro, painel genérico de IA ou fantasia medieval.

## Paleta-base

Use tokens centralizados e ajuste após testes de contraste:

| Papel | Uso | Cor inicial |
|---|---|---|
| Creme de papel | fundo principal | `#F4E9D4` |
| Papel claro | superfícies e cartões | `#FFF8E9` |
| Azul-marinho | títulos, bordas e ações estruturais | `#06284F` |
| Azul vivo | navegação, progresso e destaques | `#117CCB` |
| Vermelho esportivo | campeonato, alertas positivos e rivalidade | `#E12B24` |
| Amarelo troféu | XP, estrela, recompensa e atenção | `#F7B719` |
| Grafite de lápis | diagramas e texto auxiliar | `#6D6A61` |
| Verde de confirmação | sucesso funcional, uso moderado | `#238457` |

Não usar fundo geral preto ou azul quase preto. O azul-marinho pertence a painéis, faixas, tipografia e bordas; a base continua clara.

## Texturas

- Papel com granulação muito suave no fundo.
- Pincel seco em azul, vermelho ou amarelo para faixas e destaques.
- Bordas levemente irregulares em superfícies grandes.
- Rabiscos táticos discretos apenas em áreas vazias.
- Sombras deslocadas e secas, sem excesso de blur.
- Textura nunca pode reduzir contraste de texto ou esconder estado de botão.

Não aplique textura pesada em cada componente. Cartões com muita informação precisam de áreas internas limpas.

## Tipografia

- Títulos principais: condensada, esportiva, caixa alta, forte.
- Títulos de seção: condensada ou grotesca forte.
- Números de placar, nível e moedas: alta legibilidade, peso máximo.
- Corpo, explicações infantis e acessibilidade: sans-serif simples e generosa.

Escolha famílias licenciadas para uso no produto e, quando possível, hospede-as localmente. Não dependa de fonte remota sem fallback.

## Profundidade dos botões

Todos os botões de ação precisam “saltar” visualmente:

- preenchimento de alto contraste;
- contorno espesso ou recorte claro;
- sombra inferior deslocada;
- área de toque mínima de 44×44 px;
- estado hover elevado apenas em dispositivos que suportam hover;
- estado pressionado movendo o botão para baixo e reduzindo a sombra;
- foco de teclado visível;
- estado desabilitado compreensível sem depender apenas de opacidade;
- ícone e texto quando o significado não for óbvio.

Botão principal por tela: azul vivo, vermelho esportivo ou amarelo conforme a função. Não criar cinco CTAs competindo no mesmo nível.

## Cartões e superfícies

- Cartões grandes como recortes impressos montados em camadas.
- Cantos não precisam ser todos iguais: alternar recorte de ingresso, faixa, papel e cartão de coleção dentro de um conjunto controlado.
- Borda azul-marinho forte para componentes centrais.
- Sombra curta e deslocada para separar do papel.
- Abas ou bandeirolas no canto para notificações, raridade e categoria.
- Informação interna alinhada e limpa; não inclinar textos funcionais.

## Ilustrações

- Atletas totalmente fictícios, diversos e juvenis.
- Estilo editorial esportivo desenhado, compatível com a referência.
- Retratos com expressão, postura e silhueta reconhecíveis.
- Uniformes e escudos do universo Copa Pró, sem clubes ou marcas reais.
- Instalações ilustradas em progressão clara de nível.
- Partida 2D pode usar personagens simplificados, mas não emojis.

Crie assets em famílias: retratos, escudos, estádios, instalações, troféus, ícones de sistema e fundos. Não gere cada tela com um estilo diferente.

## Movimento

- Pressão do botão: 80–120 ms.
- Entrada de cartão/recompensa: 180–260 ms.
- Barra de XP: animar somente o trecho ganho.
- Gol, contratação, construção e troféu: animação curta e interrompível.
- Respeitar `prefers-reduced-motion`.
- Evitar parallax, tremor contínuo e loops decorativos.

## Acessibilidade

- Contraste WCAG AA para textos essenciais.
- Não usar somente cor para vitória, derrota, raridade ou bloqueio.
- Texto-base confortável em celular.
- Ícones acompanhados de rótulos nas ações principais.
- Navegação por teclado e foco visível.
- Áreas de toque espaçadas.
- Alternativa textual para ilustrações informativas.
- Não posicionar texto crítico sobre personagens ou pinceladas carregadas.

## O que evitar

- Fundo escuro geral.
- Glassmorphism e neon.
- Gradientes genéricos de SaaS.
- Emoji como arte final.
- Brasões reais ou parecidos demais com marcas licenciadas.
- Excesso de selos, estrelas e texturas competindo com a ação principal.
- Texto pequeno em caixa alta para explicações longas.
- Componentes idênticos e arredondados como um dashboard administrativo.
- Imagens raster contendo textos funcionais que deveriam ser HTML.

