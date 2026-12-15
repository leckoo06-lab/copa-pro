const pathname = location.pathname.toLowerCase();
const isEvolution = pathname.includes('bloco-10-evolucao');
const isSocial = pathname.includes('bloco-12-social');
const pageKey = isEvolution ? 'evolution' : 'social';

if (isEvolution || isSocial) {
  document.body.classList.add('journey-editorial', isEvolution ? 'evolution-editorial' : 'social-editorial');
  installNavigation();
  installBanner();
  if (isEvolution) installRoad();
  if (isSocial) installSafetySeal();
  installTutorial();
}

function installNavigation() {
  const nav = document.createElement('nav');
  nav.className = 'journey-nav';
  nav.setAttribute('aria-label', 'Evolução e comunidade');
  nav.innerHTML = `
    <a href="./bloco-10-evolucao.html" ${isEvolution ? 'aria-current="page"' : ''}>Evolução e coleção</a>
    <a href="./bloco-12-social.html" ${isSocial ? 'aria-current="page"' : ''}>Amigos e desafios</a>
    <button type="button" id="startJourneyTour">Como funciona?</button>`;
  document.querySelector('.top, header')?.insertAdjacentElement('afterend', nav);
}

function installBanner() {
  const banner = document.createElement('section');
  banner.className = 'journey-banner';
  const content = isEvolution
    ? ['XP', 'Cresça rápido no começo, escolha no longo prazo', 'Sempre mostramos de onde vem cada recompensa e o que será desbloqueado. Não há caixa-surpresa paga nem perda escondida.', 'Progressão justa']
    : ['✓', 'Competição social sem exposição', 'Código de amigo, frases prontas, desafio assíncrono e moderação. Sem chat livre, telefone, localização ou foto enviada.', 'Proteção infantil'];
  banner.innerHTML = `<b class="journey-banner-icon">${content[0]}</b><div><strong>${content[1]}</strong><p>${content[2]}</p></div><span class="journey-banner-tag">${content[3]}</span>`;
  document.querySelector('.journey-nav')?.insertAdjacentElement('afterend', banner);
}

function installRoad() {
  const road = document.createElement('section');
  road.className = 'evolution-road';
  road.setAttribute('aria-label', 'Caminho de evolução do clube');
  road.innerHTML = `<h2>Seu caminho até virar lenda</h2><div class="evolution-road-track">
    <article class="road-stop done"><b>Nível 1</b><span>Clube criado</span></article>
    <article class="road-stop now"><b>Nível 2</b><span>Treino e missões</span></article>
    <article class="road-stop"><b>Nível 3</b><span>Mercado e peneira</span></article>
    <article class="road-stop"><b>Nível 5</b><span>Copa da Cidade</span></article>
    <article class="road-stop"><b>Nível 10</b><span>Academia de craques</span></article>
  </div>`;
  document.querySelector('.journey-banner')?.insertAdjacentElement('afterend', road);
}

function installSafetySeal() {
  const target = document.querySelector('#view-central .panel-body, #view-central .fair');
  if (!target) return;
  const seal = document.createElement('aside');
  seal.className = 'safety-seal';
  seal.innerHTML = '<b>✓</b><div><strong>Ambiente protegido</strong><span>Apelidos podem ser denunciados, jogadores podem ser bloqueados e todas as mensagens são frases esportivas prontas.</span></div>';
  target.insertAdjacentElement('beforeend', seal);
}

function installTutorial() {
  const button = document.querySelector('#startJourneyTour');
  const steps = isEvolution ? [
    ['.summary', 'Seu progresso em um olhar', 'Aqui ficam nível, recursos e ritmo de evolução. Toque nos cartões originais da tela para ver detalhes quando disponíveis.'],
    ['.tabs', 'Escolha uma atividade', 'Treino, missões, álbum, mercado e conquistas são caminhos diferentes. Você não precisa fazer tudo ao mesmo tempo.'],
    ['.panel', 'Decida sabendo o resultado', 'Cada ação mostra custo, tempo e recompensa. A estratégia aparece mais tarde, depois de um começo simples.'],
    ['.evolution-road', 'Saiba o que vem depois', 'Os desbloqueios têm nível conhecido. Nada importante depende de uma compra surpresa.']
  ] : [
    ['.code', 'Adicione sem expor dados', 'Compartilhe apenas o código esportivo. O jogo não mostra telefone, e-mail, localização ou idade.'],
    ['.tabs', 'Tudo separado por assunto', 'Amigos, desafios e segurança têm áreas próprias para a criança encontrar rápido o que precisa.'],
    ['#view-central .panel', 'Encontre e escolha', 'Busque pelo código, confira apenas informações do clube e decida se quer adicionar.'],
    ['.safety-seal', 'Você sempre tem controle', 'Bloquear interrompe o contato. Denunciar envia o apelido para análise sem punir automaticamente.']
  ];

  let index = 0;
  let layer;
  let card;
  let focused;

  const close = (completed = false) => {
    focused?.classList.remove('tour-focus');
    layer?.remove();
    card?.remove();
    if (completed) localStorage.setItem(`copa-pro-tour-${pageKey}-v1`, 'done');
    button?.focus();
  };

  const render = () => {
    focused?.classList.remove('tour-focus');
    const [selector, title, copy] = steps[index];
    focused = document.querySelector(selector);
    focused?.classList.add('tour-focus');
    focused?.scrollIntoView({ behavior: 'smooth', block: 'center' });
    card.innerHTML = `<small>Passo ${index + 1} de ${steps.length}</small><h2>${title}</h2><p>${copy}</p><div class="tour-actions"><button type="button" class="tour-skip">Pular tutorial</button><button type="button" class="tour-next">${index === steps.length - 1 ? 'Entendi' : 'Próximo'}</button></div>`;
    card.querySelector('.tour-skip').addEventListener('click', () => close(true));
    card.querySelector('.tour-next').addEventListener('click', () => {
      if (index === steps.length - 1) close(true);
      else { index += 1; render(); }
    });
    card.querySelector('.tour-next').focus();
  };

  const start = () => {
    close(false);
    index = 0;
    layer = document.createElement('div');
    layer.className = 'tour-layer';
    card = document.createElement('section');
    card.className = 'tour-card';
    card.setAttribute('role', 'dialog');
    card.setAttribute('aria-modal', 'true');
    card.setAttribute('aria-label', 'Tutorial da tela');
    document.body.append(layer, card);
    render();
  };

  button?.addEventListener('click', start);
  document.addEventListener('keydown', (event) => { if (event.key === 'Escape' && card?.isConnected) close(true); });
  if (!localStorage.getItem(`copa-pro-tour-${pageKey}-v1`)) setTimeout(start, 500);
}
