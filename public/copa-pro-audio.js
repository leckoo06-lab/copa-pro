/* Copa Pró: original procedural arcade theme and synthesized effects. No remote audio. */
(() => {
  const key='copa-pro-audio-v1';
  let preferences={music:true,effects:true,volume:.35};
  try{const saved=JSON.parse(localStorage.getItem(key)||'null');if(saved){preferences.music=saved.music!==false;preferences.effects=saved.effects!==false;if(Number.isFinite(saved.volume))preferences.volume=Math.max(0,Math.min(1,saved.volume));}}catch{}
  let context=null,master=null,musicBus=null,effectsBus=null,enabled=false,timer=null,beat=0,dialog=null,lastClick=-1;
  const notes=[72,0,76,79,76,74,72,0,67,72,74,76,0,74,72,67,69,0,72,76,74,72,69,0,67,71,74,79,76,74,71,0];
  const bass=[48,45,53,43];const voices=new Set();
  const frequency=midi=>440*2**((midi-69)/12);
  function save(){try{localStorage.setItem(key,JSON.stringify(preferences))}catch{}}
  function tone(hz,duration,bus,type='sine',volume=.12,delay=0,endHz=hz){
    if(!enabled||document.hidden||!context||context.state!=='running')return;
    const oscillator=context.createOscillator(),gain=context.createGain(),start=context.currentTime+delay;
    oscillator.type=type;oscillator.frequency.setValueAtTime(hz,start);oscillator.frequency.exponentialRampToValueAtTime(Math.max(1,endHz),start+duration);
    gain.gain.setValueAtTime(0,start);gain.gain.linearRampToValueAtTime(volume,start+.008);gain.gain.exponentialRampToValueAtTime(.0001,start+duration);
    oscillator.connect(gain);gain.connect(bus);voices.add(oscillator);
    oscillator.onended=()=>{voices.delete(oscillator);oscillator.disconnect();gain.disconnect()};oscillator.start(start);oscillator.stop(start+duration+.02);
  }
  function stopVoices(){for(const voice of voices){try{voice.stop()}catch{}}voices.clear()}
  function tick(){
    if(!enabled||document.hidden||!preferences.music)return;
    const note=notes[beat%notes.length];if(note)tone(frequency(note),.19,musicBus,'triangle',.11);
    if(beat%4===0){tone(frequency(bass[Math.floor(beat/8)%4]),.36,musicBus,'sine',.18);tone(110,.11,musicBus,'sine',.12,0,42)}
    if(beat%4===2)tone(180,.045,musicBus,'triangle',.035,0,80);
    beat++;
  }
  function sync(){
    clearInterval(timer);timer=null;
    if(master){master.gain.setValueAtTime(enabled?preferences.volume:0,context.currentTime);musicBus.gain.setValueAtTime(preferences.music?1:0,context.currentTime);effectsBus.gain.setValueAtTime(preferences.effects?1:0,context.currentTime)}
    if(enabled&&!document.hidden&&preferences.music&&context?.state==='running'){timer=setInterval(tick,250)}
    const button=document.getElementById('proSound');if(button){button.textContent=enabled?'♫ Som':'♪ Som';button.setAttribute('aria-label',enabled?'Som ativado: ajustar áudio':'Som desligado: abrir controles')}
    if(dialog){dialog.querySelector('#audioEnable').textContent=enabled?'Desligar áudio':'Ativar áudio';dialog.querySelector('#audioStatus').textContent=enabled?'Áudio ativado neste dispositivo.':'Áudio desligado.'}
  }
  async function activate(){
    try{
      const Audio=window.AudioContext||window.webkitAudioContext;if(!Audio)throw new Error('unsupported');
      if(!context){context=new Audio();master=context.createGain();musicBus=context.createGain();effectsBus=context.createGain();musicBus.connect(master);effectsBus.connect(master);master.connect(context.destination);master.gain.value=0}
      enabled=true;await context.resume();if(context.state!=='running')throw new Error('blocked');sync();play('click');
    }catch{enabled=false;sync();if(dialog)dialog.querySelector('#audioStatus').textContent='Não foi possível ativar o som neste navegador. Tente novamente.'}
  }
  function mute(){enabled=false;stopVoices();sync();context?.suspend().catch(()=>{})}
  function play(effect){
    if(!enabled||!preferences.effects||document.hidden||!context||context.state!=='running')return;
    if(effect==='click'){if(context.currentTime-lastClick<.06)return;lastClick=context.currentTime;tone(640,.045,effectsBus,'sine',.08,0,900)}
    if(effect==='whistle'){tone(2100,.14,effectsBus,'sine',.07);tone(2350,.2,effectsBus,'sine',.06,.18)}
    if(effect==='goal'||effect==='reward'){[72,76,79,84].forEach((note,i)=>tone(frequency(note),.23,effectsBus,'triangle',.16,i*.1));}
  }
  function open(){
    if(dialog?.open)return;
    dialog=document.createElement('dialog');dialog.className='audio-settings';dialog.setAttribute('aria-labelledby','audioTitle');
    dialog.innerHTML=`<h2 id="audioTitle">Som da torcida</h2><p>Trilha original em estilo arcade e efeitos sintetizados.</p><button type="button" id="audioEnable">Ativar áudio</button><label><input type="checkbox" id="audioMusic" ${preferences.music?'checked':''}> Música de fundo</label><label><input type="checkbox" id="audioEffects" ${preferences.effects?'checked':''}> Efeitos de clique, apito, gol e coleta</label><label for="audioVolume">Volume <output id="audioVolumeValue">${Math.round(preferences.volume*100)}%</output></label><input id="audioVolume" type="range" min="0" max="100" value="${Math.round(preferences.volume*100)}"><p id="audioStatus" role="status"></p><p class="audio-note">Pausa ao sair da aba. Preferências salvas apenas neste navegador.</p><button type="button" id="audioClose">Voltar ao jogo</button>`;
    document.body.append(dialog);dialog.showModal();sync();
    dialog.querySelector('#audioEnable').onclick=()=>enabled?mute():activate();
    for(const [id,pref] of [['audioMusic','music'],['audioEffects','effects']])dialog.querySelector('#'+id).onchange=event=>{preferences[pref]=event.target.checked;save();sync()};
    dialog.querySelector('#audioVolume').oninput=event=>{preferences.volume=Number(event.target.value)/100;dialog.querySelector('#audioVolumeValue').textContent=event.target.value+'%';save();sync()};
    dialog.querySelector('#audioClose').onclick=()=>dialog.close();
    dialog.onclose=()=>{dialog.remove();dialog=null;document.getElementById('proSound')?.focus()};
  }
  function bind(){const container=document.querySelector('.pro-res');if(!container||document.getElementById('proSound'))return;const button=document.createElement('button');button.id='proSound';button.type='button';button.className='pro-pill';button.setAttribute('aria-haspopup','dialog');button.onclick=open;container.append(button);sync()}
  document.addEventListener('click',event=>{const button=event.target.closest?.('button');if(button&&!button.disabled&&!button.closest('.audio-settings')&&button.id!=='proSound')play('click')});
  document.addEventListener('visibilitychange',()=>{clearInterval(timer);timer=null;if(document.hidden){stopVoices();context?.suspend().catch(()=>{})}else if(enabled){context?.resume().then(sync).catch(mute)}});
  window.addEventListener('pagehide',mute);
  window.CopaProAudio={bind,play,mute};
})();
