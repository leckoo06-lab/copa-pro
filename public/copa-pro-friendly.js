/* Local practice only: no wallet, ranking or database writes. */
(() => {
  const plans={attack:{name:'Atacar',hint:'Mais finalizações, mas deixa espaços para o rival.',chance:.62,risk:.48},balance:{name:'Equilibrar',hint:'Distribui o risco entre criação e proteção.',chance:.47,risk:.36},defend:{name:'Defender',hint:'Reduz as chances dos dois times e busca o contra-ataque.',chance:.32,risk:.23}};
  function create(power=64,random=Math.random){
    const state={minute:0,plan:'balance',goals:[0,0],shots:[0,0],onTarget:[0,0],events:[],finished:false};
    return {state,setPlan(plan){if(!state.finished&&plans[plan]){state.plan=plan;return true}return false},step(){
      if(state.finished)return [];
      state.minute=Math.min(90,state.minute+3);const events=[],plan=plans[state.plan];
      const strength=Math.max(-.1,Math.min(.1,(power-61)/150));
      [plan.chance+strength,plan.risk-strength].forEach((chance,side)=>{
        if(random()>=chance)return;
        state.shots[side]++;let kind='fora';
        if(random()<.45){state.onTarget[side]++;kind='defesa';if(random()<.3){state.goals[side]++;kind='gol'}}
        events.push({minute:state.minute,side,kind});
      });
      state.events.push(...events);state.finished=state.minute===90;return events;
    }};
  }
  let dispose=()=>{};
  function mount(ctx){
    dispose();const esc=ctx.escape,engine=create(ctx.power),state=engine.state;
    ctx.frame('play',`<section class="friendly-studio" id="friendlyStudio"><div class="screen-title"><div><h1>Transmissão amistosa</h1><p>Laboratório do técnico · simulação local, sem Gólions, XP ou ranking.</p></div><button class="btn btn-white" id="friendlyExit">Voltar</button></div><div class="friendly-board"><span id="friendlyPhase">PRÉ-JOGO</span><strong id="friendlyClock">00:00</strong><div class="scoreboard"><div class="score-side">${ctx.badge(ctx.club)}<b>${esc(ctx.club.name)}</b></div><div class="score-num" id="friendlyScore">0 × 0</div><div class="score-side">${ctx.badge({name:'Estrela do Vale',short_name:'EDV',primary_color:'#e4473c',secondary_color:'#111827'})}<b>Estrela do Vale</b></div></div></div><div class="friendly-toolbar"><button class="btn btn-gold" id="friendlyToggle">Iniciar partida</button><label>Velocidade <select id="friendlySpeed"><option value="1">1×</option><option value="2">2×</option><option value="4">4×</option></select></label><button class="btn btn-white" id="friendlyRestart">Reiniciar</button></div><div id="friendlyPitch">${ctx.pitch()}</div><p class="friendly-note">Campo ilustrativo. Os números abaixo são calculados pelos lances desta simulação.</p><div class="friendly-dashboard"><section class="friendly-panel"><h2>Prancheta à beira do campo</h2><p>Troque a ordem antes ou durante o jogo. Ela vale para os próximos lances.</p><div class="friendly-plans">${Object.entries(plans).map(([key,plan])=>`<button class="friendly-plan" data-friendly-plan="${key}" aria-pressed="${key==='balance'}"><b>${plan.name}</b><span>${plan.hint}</span></button>`).join('')}</div><p id="friendlyPlanHint" role="status">${plans.balance.hint}</p></section><section class="friendly-panel"><h2>Raio-X da partida</h2><table class="friendly-stats"><thead><tr><th>Você</th><th scope="col">Indicador</th><th>Rival</th></tr></thead><tbody><tr><td id="friendlyShotsUs">0</td><th scope="row">Finalizações</th><td id="friendlyShotsThem">0</td></tr><tr><td id="friendlyTargetUs">0</td><th scope="row">No alvo</th><td id="friendlyTargetThem">0</td></tr><tr><td>${esc(String(ctx.power))}</td><th scope="row">Força inicial</th><td>61</td></tr></tbody></table><p id="friendlySummary">Prepare seu plano e inicie a partida.</p></section></div><section class="friendly-panel"><div class="friendly-log-head"><h2>Central de lances</h2><label><input type="checkbox" id="friendlyGoalsOnly"> Só gols</label></div><div id="friendlyLog" class="friendly-log"></div></section></section>`);
    const root=document.getElementById('friendlyStudio'),get=id=>root.querySelector('#'+id);
    let running=false,started=false,timer=null,disposed=false;
    const messages={fora:'finalizou para fora.',defesa:'finalizou e o goleiro defendeu.',gol:'marcou um gol!'};
    function draw(){
      get('friendlyClock').textContent=String(state.minute).padStart(2,'0')+':00';
      get('friendlyScore').textContent=state.goals.join(' × ');
      get('friendlyPhase').textContent=state.finished?'FIM DE JOGO':state.minute===45&&!running?'INTERVALO':running?'EM JOGO':started?'PAUSADO':'PRÉ-JOGO';
      get('friendlyToggle').textContent=state.finished?'Partida encerrada':running?'Pausar':started?'Continuar':'Iniciar partida';
      get('friendlyToggle').disabled=state.finished;
      get('friendlyPitch').classList.toggle('friendly-paused',!running);
      for(const [field,values] of [['Shots',state.shots],['Target',state.onTarget]])['Us','Them'].forEach((side,i)=>get('friendly'+field+side).textContent=values[i]);
      root.querySelectorAll('[data-friendly-plan]').forEach(button=>{button.setAttribute('aria-pressed',String(button.dataset.friendlyPlan===state.plan));button.disabled=state.finished});
      get('friendlyPlanHint').textContent=plans[state.plan].hint;
      get('friendlySummary').textContent=state.finished?`Fim: ${state.goals[0]>state.goals[1]?'vitória':state.goals[0]<state.goals[1]?'derrota':'empate'}. Experimente outro plano. Nenhum saldo ou classificação foi alterado.`:state.minute===45&&!running?'Intervalo: revise sua ordem e clique em Continuar.':`Plano atual: ${plans[state.plan].name}. Mudanças afetam chances, não garantem gols.`;
      const events=state.events.filter(event=>!get('friendlyGoalsOnly').checked||event.kind==='gol');
      get('friendlyLog').innerHTML=events.length?events.slice().reverse().map(event=>`<p class="${event.kind==='gol'?'friendly-goal':''}"><b>${event.minute}′</b> ${event.side?'Estrela do Vale':esc(ctx.club.name)} ${messages[event.kind]}</p>`).join(''):'<p>Nenhum lance neste filtro ainda.</p>';
    }
    function schedule(){clearTimeout(timer);if(running&&!disposed)timer=setTimeout(()=>{if(!root.isConnected){dispose();return}const events=engine.step();if(events.some(event=>event.kind==='gol'))window.CopaProAudio?.play('goal');if(state.finished||state.minute===45){running=false;window.CopaProAudio?.play('whistle');}draw();schedule()},1800/Number(get('friendlySpeed').value));}
    dispose=()=>{disposed=true;running=false;clearTimeout(timer)};
    get('friendlyToggle').onclick=()=>{if(state.finished||disposed)return;if(!started)window.CopaProAudio?.play('whistle');started=true;running=!running;draw();schedule()};
    get('friendlySpeed').onchange=schedule;
    get('friendlyGoalsOnly').onchange=draw;
    get('friendlyExit').onclick=()=>{dispose();ctx.back()};
    get('friendlyRestart').onclick=()=>{if(!started||state.finished||confirm('Reiniciar este amistoso de simulação?'))mount(ctx)};
    root.querySelectorAll('[data-friendly-plan]').forEach(button=>button.onclick=()=>{engine.setPlan(button.dataset.friendlyPlan);draw()});
    draw();
  }
  window.CopaProFriendly={create,mount,stop:()=>dispose()};
})();
