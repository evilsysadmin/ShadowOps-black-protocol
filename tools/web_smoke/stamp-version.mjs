import {readFile,writeFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
import {validSHA} from './release-notice.mjs';

export function stamp(html,source,sha) {
  if(!validSHA(sha)||typeof html!=='string'||typeof source!=='string'||
      html.includes('id="bp-release-monitor"')||/<\/script/i.test(source)||
      (html.match(/<\/head>/gi)||[]).length!==1)throw Error('Invalid version stamp inputs');
  return html.replace(/<\/head>/i,()=>
    '<script type="module" id="bp-release-monitor">\n'+source+
    '\nmountReleaseNotice('+JSON.stringify(sha)+');\n</script>\n</head>');
}

if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url) {
  const [, , file,sha]=process.argv;
  if(!file)throw Error('HTML path required');
  const source=await readFile(new URL('./release-notice.mjs',import.meta.url),'utf8');
  const html=await readFile(file,'utf8');
  await writeFile(file,stamp(html,source,sha));
}
