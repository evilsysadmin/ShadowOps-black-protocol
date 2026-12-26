// Real Chromium, entirely synthetic protected responses, no live requests.
import {chromium} from 'playwright';
import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {stamp} from './stamp-version.mjs';

const origin='https://staging.blackprotocol.shadowops.dpdns.org';
const a='a'.repeat(40),b='b'.repeat(40);
const known={id:'known',kind:'fix',text:'Cambio ya instalado.'};
const entries=[{id:'one',kind:'new',text:'Nuevo encargo.'},{id:'two',kind:'improvement',text:'Menús más claros.'},{id:'three',kind:'fix',text:'Mejora de navegación.'},{id:'four',kind:'fix',text:'Corrección visual.'},known];
const bytes=Buffer.from(JSON.stringify({schema:1,source_sha:b,entries}));
const receipt={build:b,release:'d'.repeat(16),environment:'staging',authentication:{provider:'shadowops-id',audience:'blackprotocol',required:true},files:{'release-notes.json':{bytes:bytes.length,sha256:createHash('sha256').update(bytes).digest('hex')}}};
const source=await readFile(new URL('./release-notice.mjs',import.meta.url),'utf8');
const markup=stamp('<html><head></head><body></body></html>',source,a,[known]);
const browser=await chromium.launch({headless:true});
try{
 for(const viewport of [{width:1280,height:800},{width:360,height:700},{width:730,height:280}]){
  for(const unavailable of [false,true]){
   const page=await browser.newPage({viewport});
   const errors=[];page.on('pageerror',e=>errors.push(String(e)));
   await page.route('**/*',async route=>{
    const url=new URL(route.request().url());
    if(url.origin!==origin)return route.abort();
    if(url.pathname==='/')return route.fulfill({contentType:'text/html; charset=utf-8',body:markup});
    if(url.pathname==='/release.json')return route.fulfill({json:receipt});
    if(url.pathname==='/release-notes.json')return route.fulfill({status:unavailable?503:200,contentType:'application/json',body:unavailable?'{}':bytes});
    return route.abort();
   });
   await page.goto(origin+'/');
   const notice=page.locator('.bp-release-notice');
   await notice.waitFor({state:'visible'});
   const button=notice.getByRole('button',{name:'Actualizar'});
   assert.equal(await button.isVisible(),true);
   const box=await button.boundingBox();
   assert.ok(box&&box.y+box.height<=viewport.height&&box.x+box.width<=viewport.width);
   if(unavailable){
    assert.equal(await notice.getByText('Novedades',{exact:true}).isVisible(),false);
   }else{
    assert.equal(await notice.getByText('Nuevo encargo.').isVisible(),true);
    assert.equal(await notice.getByText('Cambio ya instalado.').count(),0);
    await notice.getByText('Más novedades',{exact:true}).click();
    assert.equal(await notice.getByText('Corrección visual.').isVisible(),true);
    assert.equal(await button.isVisible(),true);
    const expanded=await button.boundingBox();
    assert.ok(expanded&&expanded.y+expanded.height<=viewport.height);
   }
   await notice.getByRole('button',{name:'Más tarde'}).click();
   await notice.waitFor({state:'hidden'});
   assert.deepEqual(errors,[]);
   await page.close();
  }
 }
 console.log('BLACK_PROTOCOL_PLAYER_NOTES_BROWSER_OK desktop mobile landscape legacy-fallback');
}finally{await browser.close();}
