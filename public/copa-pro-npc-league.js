/* Isolated, opt-in pilot. Never substitutes or mutates the legacy championship. */
(() => {
  async function mount(ctx){
    const user=ctx.user(),club=ctx.club();
    ctx.frame('play','<section class="npc-pilot" id="npcPilot"><p>Conferindo liga piloto…</p></section>');
    const root=document.getElementById('npcPilot');
    const valid=()=>root.isConnected&&ctx.user()===user&&ctx.club()===club;
    const e=ctx.escape;let state,selected=null,busy=false,tab='matches';
    const rpc=async(name,args)=>{const {data,error}=await ctx.client().rpc(name,args);if(error)throw error;return data};
    const names=slot=>state.table.find(row=>row.slot===slot)?.display_name||'Clube';
    const date=value=>new Date(value).toLocaleString('pt-BR');
    const status=m=>m.status==='completed'?'Encerrado':m.status==='halftime'?(m.my_half_sent?'Aguardando rival no intervalo':'Intervalo · decidir'):m.my_first_sent?'Aguardando rival':'Preparar jogo';
    function shell(body){
      root.innerHTML=`<button data-back>‹ Voltar aos jogos</button><h1>Liga piloto com NPCs</h1><p>Teste separado do campeonato atual. Não paga Gólions nem XP.</p>${body}<p role="status" data-message></p>`;
      root.querySelector('[data-back]').onclick=ctx.back;
    }
    function render(){
      if(!valid())return;
      if(!state.enabled){shell('<p>Esta conta ainda não está liberada para o piloto. Seu campeonato atual continua disponível.</p>');return}
      if(!state.joined){shell('<h2>Sua turma entra em campo</h2><p>Uma tabela de 10 clubes, completada por NPCs. Pessoas novas ocupam vagas seguras, sem trocar rivais de jogos já preparados.</p><button data-join>Participar do teste</button>');root.querySelector('[data-join]').onclick=()=>act('join_my_npc_league');return}
      const match=state.matches.find(m=>m.id===selected);
      let body='<button data-refresh>Atualizar jogos e tabela</button><p class="npc-note">Os jogos vencidos dos NPCs avançam ao atualizar. Contra uma pessoa, aguarde a decisão dela; após 24 horas no intervalo, o plano pendente vira Equilibrado.</p>';
      if(match){
        const phase=match.status==='halftime'?2:1,sent=phase===2?match.my_half_sent:match.my_first_sent;
        const due=Date.parse(match.scheduled_at)<=Date.parse(state.server_time);
        body+=`<button data-list>‹ Meus confrontos</button><h2>${e(names(match.home_slot))} × ${e(names(match.away_slot))}</h2><p>Rodada ${match.round_no} · ${e(status(match))}</p><strong class="npc-score">${match.home_goals??0} × ${match.away_goals??0}</strong>`;
        const events=(match.events||[]).flat();
        body+=events.length?`<ul>${events.map(event=>`<li>${event.minute}′ · Gol de ${e(names(event.slot))}</li>`).join('')}</ul>`:'<p>Nenhum gol registrado.</p>';
        if(match.status!=='completed'&&!sent&&due)body+=`<form data-decision><label>Plano para o ${phase===1?'primeiro':'segundo'} tempo<select name="tactic"><option value="balance">Equilibrado</option><option value="attack">Ofensivo</option><option value="defend">Defensivo</option></select></label><p>A escolha fica travada após confirmar. O piloto considera a força dos 11 titulares e o confronto de planos.</p><button type="submit">${phase===1?'Estou pronto':'Enviar decisão do intervalo'}</button></form>`;
        else if(!due)body+=`<p>Disponível a partir de ${e(date(match.scheduled_at))}. Atualize após esse horário.</p>`;
        else if(sent&&match.status!=='completed')body+='<p>Sua decisão foi enviada. Atualize para conferir a resposta do rival.</p>';
      }else{
        body+=`<div class="npc-tabs"><button data-tab="matches" aria-pressed="${tab==='matches'}">Partidas</button><button data-tab="table" aria-pressed="${tab==='table'}">Classificação</button></div>`;
        if(tab==='table')body+=`<div class="npc-table"><table><caption>Tabela da liga piloto · apenas jogos encerrados</caption><thead><tr><th>Clube</th><th>J</th><th>SG</th><th>Pts</th></tr></thead><tbody>${state.table.map((row,i)=>`<tr ${row.slot===state.my_slot?'class="npc-mine"':''}><th scope="row">${i+1}. ${e(row.display_name)} <small>${row.kind==='npc'?'NPC':'Pessoa'}</small></th><td>${row.played}</td><td>${row.goal_difference}</td><td>${row.points}</td></tr>`).join('')}</tbody></table></div>`;
        else body+=state.matches.map(m=>`<button class="npc-fixture" data-match="${e(m.id)}"><b>Rodada ${m.round_no} · ${e(names(m.home_slot===state.my_slot?m.away_slot:m.home_slot))}</b><span>${e(date(m.scheduled_at))} · ${e(status(m))}${m.status==='completed'?` · ${m.home_goals} × ${m.away_goals}`:''}</span></button>`).join('');
      }
      shell(body);
      root.querySelector('[data-refresh]').onclick=()=>act('refresh_my_npc_league');
      root.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>{tab=b.dataset.tab;render()});
      root.querySelectorAll('[data-match]').forEach(b=>b.onclick=()=>{selected=b.dataset.match;render()});
      const back=root.querySelector('[data-list]');if(back)back.onclick=()=>{selected=null;render()};
      const form=root.querySelector('[data-decision]');if(form)form.onsubmit=event=>{event.preventDefault();act('submit_npc_league_decision',{p_match_id:match.id,p_phase:match.status==='halftime'?2:1,p_tactic:form.elements.tactic.value})};
    }
    function failure(error){
      if(!valid())return;
      const message=String(error?.message||'');
      const text=/pilot_disabled/.test(message)?'O piloto foi desativado para esta conta.':/starters/.test(message)?'Confira se o elenco tem exatamente 11 titulares.':/decision_locked/.test(message)?'Essa decisão já está confirmada. Atualize para conferir.':'Não foi possível concluir. Atualize para conferir o estado antes de tentar novamente.';
      root.querySelector('[data-message]').textContent=text;
    }
    async function read(){state=await rpc('get_my_npc_league');render()}
    async function act(name,args){
      if(busy||!valid())return;busy=true;root.querySelectorAll('button,select').forEach(b=>b.disabled=true);
      try{await rpc(name,args);if(valid())await read()}catch(error){failure(error)}finally{busy=false;if(valid())root.querySelectorAll('button,select').forEach(b=>b.disabled=false)}
    }
    try{await read()}catch(error){if(valid()){shell('<p>A liga piloto ainda não está disponível ou a conexão falhou.</p><button data-retry>Tentar novamente</button>');root.querySelector('[data-retry]').onclick=()=>mount(ctx)}}
  }
  window.CopaProNpcLeague={mount};
})();
