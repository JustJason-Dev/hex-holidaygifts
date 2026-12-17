'use strict';
const $=id=>document.getElementById(id);
const arr=v=>Array.isArray(v)?v:[];
const state={data:null,tab:'manual',manual:new Map(),draft:new Map(),selected:new Set(),mode:'all',preset:0,page:0,busy:false,timer:null};
const make=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!==undefined)e.textContent=text;return e};
const call=async(name,payload={})=>{
  try{const r=await fetch('https://'+GetParentResourceName()+'/'+name,{method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(payload)});return await r.json()}
  catch{return {ok:false}}
};
const status=(text='',error=false)=>{$('status').textContent=text;$('status').classList.toggle('error',error)};
const snow=()=>{const f=document.createDocumentFragment();for(let i=0;i<32;i++){const s=make('span','flake',i%3===0?'❅':'❄');s.style.left=(i*37%100)+'%';s.style.fontSize=(10+i*7%15)+'px';s.style.setProperty('--duration',(10+i%11)+'s');s.style.setProperty('--delay',(-i*1.7)+'s');s.style.setProperty('--drift',((i%2?1:-1)*(30+i%6*12))+'px');s.style.setProperty('--opacity',(.18+i%5*.08));f.append(s)}$('snow').replaceChildren(f)};
const map=()=>state.tab==='manual'?state.manual:state.draft;
const itemInfo=name=>state.data.items.find(i=>i.name===name);
function startBusy(){state.busy=true;renderActions();clearTimeout(state.timer);state.timer=setTimeout(()=>{state.busy=false;status('No server response. Reopen the menu if needed.',true);renderActions()},8000)}
function stopBusy(){clearTimeout(state.timer);state.busy=false;renderActions()}
function hideReview(){$('review').hidden=true}
function changed(){hideReview();renderPackage();renderActions()}
function itemText(item){const d=make('div','item-text');d.append(make('div','item-name',item.label||item.name),make('div','item-key',item.name));return d}
function renderCatalog(){
  const q=$('search').value.trim().toLowerCase(), records=state.data.items.filter(i=>(i.label+' '+i.name).toLowerCase().includes(q)), limit=45;
  state.page=Math.max(0,Math.min(state.page,Math.max(0,Math.ceil(records.length/limit)-1)));
  $('catalogMeta').textContent=records.length+' matching items';
  $('page').textContent=(state.page+1)+' / '+Math.max(1,Math.ceil(records.length/limit));
  $('prev').disabled=state.page===0;$('next').disabled=(state.page+1)*limit>=records.length;
  const frag=document.createDocumentFragment();
  for(const item of records.slice(state.page*limit,(state.page+1)*limit)){
    const row=make('div','row');const btn=make('button','', '+ Add');
    btn.onclick=()=>{let m=map();const count=m.get(item.name)||0;if(count>=state.data.maxCount)return status('Quantity limit reached.',true);if(!count&&m.size>=state.data.maxSlots)return status('No additional gift slots available.',true);m.set(item.name,count+1);changed()};row.append(itemText(item),btn);frag.append(row)
  }
  if(!records.length)frag.append(make('div','empty','No matching items.'));
  $('catalog').replaceChildren(frag);$('catalog').scrollTop=0;
}
function capacity(){
  let slots=0,weight=0,unknown=false;
  for(const [name,count] of map()){const item=itemInfo(name);if(!item){unknown=true;continue}slots+=item.stack?1:count;weight+=item.weight*count}
  return {slots,weight,valid:!unknown&&slots<=state.data.maxSlots&&weight<=state.data.maxWeight&&map().size>0,unknown};
}
function renderPackage(){
  const frag=document.createDocumentFragment();
  for(const [name,count] of map()){
    const item=itemInfo(name)||{name,label:'Unavailable item'};
    const row=make('div','row');const num=make('input','qty');num.type='number';num.min='1';num.max=state.data.maxCount;num.value=count;num.setAttribute('aria-label','Quantity of '+name);
    num.onchange=()=>{let v=Number(num.value);if(!Number.isInteger(v)||v<1||v>state.data.maxCount){num.value=count;return status('Enter a whole quantity within the limit.',true)}map().set(name,v);changed()};
    const del=make('button','secondary','×');del.setAttribute('aria-label','Remove '+name);del.onclick=()=>{map().delete(name);changed()};row.append(itemText(item),num,del);frag.append(row);
  }
  if(!map().size)frag.append(make('div','empty','Add items from the inventory list.'));
  $('package').replaceChildren(frag);
  const c=capacity();$('capacity').textContent=c.slots+'/'+state.data.maxSlots+' slots • '+(c.weight/1000).toFixed(2)+'/'+(state.data.maxWeight/1000)+' kg'+(c.unknown?' • Remove unavailable items':'');
}
function renderPlayers(){
  const q=$('playerSearch').value.toLowerCase(),frag=document.createDocumentFragment();
  for(const p of state.data.players.filter(p=>(p.name+' '+p.id).toLowerCase().includes(q))){
    const row=make('label','row player');const check=make('input');check.type='checkbox';check.checked=state.selected.has(p.id);check.onchange=()=>{check.checked?state.selected.add(p.id):state.selected.delete(p.id);hideReview();renderRecipients();renderActions()};
    const label=make('span','item-text');label.append(make('div','item-name',p.name),make('small','', '#'+p.id+(p.busy?' • Has a gift':'')));row.append(check,label);frag.append(row)
  }
  if(!frag.childNodes.length)frag.append(make('div','empty','No matching players.'));
  $('players').replaceChildren(frag)
}
function renderRecipients(){
  $('everyone').classList.toggle('active',state.mode==='all');$('selected').classList.toggle('active',state.mode==='selected');$('playerControls').hidden=state.mode!=='selected';
  $('recipientSummary').textContent=(state.mode==='all'?state.data.players.length+' online at last refresh':state.selected.size+' selected')+' • Players with existing gifts are skipped.';
}
function loadPreset(i){
  $("deletePreset").dataset.confirm="";$("deletePreset").textContent="Delete selected preset";state.preset=i;const p=state.data.presets[i];state.draft=new Map();
  if(p)for(const item of arr(p.items)){state.draft.set(item.name,(state.draft.get(item.name)||0)+item.count)}
  $('presetName').value=p?p.name:'Gift '+(i+1);$('weight').value=p?p.weight:10;renderPresetOptions();changed()
}
function renderPresetOptions(){
  const opts=state.data.presets.map((p,i)=>{const o=make('option','',(i+1)+'. '+p.name);o.value=i;return o});
  if(state.preset===state.data.presets.length){const o=make('option','','New preset');o.value=state.preset;opts.push(o)}
  $('preset').replaceChildren(...opts);$('preset').value=state.preset;$('addPreset').disabled=state.data.presets.length>=state.data.maxPresets
}
function renderActions(){
  if(!state.data)return;
  $("autoToggle").textContent=state.data.automatic?"Disable automatic gifts":"Enable automatic gifts"; $("autoToggle").disabled=state.busy; $("testAll").disabled=state.busy; $("testAll").textContent=`Test All ${state.data.presets.length} Presets`; $("saveFrequency").disabled=state.busy; $("deletePreset").disabled=state.busy||state.data.presets.length<=1||state.preset>=state.data.presets.length; $("addPreset").disabled=state.busy||state.data.presets.length>=state.data.maxPresets; $("preset").disabled=state.busy;
  $('submit').textContent=state.tab==='manual'?'Review & send gift':'Save automatic gift';
  $('submit').disabled=state.busy||!capacity().valid||(state.tab==='manual'&&state.mode==='selected'&&!state.selected.size);
  $('refresh').disabled=state.busy;$('confirm').disabled=state.busy
}
function tab(t){
  state.tab=t;hideReview();status();$('manualTab').classList.toggle('active',t==='manual');$('autoTab').classList.toggle('active',t==='auto');$('recipientControls').hidden=t!=='manual';$('presetControls').hidden=t!=='auto';renderPackage();renderRecipients();renderActions();
}
function rows(){return [...map()].map(([name,count])=>({name,count}))}
$('close').onclick=()=>{closeUI();call('close')};
function closeUI(){clearTimeout(state.timer);state.busy=false;$('app').hidden=true;$('app').style.display='none';$('snow').replaceChildren();state.data=null}
document.addEventListener('keydown',e=>{if($('app').hidden)return;if(e.key==='Escape'||(e.key==='Backspace'&&!['INPUT','TEXTAREA','SELECT'].includes(document.activeElement.tagName))){e.preventDefault();$('close').click()}});
$('manualTab').onclick=()=>!state.busy&&tab('manual');$('autoTab').onclick=()=>!state.busy&&tab('auto');
$('search').oninput=()=>{state.page=0;renderCatalog()};$('prev').onclick=()=>{state.page--;renderCatalog()};$('next').onclick=()=>{state.page++;renderCatalog()};
$('clearPackage').onclick=()=>{map().clear();changed()};$('everyone').onclick=()=>{state.mode='all';hideReview();renderRecipients();renderActions()};$('selected').onclick=()=>{state.mode='selected';hideReview();renderRecipients();renderActions()};
$('playerSearch').oninput=renderPlayers;$('preset').onchange=()=>loadPreset(Number($('preset').value));$('addPreset').onclick=()=>loadPreset(state.data.presets.length);
$('refresh').onclick=async()=>{startBusy();if(!(await call('refresh')).ok){stopBusy();status('Could not refresh.',true)}};
$('submit').onclick=async()=>{
  if(state.busy||!capacity().valid)return;
  if(state.tab==='manual'){$('reviewText').textContent='Send this package to '+(state.mode==='all'?'everyone currently online':state.selected.size+' selected player(s)')+'? Existing gifts will not be replaced.';$('review').hidden=false;return}
  const name=$('presetName').value.trim(),weight=Number($('weight').value);if(!name||!Number.isInteger(weight)||weight<1||weight>100000)return status('Enter a name and a whole weight from 1–100000.',true);
  startBusy();if(!(await call('save',{index:state.preset+1,name,weight,revision:state.data.revision,items:rows()})).ok){stopBusy();status('Could not save.',true)}
};
$('cancelReview').onclick=hideReview;
$('confirm').onclick=async()=>{
  if(state.busy||state.tab!=='manual'||!capacity().valid)return;
  startBusy();hideReview();if(!(await call('send',{items:rows(),mode:state.mode,players:[...state.selected]})).ok){stopBusy();status('Could not send.',true)}
};
window.addEventListener('message',e=>{
  const msg=e.data;if(!msg||typeof msg!=='object')return;
  if(msg.action==='hide'){closeUI();return}
  if(msg.action==='data'){
    const first=!state.data||state.data.token!==msg.data.token;state.data=msg.data; $("frequency").value=state.data.interval;state.data.items=arr(state.data.items);state.data.players=arr(state.data.players);state.data.presets=arr(state.data.presets);
    if(first){state.manual.clear();state.selected.clear();state.mode='all';state.page=0;$('search').value='';$('playerSearch').value='';$('app').hidden=false;$('app').style.display='grid';snow()}
    state.selected=new Set([...state.selected].filter(id=>state.data.players.some(p=>p.id===id)));
    loadPreset(first?0:Math.min(state.preset,state.data.presets.length-1));renderCatalog();renderPlayers();tab(first?'manual':state.tab);stopBusy();if(!first)status('Lists and presets refreshed.');return
  }
  if(msg.action==='result'&&state.data){
    stopBusy();if(msg.extra&&typeof msg.extra.interval==="number"){state.data.interval=msg.extra.interval;$("frequency").value=state.data.interval}if(msg.extra&&typeof msg.extra.automatic==="boolean"){state.data.automatic=msg.extra.automatic;$("autoToggle").textContent=state.data.automatic?"Disable automatic gifts":"Enable automatic gifts"}if(msg.extra&&msg.extra.presets){state.data.presets=arr(msg.extra.presets);state.data.revision=msg.extra.revision;loadPreset(msg.extra.index-1)}status(msg.message||'',!msg.ok)
  }
});

$("autoToggle").onclick=async()=>{startBusy();if(!(await call("toggle",{enabled:!state.data.automatic})).ok){stopBusy();status("Could not change setting.",true)}};

$('testAll').onclick=async()=>{if(state.busy)return;startBusy();if(!(await call('testAll')).ok){stopBusy();status('Could not start test.',true)}};

$('saveFrequency').onclick=async()=>{if(state.busy)return;const minutes=Number($('frequency').value);if(!Number.isInteger(minutes)||minutes<1||minutes>1440)return status('Choose 1–1440 whole minutes.',true);startBusy();if(!(await call('frequency',{minutes})).ok){stopBusy();status('Could not save frequency.',true)}};
$('deletePreset').onclick=async()=>{if(state.busy)return;const p=state.data.presets[state.preset];if(!p)return;if($('deletePreset').dataset.confirm!==String(state.preset)){ $('deletePreset').dataset.confirm=String(state.preset);$('deletePreset').textContent='Confirm deletion';return;} $('deletePreset').dataset.confirm='';$('deletePreset').textContent='Delete selected preset';startBusy();if(!(await call('delete',{index:state.preset+1,revision:state.data.revision})).ok){stopBusy();status('Could not delete preset.',true)}};
