/* Guided discovery. Official progress determines presentation, never permissions. */
(() => {
  const stages=[{level:1,name:'Time da turma',text:'Conheça seus jogadores e prepare uma partida.'},{level:3,name:'Clube de bairro',text:'Aprenda a reforçar o elenco e planejar sua evolução.'},{level:6,name:'Clube da cidade',text:'Instalações e administração entram no seu dia a dia.'},{level:10,name:'Clube competitivo',text:'Aprofunde decisões e busque melhores resultados.'}];
  const stage=level=>stages.filter(item=>item.level<=level).at(-1)||stages[0];
  const topics={home:['Um passo de cada vez','Você é o técnico da turma. Comece conhecendo o elenco e preparando o próximo jogo. As outras áreas ficam em Mais atividades e Futuro do clube.'],squad:['Conheça seu time','Toque em um titular para ver seus atributos. Para trocar um jogador, toque em um reserva. Comece por isso; não precisa dominar todas as táticas agora.'],prepare:['Prepare a partida','Escolha um plano, cumprimente o rival e confirme Estou pronto. Contra outra pessoa, talvez seja necessário esperar a preparação dela.'],championship:['Seu campeonato','Partidas mostra seus confrontos; Classificação mostra a tabela. Um jogo só conta quando termina. A posição não retira ferramentas já liberadas pelo nível.'],evolution:['Evolua aos poucos','Comece por um treino ou missão de hoje. Os requisitos, custos e prazos são confirmados pelo servidor. Mercado e instalações aparecem aos poucos na jornada.'],club:['Cuide do clube','Aqui estão a identidade e as ferramentas do clube. Os atalhos mais avançados são apresentados conforme o nível; sua conta e seu progresso continuam salvos.'],play:['Escolha sua estreia','Campeonato Online vale para a tabela. Simulação amistosa é treino livre: não dá moedas, XP nem pontos.'],rank:['Entenda a classificação','Pontos e resultados mostram seu desempenho. Nível do clube e posição na tabela são coisas diferentes.']};
  let identity=null,level=null;
  function preferences(user){try{return JSON.parse(localStorage.getItem('copaPro:coach3:'+user)||'{}')||{}}catch{return {}}}
  function save(user,prefs){try{localStorage.setItem('copaPro:coach3:'+user,JSON.stringify(prefs))}catch{}}
  async function gates(ctx,main){
    const rules=[['openStadium',6],['openTactics',10],['refreshMarket',3],['openScouting',3]];
    const targets=rules.map(([id,required])=>({button:main.querySelector('#'+id),required})).filter(item=>item.button);
    if(!targets.length||!ctx.client||!ctx.club)return;
    const user=ctx.user(),cid=ctx.club()?.id;
    for(const item of targets){item.button.disabled=true;item.button.title='Conferindo nível do clube';}
    try{
      const result=await ctx.client().from('club_progress').select('level').eq('club_id',cid).maybeSingle();
      if(result.error||!Number.isInteger(result.data?.level))throw new Error('level_unavailable');
      if(!main.isConnected||ctx.user()!==user||ctx.club()?.id!==cid)return;
      for(const {button,required} of targets){
        const locked=result.data.level<required;button.disabled=locked;button.title=locked?`Disponível no nível ${required}`:'Abrir';
        if(locked){const note=document.createElement('span');note.className='journey-gate-note';note.textContent=`Bloqueado · nível ${required}`;button.append(note);
          const card=button.closest('.system-card');const body=card?.querySelector('.system-card-body');if(body){body.hidden=true;body.inert=true;}
        }
      }
    }catch{if(main.isConnected)for(const {button} of targets){button.title='Volte ao início para atualizar seu nível';const note=document.createElement('span');note.className='journey-gate-note';note.textContent='Nível indisponível · volte ao início';button.append(note)}}
  }
  function bind(ctx,active){
    const user=ctx.user();if(identity!==user){identity=user;level=null}
    const main=document.querySelector('.pro-main');if(!main)return;
    gates(ctx,main);
    const menu=main.querySelector('#customizeClub')?.closest('.mode-list');
    if(menu){const details=document.createElement('details');details.className='journey-more';details.innerHTML='<summary>Gestão e outras ferramentas</summary>';menu.after(details);for(const card of [...menu.children])if(!['customizeClub','editSquad','accountSafety','logoutPro'].includes(card.id))details.append(card);}
    const topic=main.querySelector('.prepare-card')?'prepare':main.querySelector('.champ-hero')?'championship':main.querySelector('#trainingForm')?'evolution':topics[active]?active:'club';
    const prefs=preferences(user),[title,text]=topics[topic];
    const help=document.createElement('details');help.className='journey-coach';help.open=!prefs.muted&&!prefs.seen?.[topic];
    help.innerHTML=`<summary>${ctx.icon('whistle')} Chamar Professor Bola</summary><div class="coach-dialog" role="dialog" aria-label="Professor Bola: ajuda desta etapa"><img class="coach-character" src="/professor-bola-v1.png" alt="Professor Bola, seu técnico auxiliar" width="1024" height="1536"><div class="coach-bubble"><button type="button" class="coach-close" data-coach-close aria-label="Fechar ajuda por enquanto">×</button><span class="coach-name">PROFESSOR BOLA</span><h2>${title}</h2><p>${text}</p><div class="journey-coach-actions"><button type="button" data-coach-done>Entendi, vamos jogar!</button><button type="button" data-coach-stop>${prefs.muted?'Retomar dicas automáticas':'Parar tutorial'}</button></div><small>Você pode me chamar de novo pelo botão do treinador.</small></div></div>`;
    main.prepend(help);
    help.querySelector('[data-coach-done]').onclick=()=>{const p=preferences(user);p.seen={...p.seen,[topic]:true};save(user,p);help.open=false};
    help.querySelector('[data-coach-close]').onclick=()=>{help.open=false};
    help.addEventListener?.('keydown',event=>{if(event.key==='Escape'){help.open=false;help.querySelector('summary')?.focus?.();}});
    help.querySelector('[data-coach-stop]').onclick=event=>{const p=preferences(user);p.muted=!p.muted;if(!p.muted)p.seen={};save(user,p);event.currentTarget.textContent=p.muted?'Retomar dicas automáticas':'Parar tutorial';help.open=!p.muted};
  }
  async function mount(ctx){
    const user=ctx.user(),clubId=ctx.club().id,e=ctx.escape;
    ctx.frame('home',`<section class="journey-home" id="journeyHome"><header class="journey-heading"><span>SEU CLUBE COMEÇA COM A TURMA</span><h1>${e(ctx.club().name)}</h1><p id="journeyStage">Conferindo a evolução do clube…</p></header><section class="journey-next"><div><span>PRÓXIMO PASSO</span><h2>Prepare seu próximo jogo</h2><p>Conheça o elenco, escolha seu plano e entre em campo.</p></div><button class="btn btn-gold btn-lg" id="journeyPlay">Preparar meu jogo ›</button></section><div class="journey-basics"><button id="journeySquad"><b>Meu elenco</b><span>Veja titulares e reservas</span></button><button id="journeyTable"><b>Minha tabela</b><span>Acompanhe o campeonato</span></button></div><section class="journey-progress" id="journeyProgress" aria-live="polite">Atualizando nível oficial…</section><details class="journey-more"><summary>Mais atividades</summary><div class="journey-extra"><button id="journeyPractice">Amistoso de treino <small>Sem pontos ou recompensas</small></button><button id="journeyTraining">Treinos e missões <small>Ganhe experiência com tarefas</small></button><button id="journeyIdentity">Meu clube <small>Identidade e ferramentas</small></button></div><div id="missionArea"></div></details><details class="journey-more"><summary>Futuro do clube · o que vem depois?</summary><div id="journeyFuture">Consultando desbloqueios…</div></details></section>`);
    const root=document.getElementById('journeyHome'),get=id=>root.querySelector('#'+id);
    get('journeyPlay').onclick=ctx.matches;get('journeySquad').onclick=ctx.squad;get('journeyTable').onclick=ctx.table;get('journeyPractice').onclick=ctx.practice;get('journeyTraining').onclick=ctx.training;get('journeyIdentity').onclick=ctx.clubHub;
    ctx.missions();
    const valid=()=>root.isConnected&&ctx.user()===user&&ctx.club().id===clubId;
    try{
      const {data,error}=await ctx.client().from('club_progress').select('level,level_xp').eq('club_id',clubId).maybeSingle();if(error)throw error;
      let progress=data;
      if(!progress){const result=await ctx.client().from('clubs').select('level,xp').eq('id',clubId).single();if(result.error)throw result.error;progress={level:result.data.level,level_xp:result.data.xp};}
      if(!valid())return;if(!Number.isInteger(progress.level)||progress.level<1)throw new Error('invalid_level');
      level=progress.level;identity=user;const current=stage(level),next=stages.find(item=>item.level>level);
      get('journeyStage').textContent=`${current.name} · nível ${level}`;
      get('journeyProgress').innerHTML=`<h2>Sua caminhada</h2><p>${current.text}</p><p>${next?`Próxima etapa: <b>${next.name}</b>, no nível ${next.level}.`:'Todas as etapas da apresentação estão disponíveis.'}</p><small>Estas são etapas de aprendizado, não divisões oficiais do campeonato. Subir na tabela não substitui subir de nível.</small>`;
      const features=[{name:'Reforçar o elenco',at:3,action:'market',text:'Conheça mercado e peneira.'},{name:'Administrar instalações',at:6,action:'facilities',text:'Planeje obras e acompanhe custos.'},{name:'Leitura tática avançada',at:10,action:'tactics',text:'Explore o centro tático.'}];
      get('journeyFuture').innerHTML=features.map(feature=>`<article class="journey-unlock"><div><b>${feature.name}</b><p>${feature.text}</p></div><button data-journey-unlock="${feature.action}" ${level<feature.at?'disabled':''}>${level<feature.at?`Bloqueado · nível ${feature.at}`:'Explorar ›'}</button></article>`).join('')+'<p class="journey-planned">Patrocínios, negociação direta e ligas preenchidas com NPCs estão em preparação. Ainda não estão liberados nesta versão.</p>';
      root.querySelectorAll('[data-journey-unlock]').forEach(button=>button.onclick=()=>{if(!button.disabled)ctx[button.dataset.journeyUnlock]()});
    }catch{if(valid()){get('journeyStage').textContent='Seu clube · nível indisponível';get('journeyProgress').innerHTML='<p>Não foi possível conferir os desbloqueios. Seu progresso não foi alterado.</p><button id="journeyRetry">Tentar novamente</button>';get('journeyRetry').onclick=()=>mount(ctx);get('journeyFuture').textContent='Os requisitos aparecerão quando a conexão voltar.'}}
  }
  window.CopaProJourney={stage,bind,mount};
})();
