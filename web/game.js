'use strict';

const $ = id => document.getElementById(id);
const modeLabels = {solo:'Solo',party:'Party',weekly:'Wochenaufgabe'};
const maxSeconds = 15;
const key = 'backwards.beta.history.v1';
const preference = 'backwards.beta.save.v1';
function load(key, fallback){try{return JSON.parse(localStorage.getItem(key)) ?? fallback;}catch{return fallback;}}
function store(key,value){try{localStorage.setItem(key,JSON.stringify(value));return true;}catch{return false;}}
let history = load(key,[]);
if(!Array.isArray(history)) history=[];
let saveHistory = load(preference,false) === true;
$('save-history').checked = saveHistory;

const subjects=['Die neugierige Katze','Ein kleiner Roboter','Mein Nachbar','Die müde Eule','Ein tanzender Pinguin','Der letzte Zug','Meine alte Gitarre','Der lila Mond','Ein freundlicher Geist','Die mutige Maus','Ein Papierboot','Das stille Radio','Ein wandernder Fuchs'];
const endings=['hat den Text vergessen.','nahm den langen Heimweg.','flüsterte ein Geheimnis.','aß das Mondlicht.','fand einen goldenen Schlüssel.','verpasste den Bus.','sang um Mitternacht.','trug zwei verschiedene Socken.'];
function challenge(now = new Date()){
  const d=new Date(now);const day=(d.getUTCDay()+6)%7;d.setUTCDate(d.getUTCDate()-day);d.setUTCHours(0,0,0,0);
  const weeks=Math.floor((d.getTime()-345600000)/604800000);
  const index=((weeks%104)+104)%104;
  return {id:d.toISOString().slice(0,10),phrase:subjects[index%13]+' '+endings[Math.floor(index/13)]};
}

let mode='solo',stage=0,player=0,scores=[0,0],turns=[0,0],rating=3,completed=false,week=challenge(),activeTab='play';
let original=null,reversed=null,attempt=null,result=null;
let ctx=null,source=null,playbackURL=null,recorder=null,stream=null,captureContext=null,captureMethod=null,recordStart=0,timer=null,preparing=false,decoding=false,epoch=0;
let message='';
function busy(){return preparing||decoding||recorder!==null;}
function textMessage(text){message=text;$('message').textContent=text;}
function getContext(){const Offline=window.OfflineAudioContext||window.webkitOfflineAudioContext;const Audio=window.AudioContext||window.webkitAudioContext;if(!ctx||ctx.state==='closed'){if(Offline)ctx=new Offline(1,1,44100);else if(Audio)ctx=new Audio();else throw Error('Dieser Browser unterstützt keine Audioverarbeitung.');}return ctx;}
function setAudioSession(type){try{if(navigator.audioSession)navigator.audioSession.type=type;}catch{}}
// Normalize the captured signal once, before reversing, so both versions have the same gain.
function normalizeRecording(buffer){
  let peak=0;for(let ch=0;ch<buffer.numberOfChannels;ch++){const data=buffer.getChannelData(ch);for(const sample of data)peak=Math.max(peak,Math.abs(sample));}
  if(peak<0.0007)throw Error('Die Aufnahme ist kaum hörbar. Prüfe dein Mikrofon und sprich etwas näher hinein.');
  // A single linear gain: no compression, limiting, denoising or spectral changes.
  const gain=Math.min(24,0.90/peak);
  for(let ch=0;ch<buffer.numberOfChannels;ch++){const data=buffer.getChannelData(ch);for(let i=0;i<data.length;i++)data[i]*=gain;}
  return buffer;
}
// PCM WAV through a media element uses the normal media output path, including on iPhone.
function bufferToWav(buffer){
  const channels=buffer.numberOfChannels,frames=buffer.length,size=frames*channels*2;
  const bytes=new ArrayBuffer(44+size),view=new DataView(bytes);
  const label=(offset,name)=>{for(let i=0;i<name.length;i++)view.setUint8(offset+i,name.charCodeAt(i));};
  label(0,'RIFF');view.setUint32(4,36+size,true);label(8,'WAVE');label(12,'fmt ');view.setUint32(16,16,true);view.setUint16(20,1,true);view.setUint16(22,channels,true);view.setUint32(24,buffer.sampleRate,true);view.setUint32(28,buffer.sampleRate*channels*2,true);view.setUint16(32,channels*2,true);view.setUint16(34,16,true);label(36,'data');view.setUint32(40,size,true);
  const data=Array.from({length:channels},(_,i)=>buffer.getChannelData(i));let offset=44;
  for(let frame=0;frame<frames;frame++)for(let ch=0;ch<channels;ch++){const x=Math.max(-1,Math.min(1,data[ch][frame]));view.setInt16(offset,Math.round(x*(x<0?32768:32767)),true);offset+=2;}
  return new Blob([bytes],{type:'audio/wav'});
}
function reverseBuffer(input,context=getContext()){
  const output=context.createBuffer(input.numberOfChannels,input.length,input.sampleRate);
  for(let ch=0;ch<input.numberOfChannels;ch++){const src=input.getChannelData(ch),dst=output.getChannelData(ch);for(let i=0,j=src.length-1;i<src.length;i++,j--)dst[i]=src[j];}
  return output;
}
function stopPlayback(){if(source){const player=source;source=null;player.onended=null;player.onerror=null;player.pause();player.removeAttribute('src');player.load();}if(playbackURL){URL.revokeObjectURL(playbackURL);playbackURL=null;}setAudioSession('auto');}
function releaseStream(){if(stream)stream.getTracks().forEach(track=>track.stop());stream=null;}
async function closeCaptureContext(){const c=captureContext;captureContext=null;if(c&&c.state!=='closed')try{await c.close();}catch{}}
function clearTimer(){if(timer){clearInterval(timer);timer=null;}}
function cancelAudio(){
  epoch++;preparing=false;decoding=false;clearTimer();
  if(recorder){const r=recorder;recorder=null;if(r.cancel)r.cancel();else{r.onstop=null;r.ondataavailable=null;r.onerror=null;if(r.state!=='inactive')try{r.stop();}catch{}}}
  releaseStream();void closeCaptureContext();stopPlayback();
}
function reset(){cancelAudio();original=reversed=attempt=result=null;stage=0;rating=3;completed=false;week=challenge();message='';render();}
function selectMode(newMode){if(busy()||stage!==0)return;mode=newMode;player=0;scores=Array(scores.length).fill(0);turns=Array(scores.length).fill(0);reset();}
function safeError(err){if(err?.name==='NotAllowedError'||err?.name==='PermissionDeniedError')return 'Mikrofonzugriff wurde verweigert. Erlaube den Zugriff in deinen Browsereinstellungen.';if(err?.name==='NotFoundError')return 'Kein Mikrofon gefunden.';return err?.message||'Audio konnte nicht verarbeitet werden. Bitte versuche es erneut.';}
// Finalize either a raw PCM capture or a compatible encoded fallback.
async function finishCapture(token,isAttempt,decode,method){
  if(token!==epoch)return;
  recorder=null;clearTimer();releaseStream();decoding=true;render();
  try{
    await closeCaptureContext();
    if(token!==epoch)return;
    setAudioSession('auto');
    const decoded=await decode();
    if(token!==epoch)return;
    if(decoded.duration<0.45)throw Error('Die Aufnahme ist zu kurz. Sprich mindestens eine halbe Sekunde.');
    if(decoded.duration>maxSeconds+2)throw Error('Die Aufnahme ist zu lang.');
    normalizeRecording(decoded);
    const flipped=reverseBuffer(decoded);
    if(isAttempt){attempt=decoded;result=flipped;stage=2;}else{original=decoded;reversed=flipped;stage=1;}
    captureMethod=method;message='';
  }catch(err){if(token===epoch)message=safeError(err);}
  finally{if(token===epoch){decoding=false;render();}}
}
function startTimer(){
  preparing=false;recordStart=performance.now();render();
  timer=setInterval(()=>{const elapsed=(performance.now()-recordStart)/1000;const t=$('timer');if(t)t.textContent=Math.min(maxSeconds,elapsed).toFixed(1).replace('.',',')+' / 15 s';if(elapsed>=maxSeconds)stopRecord();},100);
}
async function startRecord(){
  if(recorder){stopRecord();return;}
  if(busy()||stage===2)return;
  if(!navigator.mediaDevices?.getUserMedia){textMessage('Für Aufnahmen benötigst du HTTPS und einen aktuellen Browser (Safari, Chrome oder Firefox).');return;}
  stopPlayback();const token=++epoch;const isAttempt=stage===1;preparing=true;message='';render();
  try{
    setAudioSession('play-and-record');
    // Keep the microphone signal as natural as the browser allows.
    const Audio=window.AudioContext||window.webkitAudioContext;
    let resume=null;
    if(Audio&&window.AudioWorkletNode){
      try{captureContext=new Audio();resume=captureContext.resume().catch(()=>{});}catch{captureContext=null;}
    }
    const mic=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false,channelCount:1},video:false});
    if(token!==epoch){mic.getTracks().forEach(t=>t.stop());return;}
    stream=mic;
    if(captureContext?.audioWorklet){
      try{
        const capture=captureContext;
        await resume;await capture.resume();
        await capture.audioWorklet.addModule(new URL('pcm-capture.js?v=3',document.baseURI).href);
        if(token!==epoch)return;
        const input=capture.createMediaStreamSource(mic);
        const node=new AudioWorkletNode(capture,'backwards-pcm',{numberOfInputs:1,numberOfOutputs:1,outputChannelCount:[1],channelCount:1,channelCountMode:'explicit',processorOptions:{seconds:maxSeconds}});
        const mute=capture.createGain();mute.gain.value=0;
        let fallbackTimer=null;
        const clean=()=>{clearTimeout(fallbackTimer);node.port.onmessage=null;node.onprocessorerror=null;try{input.disconnect();node.disconnect();mute.disconnect();node.port.close();}catch{}};
        const fail=()=>{if(token!==epoch)return;clean();cancelAudio();message='Aufnahme fehlgeschlagen. Bitte versuche es erneut.';render();};
        const r={state:'recording',stop(){if(r.state!=='recording')return;r.state='inactive';node.port.postMessage('stop');fallbackTimer=setTimeout(fail,1800);},cancel:clean};
        recorder=r;
        node.port.onmessage=e=>{
          if(token!==epoch||e.data?.type!=='pcm')return;
          r.state='inactive';clean();
          const samples=e.data.samples,rate=capture.sampleRate;
          void finishCapture(token,isAttempt,async()=>{if(!samples.length)throw Error('Die Aufnahme ist leer.');const buffer=getContext().createBuffer(1,samples.length,rate);buffer.copyToChannel(samples,0);return buffer;},'PCM');
        };
        node.onprocessorerror=fail;
        input.connect(node);node.connect(mute);mute.connect(capture.destination);
        startTimer();return;
      }catch(err){
        // Some older browser engines cannot run an AudioWorklet. Fall back to a high bitrate recorder.
        if(token!==epoch)return;
        if(recorder?.cancel)recorder.cancel();recorder=null;
        await closeCaptureContext();
        if(token!==epoch)return;
      }
    }else{await closeCaptureContext();if(token!==epoch)return;}
    if(!window.MediaRecorder)throw Error('Dieser Browser unterstützt keine kompatible Mikrofonaufnahme.');
    const types=['audio/mp4','audio/webm;codecs=opus','audio/ogg;codecs=opus','audio/webm'];
    const type=types.find(t=>MediaRecorder.isTypeSupported?.(t));
    const r=new MediaRecorder(mic,{...(type?{mimeType:type}:{}),audioBitsPerSecond:256000});
    const chunks=[];recorder=r;
    r.ondataavailable=e=>{if(e.data.size)chunks.push(e.data);};
    r.onerror=()=>{if(token!==epoch)return;cancelAudio();message='Aufnahme fehlgeschlagen. Bitte versuche es erneut.';render();};
    r.onstop=()=>{void finishCapture(token,isAttempt,async()=>{const blob=new Blob(chunks,{type:r.mimeType||type||''});if(!blob.size)throw Error('Die Aufnahme ist leer.');return getContext().decodeAudioData(await blob.arrayBuffer());},'MediaRecorder');};
    r.start();startTimer();
  }catch(err){if(token===epoch){cancelAudio();message=safeError(err);render();}}
}
function stopRecord(){if(!recorder||recorder.state==='inactive')return;clearTimer();try{recorder.stop();}catch(err){cancelAudio();message=safeError(err);render();}}
async function playClip(name,slow=false){
  if(busy())return;
  const buffer={original,reversed,attempt,result}[name];if(!buffer)return;
  const token=epoch;stopPlayback();textMessage('');
  let player=null;
  try{
    setAudioSession('playback');playbackURL=URL.createObjectURL(bufferToWav(buffer));
    player=new Audio();player.preload='auto';player.src=playbackURL;player.volume=1;player.defaultPlaybackRate=slow?0.8:1;player.playbackRate=player.defaultPlaybackRate;player.preservesPitch=false;source=player;
    player.onended=()=>{if(source===player){stopPlayback();render();}};
    player.onerror=()=>{if(source===player){stopPlayback();message='Wiedergabe fehlgeschlagen. Bitte versuche es erneut.';render();}};
    // Call play directly from the button gesture (important for mobile Safari).
    await player.play();if(token===epoch&&source===player)render();
  }catch(err){if(!player||source===player){stopPlayback();message='Wiedergabe fehlgeschlagen. Prüfe die Medienlautstärke und versuche es erneut.';render();}}
}
function saveRound(){
  if(stage!==2||completed)return;
  if(saveHistory){
    const row={id:globalThis.crypto?.randomUUID?.()||String(Date.now()),date:new Date().toISOString(),mode,player:mode==='party'?'Person '+(player+1):'Du',rating,challenge:mode==='weekly'?week.id:null};
    const next=[row,...history].slice(0,300);
    if(!store(key,next)){textMessage('Der Verlauf konnte nicht gespeichert werden. Deaktiviere die Speicherung in den Einstellungen oder versuche es erneut.');return;}
    history=next;
  }
  if(mode==='party'){scores[player]+=rating;turns[player]++;}
  completed=true;render();
}
function nextRound(){if(mode==='party'&&completed)player=(player+1)%scores.length;reset();}
function retry(){if(completed||stage!==2)return;stopPlayback();attempt=result=null;stage=1;rating=3;render();}
function recorderPanel(){
  const wave=Array.from({length:43},(_,i)=>'<i style="--h:'+(7+Math.round(Math.abs(Math.sin(i*1.52)*Math.cos(i*.13))*40))+'px;--d:-'+(i%8)*.08+'s"></i>').join('');
  const label=recorder?'Aufnahme stoppen':preparing?'Mikrofon wird geöffnet …':decoding?'Audio wird verarbeitet …':stage===0?'Spruch aufnehmen':'Versuch aufnehmen';
  return '<div class="panel recorder"><div class="wave '+(recorder?'is-recording':'')+'" aria-hidden="true">'+wave+'</div><div class="timer" id="timer">'+(recorder?'0,0 / 15 s':'Maximal 15 Sekunden pro Aufnahme')+'</div><button id="record" class="primary '+(recorder?'recording':'')+'" '+(preparing||decoding?'disabled':'')+'><span aria-hidden="true">'+(recorder?'■':'●')+'</span>'+label+'</button></div>';
}
const playBtn=(label,name,slow=false)=>'<button class="secondary playbtn" data-clip="'+name+'" '+(slow?'data-slow="true"':'')+' '+(busy()?'disabled':'')+'><span aria-hidden="true">▶</span>'+label+'</button>';
function render(){
  document.querySelectorAll('[data-mode]').forEach(b=>{b.setAttribute('aria-pressed',String(b.dataset.mode===mode));b.disabled=busy()||stage!==0;});
  document.querySelectorAll('[data-step]').forEach(b=>{const n=Number(b.dataset.step);b.classList.toggle('current',n===stage);b.classList.toggle('done',n<stage);});
  let info='';
  if(mode==='weekly')info='<div class="panel"><div class="mode-label">Aufgabe der Woche</div><p class="phrase">'+week.phrase+'</p><p class="helper">Lies diesen Satz laut vor.</p></div>';
  if(mode==='party'){
    info='<div class="panel"><div class="row"><strong>Person '+(player+1)+' ist dran</strong><select id="players" aria-label="Anzahl der Spieler" '+(busy()||stage!==0||turns.some(n=>n>0)?'disabled':'')+'>'+[2,3,4,5,6].map(n=>'<option value="'+n+'" '+(scores.length===n?'selected':'')+'>'+n+' Personen</option>').join('')+'</select></div><ul class="scores">'+scores.map((s,i)=>'<li class="'+(i===player?'active':'')+'"><span>Person '+(i+1)+'</span><span>'+s+' Pkt. · '+turns[i]+(turns[i]===1?' Runde':' Runden')+'</span></li>').join('')+'</ul><button class="quiet" id="reset-party" '+(busy()||stage!==0?'disabled':'')+'>Punkte zurücksetzen</button></div>';
  }
  $('mode-info').innerHTML=info;
  let html='';
  if(stage===0){html='<h1>Sag etwas.</h1><p class="intro">Nimm ein Wort oder einen kurzen Satz auf. Jede Sprache ist erlaubt.</p>'+recorderPanel();}
  if(stage===1){html='<h1>Hör genau hin.</h1><p class="intro">Höre deine Aufnahme rückwärts. Versuche anschließend, die Laute genauso nachzusprechen.</p><div class="panel">'+playBtn('Rückwärts anhören','reversed')+playBtn('Langsam anhören (tiefer)','reversed',true)+playBtn('Original testen','original')+'<p class="helper" style="margin-top:10px">Tipp: Stelle bei der Wiedergabe die Medienlautstärke deines Geräts ein.</p></div>'+recorderPanel();}
  if(stage===2){html='<h1>Wie nah bist du dran?</h1><p class="intro">Dein Versuch wurde wieder umgedreht. Vergleiche ihn mit der ursprünglichen Aufnahme.</p><div class="panel">'+playBtn('Original','original')+playBtn('Dein umgedrehter Versuch','result')+playBtn('Dein gesprochener Versuch','attempt')+'</div>';
    if(!completed){html+='<div class="panel"><h2>Wie ähnlich klingt es?</h2><p class="helper">'+(mode==='party'?'Bewertet gemeinsam, wie gut der Versuch gelungen ist.':'Bewerte deinen Versuch selbst.')+'</p><div class="rate" aria-label="Bewertung">'+[1,2,3,4,5].map(n=>'<button data-rating="'+n+'" aria-pressed="'+(rating===n)+'">'+n+'</button>').join('')+'</div><div class="scale"><span>Kaum ähnlich</span><span>Sehr ähnlich</span></div></div><button class="primary" id="finish">Runde abschließen</button><button class="quiet" id="retry">Noch einmal versuchen</button>';}
    else{html+='<div class="panel"><h2>Runde geschafft!</h2><p class="helper">Deine Bewertung: '+rating+' von 5 Punkten.</p></div><button class="primary" id="next">'+(mode==='party'?'Nächste Person':'Neue Runde')+' →</button>';}
  }
  if(source)html+='<button id="stop-play" class="quiet">■ Wiedergabe stoppen</button>';
  $('game').innerHTML=html;
  $('discard').hidden=stage===0&&!busy();
  $('message').textContent=message;
  $('record')?.addEventListener('click',startRecord);$('finish')?.addEventListener('click',saveRound);$('retry')?.addEventListener('click',retry);$('next')?.addEventListener('click',nextRound);
  $('stop-play')?.addEventListener('click',()=>{stopPlayback();render();});
  $('players')?.addEventListener('change',e=>{scores=Array(Number(e.target.value)).fill(0);turns=scores.slice();player=0;render();});
  $('reset-party')?.addEventListener('click',()=>{scores.fill(0);turns.fill(0);player=0;render();});
  document.querySelectorAll('[data-clip]').forEach(b=>b.addEventListener('click',()=>playClip(b.dataset.clip,b.dataset.slow==='true')));
  document.querySelectorAll('[data-rating]').forEach(b=>b.addEventListener('click',()=>{rating=Number(b.dataset.rating);document.querySelectorAll('[data-rating]').forEach(x=>x.setAttribute('aria-pressed',String(Number(x.dataset.rating)===rating)));}));
}
function renderHistory(){
  const list=$('round-list');list.replaceChildren();
  if(!history.length){const p=document.createElement('p');p.className='empty';p.textContent='Noch keine gespeicherten Runden. Aktiviere den Spielverlauf in den Einstellungen.';list.append(p);return;}
  const panel=document.createElement('div');panel.className='panel';
  for(const item of history){
    const row=document.createElement('div');row.className='round';
    const name=document.createElement('div');const title=document.createElement('strong');title.textContent=(modeLabels[item.mode]||'Spiel')+' · '+item.player;
    const date=document.createElement('small');date.textContent=new Date(item.date).toLocaleString('de-DE',{dateStyle:'short',timeStyle:'short'});name.append(title,date);
    const score=document.createElement('span');score.className='score';score.textContent=item.rating+'/5';
    const del=document.createElement('button');del.className='delete';del.textContent='Löschen';del.addEventListener('click',()=>{const next=history.filter(x=>x.id!==item.id);if(store(key,next)){history=next;renderHistory();}else alert('Der Verlauf konnte nicht gelöscht werden.');});
    row.append(name,score,del);panel.append(row);
  }
  list.append(panel);
}
document.querySelectorAll('[data-tab]').forEach(b=>b.addEventListener('click',()=>{
  if(b.dataset.tab!==activeTab){if(busy()){cancelAudio();message='Die Aufnahme wurde abgebrochen.';}stopPlayback();activeTab=b.dataset.tab;document.querySelectorAll('.view').forEach(v=>v.hidden=v.id!==activeTab);document.querySelectorAll('[data-tab]').forEach(t=>t.setAttribute('aria-selected',String(t.dataset.tab===activeTab)));if(activeTab==='history')renderHistory();render();}
}));
document.querySelectorAll('[data-mode]').forEach(b=>b.addEventListener('click',()=>selectMode(b.dataset.mode)));
$('discard').addEventListener('click',()=>{if(confirm('Diese Runde und die Aufnahmen verwerfen?'))reset();});
$('save-history').addEventListener('change',e=>{const next=e.target.checked;if(store(preference,next))saveHistory=next;else{e.target.checked=saveHistory;alert('Die Einstellung konnte nicht gespeichert werden.');}});
$('delete-all').addEventListener('click',()=>{if(confirm('Alle gespeicherten Runden und aktuellen Aufnahmen löschen?')){reset();if(store(key,[])){history=[];renderHistory();}else alert('Der Spielverlauf konnte nicht gelöscht werden.');}});
document.addEventListener('visibilitychange',()=>{if(document.hidden){if(busy()){cancelAudio();message='Die Aufnahme wurde unterbrochen.';}stopPlayback();render();}});
window.addEventListener('pagehide',()=>{cancelAudio();original=reversed=attempt=result=null;stage=0;completed=false;});
window.addEventListener('pageshow',e=>{if(e.persisted)reset();});
render();
