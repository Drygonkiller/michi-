#!/usr/bin/env node
'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {isDeepStrictEqual}=require('node:util');
const {ROOT,PROJECT,MEDIA_BASE,readJson,data,validate,sha256}=require('./jpt-content.cjs');
const {clients,database,fields,decodeFields,list,assertSpark}=require('./jpt-firebase.cjs');
const args=process.argv.slice(2);
const option=name=>args.includes(name)?args[args.indexOf(name)+1]:undefined;
const stage=option('--stage')||'pilot';
function publicationFields(item){
  // A written license is checked locally. Never publish its private path.
  const {releaseStage,permissionFile,...published}=item;
  return published;
}
async function verifyMedia(release){
  for(const record of release.files){
    const response=await fetch(MEDIA_BASE+record.path);
    if(!response.ok)throw new Error(`Hosting media not ready: ${record.path}, HTTP ${response.status}`);
    const bytes=Buffer.from(await response.arrayBuffer());
    if(bytes.length!==record.bytes||sha256(bytes)!==record.sha256)throw new Error(`Hosting media hash differs: ${record.path}`);
    const contentType=response.headers.get('content-type')||'';
    if(record.kind==='audio'&&!contentType.startsWith('audio/'))throw new Error(`Wrong audio content type: ${record.path}`);
    if(record.kind==='image'&&!contentType.startsWith('image/'))throw new Error(`Wrong image content type: ${record.path}`);
  }
}
function summary(release){return {project:PROJECT,stage,counts:release.counts,questions:release.questions.length,mediaFiles:release.files.length,mediaBytes:release.mediaBytes,mediaBaseUrl:MEDIA_BASE};}
async function verify(release){
  const docs=await list('jpt_questions'),levels=await list('jpt_levels');
  const active=docs.map(d=>({documentId:d.name.split('/').at(-1),fields:decodeFields(d.fields||{})})).filter(d=>d.fields.isActive===true);
  for(const expected of release.questions){
    const remote=active.find(d=>d.documentId===expected.id)?.fields;
    if(!remote)throw new Error(`Missing active remote question: ${expected.id}`);
    if(!remote.createdAt||!remote.updatedAt)throw new Error(`Missing server timestamp: ${expected.id}`);
    const {createdAt,updatedAt,...actual}=remote;
    const expectedFields=publicationFields(expected);
    for(const key of new Set([...Object.keys(actual),...Object.keys(expectedFields)])){
      if(!isDeepStrictEqual(actual[key],expectedFields[key]))throw new Error(`Remote field mismatch: ${expected.id}.${key}`);
    }
  }
  const remoteLevels=levels.map(d=>({documentId:d.name.split('/').at(-1),fields:decodeFields(d.fields||{})}));
  for(const expected of release.levels){
    const remote=remoteLevels.find(l=>l.documentId===expected.level)?.fields;
    if(!remote)throw new Error(`Missing level: ${expected.level}`);
    for(const key of Object.keys(expected))if(remote[key]!==expected[key])throw new Error(`Remote level differs: ${expected.level}.${key}`);
    if(active.filter(d=>d.fields.level===expected.level).length!==remote.questionCount)throw new Error(`Level count disagrees with active questions: ${expected.level}`);
  }
  if(remoteLevels.length!==release.levels.length)throw new Error('Unexpected remote JPT level documents require owner review');
  if(active.length!==release.questions.length)throw new Error('Unexpected active JPT questions require owner review');
  await verifyMedia(release);
  const questionTypes=Object.fromEntries(release.levels.map(({level})=>[level,{}]));
  for(const {fields:{level,questionType}} of active){
    const counts=questionTypes[level];
    counts[questionType]=(counts[questionType]||0)+1;
  }
  const result={...summary(release),revision:release.revision,verifiedAt:new Date().toISOString(),verifiedQuestionIds:release.questions.map(q=>q.id),remoteActiveQuestions:active.length,levelDocuments:remoteLevels.length,questionTypes,mediaHashReadback:'passed'};
  if(!option('--legacy-source'))fs.writeFileSync(path.join(ROOT,'docs',`jpt-${stage}-verification.json`),JSON.stringify(result,null,2)+'\n');
  console.log(JSON.stringify(result));
}
async function main(){
  const legacySource=option('--legacy-source');
  if(args.includes('--legacy-source')&&(!legacySource||!args.includes('--verify')||args.includes('--write')))throw new Error('A legacy source is allowed only for read-only --verify');
  const source=legacySource?readJson(legacySource):data();
  if(legacySource&&source.schemaVersion!==1)throw new Error('Legacy read-back requires an unchanged schema-v1 source snapshot');
  if(args.includes('--write')&&source.schemaVersion!==2)throw new Error('Publishing requires the canonical question schema');
  const release=validate(stage,source);
  if(!args.includes('--write')&&!args.includes('--verify')){console.log(JSON.stringify({...summary(release),dryRun:true}));return;}
  if(args.includes('--write')){
    if(option('--confirm-project')!==PROJECT)throw new Error(`Writing requires --confirm-project ${PROJECT}`);
    if(stage==='final'&&!args.includes('--phone-pilot-passed'))throw new Error('Final import requires a verified real-phone pilot and --phone-pilot-passed');
    await assertSpark();
    await verifyMedia(release);
    const existing=await list('jpt_questions');
    const unknown=existing.filter(d=>{const q=decodeFields(d.fields||{});return q.isActive===true&&(!q.sourceTest?.startsWith('michi-original-elementary-')||q.sourceType!=='original');});
    if(unknown.length)throw new Error('Pre-existing unrelated active JPT content requires review; no writes performed');
    const {firestore}=await clients();
    const previousLevels=await list('jpt_levels');
    const writes=[];
    for(const [collection,items,old] of [['jpt_questions',release.questions,existing],['jpt_levels',release.levels,previousLevels]]){
      for(const item of items){
        const id=collection==='jpt_levels'?item.level:item.id;
        const name=`${database}/documents/${collection}/${id}`;
        const previous=old.find(d=>d.name===name);
        const encoded=fields(publicationFields(item));
        const transforms=[{fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}];
        if(previous?.fields?.createdAt)encoded.createdAt=previous.fields.createdAt;
        else transforms.push({fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'});
        writes.push({update:{name,fields:encoded},updateTransforms:transforms,currentDocument:previous?{updateTime:previous.updateTime}:{exists:false}});
      }
    }
    await firestore.post(`/${database}/documents:commit`,{writes});
    console.log(JSON.stringify({committedQuestions:release.questions.length,committedLevels:release.levels.length,stage}));
  }
  await verify(release);
}
main().catch(error=>{console.error(error.message||'JPT import failed');process.exitCode=1;});
