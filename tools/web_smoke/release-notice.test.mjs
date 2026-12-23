import test from 'node:test';
import assert from 'node:assert/strict';
import {readPublishedRelease,createReleaseMonitor,mountReleaseNotice} from './release-notice.mjs';
import {stamp} from './stamp-version.mjs';
const a='a'.repeat(40),b='b'.repeat(40),c='c'.repeat(40);
const receipt=(build=b)=>({build,release:'d'.repeat(16),environment:'staging',authentication:{provider:'shadowops-id',audience:'blackprotocol',required:true}});
const response=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json'}});
test('exact authenticated release is recognized',async()=>assert.equal(await readPublishedRelease(async()=>response(receipt())),b));
test('single 401 silently renews and retries exactly once',async()=>{
  const results=[response({},401),response({token:'synthetic'}),response({}),response({}),response(receipt())];
  const calls=[];
  assert.equal(await readPublishedRelease(async(url,options)=>{calls.push([url,options.method]);return results.shift();}),b);
  assert.deepEqual(calls.map(x=>x[0]),['/release.json','https://id-staging.shadowops.dpdns.org/api/identity/token','/api/blackprotocol/session','/api/blackprotocol/session','/release.json']);
});
test('failed renewal and 503 cannot be treated as a release',async()=>{
  let n=0;assert.equal(await readPublishedRelease(async()=>{n++;return response({},401)}),null);assert.equal(n,2);
  assert.equal(await readPublishedRelease(async()=>response(receipt(),503)),null);
  for(const value of [{...receipt(),environment:'production'},{...receipt(),authentication:{provider:'shadowops-id',audience:'other',required:true}},receipt('bad')]){
    assert.equal(await readPublishedRelease(async()=>response(value)),null);
  }
});
test('monitor dismisses one SHA, reports next, preserves last valid notice during outage',async()=>{
  let t=0,next=a;const updates=[];
  const monitor=createReleaseMonitor({running:a,now:()=>t,read:async()=>next,onUpdate:x=>updates.push(x)});
  await monitor.check();next=b;t+=16000;await monitor.check();
  monitor.dismiss();t+=16000;await monitor.check();
  next=c;t+=16000;await monitor.check();next=null;t+=16000;await monitor.check();
  assert.deepEqual(updates,[null,b,null,null,c]);monitor.stop();next=b;t+=16000;await monitor.check();
  assert.deepEqual(updates,[null,b,null,null,c]);
});
test('noncanonical host never mounts or calls network',()=>{assert.equal(mountReleaseNotice(a,{}, {location:{hostname:'localhost'}}),undefined);});
test('stamp uses exact build once, never writes untrusted markup',()=>{
  const html='<html><head></head><body></body></html>';
  const stamped=stamp(html,'function mountReleaseNotice(){}',a);
  assert.match(stamped,new RegExp(a));assert.throws(()=>stamp(stamped,'',a));assert.throws(()=>stamp(html,'</script>',a));assert.throws(()=>stamp(html,'','branch'));
});
