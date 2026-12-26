import {readFile,writeFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {validSHA,validatePlayerNotes,NOTES_MAX_BYTES} from './release-notice.mjs';

import {PLAYER_RELEASE_JOURNAL} from './player-release-journal.mjs';

export function stamp(html,source,sha,known=[]) {
  if(!validSHA(sha)||typeof html!=='string'||typeof source!=='string'||
      html.includes('id="bp-release-monitor"')||/<\/script/i.test(source)||
      (html.match(/<\/head>/gi)||[]).length!==1)throw Error('Invalid version stamp inputs');
  if(!validatePlayerNotes({schema:1,source_sha:sha,entries:known},sha))throw Error('Invalid player journal');
  return html.replace(/<\/head>/i,()=>
    '<script type="module" id="bp-release-monitor">\n'+source+
    '\nmountReleaseNotice('+JSON.stringify(sha)+',document,window,'+JSON.stringify(known)+');\n</script>\n</head>');
}

if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url) {
  const [, , file,sha]=process.argv;
  if(!file)throw Error('HTML path required');
  const source=await readFile(new URL('./release-notice.mjs',import.meta.url),'utf8');
  const html=await readFile(file,'utf8');
  const data=JSON.stringify({schema:1,source_sha:sha,entries:PLAYER_RELEASE_JOURNAL})+'\n';
  if(Buffer.byteLength(data)>NOTES_MAX_BYTES)throw Error('Player journal too large');
  await writeFile(file,stamp(html,source,sha,PLAYER_RELEASE_JOURNAL));
  await writeFile(new URL('./release-notes.json',pathToFileURL(file)),data,{flag:'wx'});
}
