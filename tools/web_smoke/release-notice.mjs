// Canonical staging only. No token storage, no forced reload or login.
const HOST = 'staging.blackprotocol.shadowops.dpdns.org';
const ISSUER = 'https://id-staging.shadowops.dpdns.org';
const SESSION = '/api/blackprotocol/session';
export const POLL_INTERVAL = 120000;
export const FOCUS_COOLDOWN = 15000;
export const validSHA = value => typeof value === 'string' && /^[a-f0-9]{40}$/.test(value);
const options = credentials => ({credentials, cache:'no-store', redirect:'error', signal:AbortSignal.timeout(8000)});

// Optional informational metadata; the release receipt remains authoritative.
export const NOTES_PATH='release-notes.json';
export const NOTES_MAX_BYTES=4096, NOTES_MAX_ITEMS=12;
const kinds=new Set(['new','improvement','fix']);
const shaPattern=/^[a-f0-9]{40}$/;
const idPattern=/^[a-z0-9][a-z0-9-]{0,63}$/;
const exactKeys=(value,keys)=>value!==null&&typeof value==='object'&&!Array.isArray(value)
 &&Object.keys(value).length===keys.length&&keys.every(key=>Object.hasOwn(value,key));

export function validatePlayerNotes(value,sha){
 if(!shaPattern.test(sha)||!exactKeys(value,['schema','source_sha','entries'])
  ||value.schema!==1||value.source_sha!==sha||!Array.isArray(value.entries)
  ||value.entries.length>NOTES_MAX_ITEMS)return null;
 const seen=new Set(),entries=[];
 for(const row of value.entries){
  if(!exactKeys(row,['id','kind','text'])||typeof row.id!=='string'||!idPattern.test(row.id)||seen.has(row.id)
   ||!kinds.has(row.kind)||typeof row.text!=='string'||row.text!==row.text.trim()
   ||Array.from(row.text).length<1||Array.from(row.text).length>160||/[<>\p{C}]/u.test(row.text)||row.text.includes('://'))return null;
  seen.add(row.id);entries.push({id:row.id,kind:row.kind,text:row.text});
 }
 return entries;
}

export function newPlayerNotes(entries,known){
 const ids=new Set(known.map(row=>row.id));
 return entries.filter(row=>!ids.has(row.id));
}

async function boundedBody(response,expected){
 if(!response.body||typeof response.body.getReader!=='function')return null;
 const reader=response.body.getReader();const bytes=new Uint8Array(expected);let length=0;
 try{
  while(true){
   const {done,value}=await reader.read();
   if(done)break;
   if(!(value instanceof Uint8Array)||length+value.byteLength>expected)return null;
   bytes.set(value,length);length+=value.byteLength;
  }
  return length===expected?bytes:null;
 }finally{await reader.cancel().catch(()=>{});}
}

export async function readPlayerNotes(receipt,request=fetch){
 try{
  const file=receipt?.files?.[NOTES_PATH];
  if(!exactKeys(file,['sha256','bytes'])||typeof file.sha256!=='string'||!/^[a-f0-9]{64}$/.test(file.sha256)
   ||!Number.isInteger(file.bytes)||file.bytes<1||file.bytes>NOTES_MAX_BYTES||!globalThis.crypto?.subtle)return [];
  const response=await request('/'+NOTES_PATH,{cache:'no-store',credentials:'same-origin',redirect:'error',signal:AbortSignal.timeout(3000)});
  if(!response.ok||response.headers.get('content-type')?.split(';')[0].trim().toLowerCase()!=='application/json')return [];
  const bytes=await boundedBody(response,file.bytes);
  if(!bytes)return [];
  const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),b=>b.toString(16).padStart(2,'0')).join('');
  if(digest!==file.sha256)return [];
  const value=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));
  return validatePlayerNotes(value,receipt.source_sha)??[];
 }catch{return [];}
}

async function renewSession(request) {
  const response = await request(ISSUER+'/api/identity/token', {
    ...options('include'), method:'POST', headers:{'Content-Type':'application/json'}, body:'{}',
  });
  if (!response.ok) return false;
  const value = await response.json();
  if (typeof value.token !== 'string' || value.token.length === 0 || value.token.length > 8192) return false;
  const session = await request(SESSION, {
    ...options('same-origin'), method:'POST', headers:{'Content-Type':'application/json'},
    body:JSON.stringify({token:value.token}),
  });
  if (!session.ok) return false;
  return (await request(SESSION, options('same-origin'))).ok;
}

export async function readPublishedReleaseDetails(request=fetch,running=null) {
  try {
    const read = () => request('/release.json', options('same-origin'));
    let response = await read();
    if (response.status === 401) {
      if (!await renewSession(request)) return null;
      response = await read();
    }
    if (!response.ok || response.headers.get('content-type')?.split(';')[0].trim() !== 'application/json') return null;
    const value = await response.json();
    const auth = value?.authentication;
    if(!(validSHA(value?.build) && value.environment === 'staging' &&
      /^[a-f0-9]{16}$/.test(value.release) && auth?.provider === 'shadowops-id' &&
      auth.audience === 'blackprotocol' && auth.required === true))return null;
    const notes=value.build===running?[]:await readPlayerNotes({...value,source_sha:value.build},request);
    return {sha:value.build,notes};
  } catch { return null; }
}

export async function readPublishedRelease(request=fetch) {
  const result=await readPublishedReleaseDetails(request);
  return result?.sha??null;
}

export function createReleaseMonitor({running,read=()=>readPublishedReleaseDetails(fetch,running),visible=()=>true,
  now=()=>Date.now(),onUpdate=()=>{},onStatus=()=>{}}) {
  let pending=false,stopped=false,last=-Infinity,latest=null,dismissed=null;
  async function check() {
    if (stopped || pending || !validSHA(running) || !visible() || now()-last<FOCUS_COOLDOWN) return;
    pending=true;last=now();onStatus('checking');
    try {
      const result=await read();
      const sha=typeof result==='string'?result:result?.sha;
      const notes=Array.isArray(result?.notes)?result.notes:[];
      if(stopped)return;
      if(!validSHA(sha)){onStatus('unavailable');return;}
      latest=sha===running?null:sha;
      onUpdate(latest!==dismissed?latest:null,latest&&latest!==dismissed?notes:[]);
      onStatus(latest?'newer':'current');
    }catch{if(!stopped)onStatus('unavailable');}
    finally{pending=false;}
  }
  return {check,dismiss(){dismissed=latest;onUpdate(null);},stop(){stopped=true;}};
}

export function mountReleaseNotice(running,doc=document,win=window,known=[]) {
  if(win.location.hostname!==HOST||!validSHA(running))return;
  doc.documentElement.dataset.sourceSha=running;
  const style=doc.createElement('style');
  style.textContent=`
    .bp-release-notice{position:fixed;z-index:10000;right:12px;top:12px;max-width:min(360px,calc(100vw - 24px));padding:14px;box-sizing:border-box;background:#10171e;color:#eef6fa;border:1px solid #536a7b;border-radius:8px;box-shadow:0 6px 24px #0009;font:14px system-ui}
    .bp-release-notice[hidden]{display:none}
    .bp-release-notice strong,.bp-release-notice small{display:block}
    .bp-release-notice small{margin:4px 0 12px;color:#bcccd4;line-height:1.4}
    .bp-release-notice .bp-release-notes{margin:0 0 12px;max-height: min(36vh,200px);overflow:auto;line-height:1.35}
    .bp-release-notice .bp-release-notes ul{padding-left:18px;margin:6px 0}
    .bp-release-notice .bp-release-notes summary{cursor:pointer;color:#bcccd4}
    .bp-release-notice button{font:inherit;margin:0 6px 0 0;padding:7px 12px;cursor:pointer;border:1px solid #607c8e;border-radius:4px;color:#eef6fa;background:#233748}
    .bp-release-notice button:first-of-type{background:#27604d}
    .bp-release-notice button:focus-visible{outline:2px solid #9deacb}
  `;
  doc.head.append(style);
  const notice=doc.createElement('aside');
  notice.className='bp-release-notice';notice.hidden=true;
  notice.setAttribute('aria-label','Actualización de Black Protocol');
  const message=doc.createElement('div');message.setAttribute('role','status');
  const title=doc.createElement('strong');title.textContent='Nueva versión disponible';
  const detail=doc.createElement('small');detail.textContent='Recarga cuando termines la partida.';
  const notesBox=doc.createElement('div');notesBox.className='bp-release-notes';notesBox.hidden=true;
  message.append(title,detail,notesBox);
  const update=doc.createElement('button');update.type='button';update.textContent='Actualizar';
  const later=doc.createElement('button');later.type='button';later.textContent='Más tarde';
  notice.append(message,update,later);doc.body.append(notice);
  let rendered='';
  const monitor=createReleaseMonitor({running,visible:()=>!doc.hidden,
    onStatus:status=>{doc.documentElement.dataset.releaseCheck=status;},
    onUpdate:(sha,notes=[])=>{
      notice.hidden=!sha;
      const signature=JSON.stringify([sha,notes]);if(signature===rendered)return;rendered=signature;
      notesBox.replaceChildren();notesBox.hidden=true;
      if(!sha)return;
      detail.textContent=running.slice(0,7)+' → '+sha.slice(0,7)+' · Recarga cuando termines la partida.';
      const entries=newPlayerNotes(notes,known);
      if(!entries.length)return;
      notesBox.hidden=false;
      const label=doc.createElement('strong');label.textContent='Novedades';
      const list=rows=>{const ul=doc.createElement('ul');for(const row of rows){const li=doc.createElement('li');li.textContent=row.text;ul.append(li);}return ul;};
      notesBox.append(label,list(entries.slice(0,3)));
      if(entries.length>3){
        const more=doc.createElement('details'),summary=doc.createElement('summary');
        summary.textContent='Más novedades';more.append(summary,list(entries.slice(3)));notesBox.append(more);
      }
    }});
  update.addEventListener('click',()=>{if(!notice.hidden)win.location.reload();});
  later.addEventListener('click',()=>monitor.dismiss());
  const check=()=>void monitor.check();
  win.addEventListener('focus',check);doc.addEventListener('visibilitychange',check);
  const timer=win.setInterval(check,POLL_INTERVAL);check();
  win.addEventListener('pagehide',event=>{
    if(event.persisted)return;
    monitor.stop();win.clearInterval(timer);
    win.removeEventListener('focus',check);doc.removeEventListener('visibilitychange',check);
  });
}
