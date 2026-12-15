(function(){
'use strict';
const PERIOD=30*60*1000;
const amount=n=>Number.isFinite(Number(n))&&n!==null?Number(n).toLocaleString('pt-BR'):'—';
function energyState(p,now=Date.now()){
  if(!p||!Number.isInteger(p.energy)||!Number.isInteger(p.energy_max)||p.energy_max<=0)return null;
  const stored=Math.max(0,Math.min(p.energy_max,p.energy)),last=Date.parse(p.last_energy);
  const elapsed=Number.isFinite(last)?Math.max(0,now-last):0;
  const current=Math.min(p.energy_max,stored+Math.floor(elapsed/PERIOD));
  return {stored,current,max:p.energy_max,nextMs:current===p.energy_max?0:Number.isFinite(last)?PERIOD-elapsed%PERIOD:null,estimated:current!==stored};
}
const duration=ms=>ms===null?'Horário indisponível':`${Math.floor(ms/60000)}min ${String(Math.floor(ms/1000)%60).padStart(2,'0')}s`;
const reasons={match_reward:'Prêmio de partida',home_match_income:'Bilheteria',daily_mission:'Missão diária',collection_milestone:'Marco da coleção',market_signing:'Contratação no mercado',scouting_choice:'Contratação na peneira',training_start:'Treino de atleta',facility_upgrade:'Obra de instalação',facility_upgrade_start:'Obra de instalação',facility_upgrade_cancel:'Reembolso de obra',stadium_match:'Receita de estádio'};
window.CopaProResourceRules={energyState,amount};
window.CopaProResources=function(ctx){
  let generation=0,timer=null;
  const e=ctx.escape;
  const identity=()=>({user:ctx.user(),club:ctx.club()?.id});
  const valid=id=>id.user&&id.club&&!String(id.club).startsWith('local');
  const same=id=>id.user===ctx.user()&&id.club===ctx.club()?.id;
  const stop=()=>{generation++;if(timer)clearInterval(timer);timer=null;};
  const active=(n,id)=>n===generation&&same(id);
  async function resources(id){
    if(!valid(id))throw Error('offline');
    const [wallet,profile]=await Promise.all([
      ctx.client().from('club_wallets').select('club_id,coins,updated_at').eq('club_id',id.club).maybeSingle(),
      ctx.client().from('profiles').select('id,coins,energy,energy_max,last_energy').eq('id',id.user).maybeSingle()
    ]);
    if(wallet.error||profile.error||!wallet.data||!profile.data||!Number.isInteger(wallet.data.coins)||wallet.data.coins<0)throw Error('resources_unavailable');
    return {wallet:wallet.data,profile:profile.data};
  }
  function updateTop(data){
    const money=document.getElementById('proGolionsValue'),energy=document.getElementById('proEnergyValue');
    if(money)money.textContent=amount(data.wallet.coins)+' GL';
    const state=energyState(data.profile);if(energy)energy.textContent=state?`${state.current}/${state.max}`:'—';
  }
  function bind(){
    stop();const n=generation,id=identity();
    document.getElementById('proEnergy')?.addEventListener('click',energy);
    document.getElementById('proGolions')?.addEventListener('click',finances);
    resources(id).then(data=>{if(active(n,id))updateTop(data)}).catch(()=>{});
  }
  const heading=(title,subtitle)=>`<div class="system-head"><button class="system-action secondary" id="resourceBack">‹ Voltar ao clube</button><div><h1>${title}</h1><p>${subtitle}</p></div></div>`;
  function frame(title,subtitle,body){ctx.frame('club',`<section class="system-screen resource-screen">${heading(title,subtitle)}${body}</section>`);document.getElementById('resourceBack').onclick=ctx.back;}
  function failure(title,retry){frame(title,'Nenhum recurso foi gasto.',`<div class="system-note danger" role="alert">Não foi possível consultar os dados oficiais. Seu saldo não foi substituído por zero.</div><button class="system-action" id="resourceRetry">Tentar novamente</button>`);document.getElementById('resourceRetry').onclick=retry;}
  async function energy(){
    ctx.before?.();
    frame('Energia','Planeje as próximas atividades do seu clube.','<div class="system-loading" role="status">Consultando sua energia…</div>');
    const n=generation,id=identity();
    try{
      const data=await resources(id);if(!active(n,id))return;
      if(!energyState(data.profile))throw Error('invalid_energy');
      frame('Energia','Seu fôlego para as missões de duração.',`<div class="resource-hero"><span>ENERGIA DO PERFIL</span><strong id="energyTotal"></strong><p id="energyNext" role="status"></p><progress id="energyProgress" aria-label="Energia disponível"></progress></div><div class="system-grid two"><article class="system-card"><div class="system-card-body"><h2>Como recupera?</h2><p>1 ponto a cada 30 minutos, até o seu limite. A previsão usa o último registro do servidor; o consumo é validado ao iniciar uma missão.</p><p>Essa energia é diferente da energia individual dos atletas.</p></div></article><article class="system-card"><div class="system-card-body"><h2>Onde é usada?</h2><p>Treino leve: 1 · Amistoso de missão: 1 · Peneira de missão: 2 · Excursão: 3.</p><p>Não é uma cobrança por partida do Campeonato Online.</p><button class="system-action" id="energyMissions">Ver missões de duração</button></div></article></div><div class="system-note">Compra de energia com Gólions ainda não está disponível. Nenhum valor será cobrado aqui.</div>`);
      updateTop(data);document.getElementById('energyMissions').onclick=ctx.missions;
      const tick=()=>{const s=energyState(data.profile),total=document.getElementById('energyTotal');if(!total)return;total.textContent=`${s.current} / ${s.max}`;document.getElementById('energyNext').textContent=s.current===s.max?'Energia completa':`Próximo ponto em ${duration(s.nextMs)} · previsão`;const bar=document.getElementById('energyProgress');bar.max=s.max;bar.value=s.current;updateTop(data);};
      tick();timer=setInterval(tick,1000);
    }catch{if(active(n,id))failure('Energia',energy);}
  }
  async function finances(){
    ctx.before?.();
    frame('Finanças do clube','Gólions · a moeda do seu clube.','<div class="system-loading" role="status">Consultando carteira e extrato…</div>');
    const n=generation,id=identity();
    try{
      const data=await resources(id);
      const ledger=await ctx.client().from('wallet_ledger').select('id,reason,coins_delta,balance_coins,created_at').eq('club_id',id.club).order('created_at',{ascending:false}).order('id',{ascending:false}).limit(20);
      if(!active(n,id))return;
      const entries=ledger.error?'<p role="alert">O saldo foi consultado, mas o extrato está indisponível. Tente atualizar.</p>':(ledger.data||[]).map(row=>{
        const date=new Date(row.created_at),label=Number.isNaN(date.getTime())?'Data indisponível':date.toLocaleString('pt-BR');
        return `<li class="resource-entry"><div><b>${e(reasons[row.reason]||'Movimentação do clube')}</b><small>${e(label)} · saldo após: ${amount(row.balance_coins)} GL</small></div><strong class="${row.coins_delta<0?'resource-debit':'resource-credit'}">${row.coins_delta>0?'+':''}${amount(row.coins_delta)} GL</strong></li>`;
      }).join('')||'<li class="system-empty">Nenhuma movimentação registrada. O saldo inicial pode não ter um lançamento no extrato.</li>';
      frame('Finanças do clube','Gólions · a moeda do seu clube.',`<div class="resource-hero resource-gold"><span>SALDO DISPONÍVEL</span><strong>${amount(data.wallet.coins)} <small>GL</small></strong><p>Gólions da carteira oficial, usados no mercado e nas instalações.</p></div><div class="resource-actions"><button class="system-action" id="financeMissions">Ganhar com missões diárias</button><button class="system-action" id="financeGames">Jogar o campeonato</button><button class="system-action secondary" id="financeStadium">Ver estádio e bilheteria</button></div><article class="system-card"><div class="system-card-body"><h2>Últimas movimentações</h2><p>Até 20 registros recentes. Não é um resumo de todo o histórico.</p><ul class="resource-ledger">${entries}</ul><button class="system-action secondary" id="financeRefresh">Atualizar carteira e extrato</button></div></article><details class="resource-legacy"><summary>Saldo anterior das missões: ${amount(data.profile.coins)} créditos</summary><p>Esse saldo pertence ao sistema anterior de missões de duração. Ele está preservado, mas não compõe os Gólions disponíveis no mercado. Nenhuma conversão foi feita. Bônus de demonstração salvos neste aparelho também não entram na carteira oficial.</p></details><div class="system-note">Negociação direta, itens e patrocinadores ainda não estão disponíveis. Não há compra de Gólions com dinheiro real nesta tela.</div>`);
      updateTop(data);document.getElementById('financeMissions').onclick=ctx.progression;document.getElementById('financeGames').onclick=ctx.championship;document.getElementById('financeStadium').onclick=ctx.facilities;document.getElementById('financeRefresh').onclick=finances;
    }catch{if(active(n,id))failure('Finanças do clube',finances);}
  }
  return {bind,stop,energy,finances};
};
})();
