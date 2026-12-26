import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {PLAYER_RELEASE_JOURNAL} from './player-release-journal.mjs';
import {validatePlayerNotes} from './release-notice.mjs';

const journal='tools/web_smoke/player-release-journal.mjs';
const syntheticSha='0'.repeat(40);
const visiblePath=path=>path!==journal && (path==='project.godot'||path==='export_presets.cfg'||['scripts/','scenes/','data/','assets/'].some(prefix=>path.startsWith(prefix)));
const noNotesLine=/^Player notes: none - (\S.{10,})$/;

export function reviewPlayerNotes({paths,baseEntries,entries,body=''}) {
  const valid=rows=>validatePlayerNotes({schema:1,source_sha:syntheticSha,entries:rows},syntheticSha)!==null;
  if(!valid(entries)||!valid(baseEntries))return 'invalid-journal';
  if(!paths.some(visiblePath))return 'not-player-facing';
  const baseIds=new Set(baseEntries.map(row=>row.id));
  const added=paths.includes(journal)&&entries.some(row=>!baseIds.has(row.id));
  const declarations=body.split(/\r?\n/).filter(line=>line.startsWith('Player notes:'));
  if(added)return declarations.some(line=>line.startsWith('Player notes: none'))?'conflicting-decision':'new-note';
  if(declarations.length===1&&noNotesLine.test(declarations[0]))return 'explicitly-no-player-change';
  return 'missing-decision';
}

async function main(){
  const event=JSON.parse(readFileSync(process.env.GITHUB_EVENT_PATH,'utf8'));
  const base=event.pull_request?.base?.sha;
  if(!/^[a-f0-9]{40}$/.test(base??''))throw Error('Missing PR base revision');
  const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:4*1024*1024});
  if(git('rev-parse','HEAD^1').trim()!==base)throw Error('PR merge base differs; refresh before retrying');
  const paths=git('diff','--name-only','--no-renames','-z',base,'HEAD').split('\0').filter(Boolean);
  let baseEntries=[];
  if(git('ls-tree',base,'--',journal).trim()){
    const old=git('show',base+':'+journal);
    ({PLAYER_RELEASE_JOURNAL:baseEntries}=await import('data:text/javascript;base64,'+Buffer.from(old).toString('base64')));
  }else if(!paths.includes(journal)||!PLAYER_RELEASE_JOURNAL.length){
    throw Error('Initial journal must be explicitly installed');
  }
  const result=reviewPlayerNotes({paths,baseEntries,entries:PLAYER_RELEASE_JOURNAL,body:event.pull_request.body??''});
  if(['new-note','not-player-facing','explicitly-no-player-change'].includes(result)){
    console.log('PLAYER_NOTES_DECISION',result);
  }else{
    console.error('::error::Player notes decision required. Add a new stable journal ID or a reviewed Player notes: none - <reason> line in the PR body.');
    process.exitCode=1;
  }
}

if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){
  main().catch(()=>{console.error('::error::Could not verify the exact PR player-notes decision.');process.exitCode=1;});
}
