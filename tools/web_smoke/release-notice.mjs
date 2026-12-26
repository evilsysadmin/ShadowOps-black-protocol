// Canonical staging only. No token storage, no forced reload or login.
const HOST = 'staging.blackprotocol.shadowops.dpdns.org';
const ISSUER = 'https://id-staging.shadowops.dpdns.org';
const SESSION = '/api/blackprotocol/session';
export const POLL_INTERVAL = 120000;
export const FOCUS_COOLDOWN = 15000;
export const validSHA = value => typeof value === 'string' && /^[a-f0-9]{40}$/.test(value);
const options = credentials => ({credentials, cache:'no-store', redirect:'error', signal:AbortSignal.timeout(8000)});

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

export async function readPublishedRelease(request=fetch) {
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
    return validSHA(value?.build) && value.environment === 'staging' &&
      /^[a-f0-9]{16}$/.test(value.release) && auth?.provider === 'shadowops-id' &&
      auth.audience === 'blackprotocol' && auth.required === true ? value.build : null;
  } catch { return null; }
}

export function createReleaseMonitor({running,read=readPublishedRelease,visible=()=>true,
  now=()=>Date.now(),onUpdate=()=>{},onStatus=()=>{}}) {
  let pending=false,stopped=false,last=-Infinity,latest=null,dismissed=null;
  async function check() {
    if (stopped || pending || !validSHA(running) || !visible() || now()-last<FOCUS_COOLDOWN) return;
    pending=true;last=now();onStatus('checking');
    try {
      const sha=await read();
      if(stopped)return;
      if(!validSHA(sha)){onStatus('unavailable');return;}
      latest=sha===running?null:sha;
      onUpdate(latest!==dismissed?latest:null);
      onStatus(latest?'newer':'current');
    }catch{if(!stopped)onStatus('unavailable');}
    finally{pending=false;}
  }
  return {check,dismiss(){dismissed=latest;onUpdate(null);},stop(){stopped=true;}};
}

export function mountReleaseNotice(running,doc=document,win=window) {
  if(win.location.hostname!==HOST||!validSHA(running))return;
  doc.documentElement.dataset.sourceSha=running;
  const style=doc.createElement('style');
  style.textContent=`
    .bp-release-notice{position:fixed;z-index:10000;right:12px;top:12px;max-width:min(360px,calc(100vw - 24px));padding:14px;box-sizing:border-box;background:#10171e;color:#eef6fa;border:1px solid #536a7b;border-radius:8px;box-shadow:0 6px 24px #0009;font:14px system-ui}
    .bp-release-notice[hidden]{display:none}
    .bp-release-notice strong,.bp-release-notice small{display:block}
    .bp-release-notice small{margin:4px 0 12px;color:#bcccd4;line-height:1.4}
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
  message.append(title,detail);
  const update=doc.createElement('button');update.type='button';update.textContent='Actualizar';
  const later=doc.createElement('button');later.type='button';later.textContent='Más tarde';
  notice.append(message,update,later);doc.body.append(notice);
  const monitor=createReleaseMonitor({running,visible:()=>!doc.hidden,
    onStatus:status=>{doc.documentElement.dataset.releaseCheck=status;},
    onUpdate:sha=>{notice.hidden=!sha;if(sha)detail.textContent=running.slice(0,7)+' → '+sha.slice(0,7)+' · Recarga cuando termines la partida.';}});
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
