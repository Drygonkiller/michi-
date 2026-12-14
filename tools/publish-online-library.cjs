#!/usr/bin/env node
'use strict';

// Uses only the project owner's private Application Default Credentials.
// No credential, administrator claim, Storage bucket or billing change is made.
const {createHash}=require('node:crypto');
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const {createRequire}=require('node:module');
const PROJECT='michi-japan-prep-20261013';
const ID=/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$/;
const TYPES=new Set(['single','multiple','fill','ordering','matching','reading','image','audio','audioImage','conversation','timed','trueFalse','kanji','vocabulary','grammar','correction']);
const hash=value=>createHash('sha256').update(value).digest('hex');
const fail=message=>{throw new Error(message);};
const isObject=value=>!!value && typeof value==='object' && !Array.isArray(value);

/** Explicit original-pilot review, never converted into academic approval. */
function validatePilotQuestions(questions) {
  if(!Array.isArray(questions)||questions.length<1||questions.length>5000) fail('Library requires 1–5,000 questions.');
  const ids=new Set(),fingerprints=new Set();
  for(const q of questions) {
    if(!isObject(q)||!ID.test(q.id||'')||ids.has(q.id)) fail('Invalid or duplicate question ID.');
    ids.add(q.id);
    if(!['jlpt','jpt','jft','ssw'].includes(q.exam)||!TYPES.has(q.type)||typeof q.category!=='string'||!q.category.trim()) fail(`${q.id}: invalid exam/category/type.`);
    if(q.exam==='jlpt'&&!['N5','N4','N3','N2','N1'].includes(q.level)) fail(`${q.id}: invalid JLPT level.`);
    if(q.exam==='ssw'&&(!ID.test(q.fieldId||''))) fail(`${q.id}: SSW field required.`);
    if(q.copyrightStatus!=='original'||q.isPublished!==true||!['starter-reviewed','approved','published'].includes(q.reviewStatus)) fail(`${q.id}: only published reviewed original pilot content is accepted; drafts/restricted content are blocked.`);
    if(typeof q.prompt!=='string'||!q.prompt.trim()||q.prompt.length>10000||typeof(q.passage??'')!=='string'||(q.passage||'').length>100000) fail(`${q.id}: invalid prompt/passage.`);
    for(const key of ['explanations','translations']) {
      if(!isObject(q[key])||Object.values(q[key]).some(value=>typeof value!=='string')) fail(`${q.id}: ${key} must contain authored strings.`);
    }
    for(const language of ['en','ja','ne','hi']) if(!q.explanations[language]?.trim()) fail(`${q.id}: missing ${language} explanation.`);
    if(!Array.isArray(q.options)||q.options.length>12||q.options.some(option=>!isObject(option)||typeof option.id!=='string'||!option.id.trim()||typeof option.text!=='string'||!option.text.trim())) fail(`${q.id}: invalid options.`);
    const optionIds=q.options.map(option=>option.id),answers=q.correctAnswers;
    if(new Set(optionIds).size!==optionIds.length||!Array.isArray(answers)||answers.length<1||answers.some(answer=>typeof answer!=='string'||!answer.trim())||new Set(answers).size!==answers.length) fail(`${q.id}: invalid answer IDs.`);
    if(q.type!=='fill'&&(q.options.length<2||answers.some(answer=>!optionIds.includes(answer)))) fail(`${q.id}: answers must reference existing options.`);
    if(!['multiple','ordering','matching','fill'].includes(q.type)&&answers.length!==1) fail(`${q.id}: exactly one answer required.`);
    if(['ordering','matching'].includes(q.type)&&answers.length!==optionIds.length) fail(`${q.id}: every item must be answered once.`);
    if(q.type==='reading'&&!q.passage?.trim()) fail(`${q.id}: reading passage required.`);
    if(['audio','audioImage'].includes(q.type)&&!q.audioAsset) fail(`${q.id}: recorded audio required.`);
    if(['image','audioImage'].includes(q.type)&&!q.imageAsset) fail(`${q.id}: image required.`);
    for(const key of ['audioAsset','imageAsset']) if(q[key]&&(!/^(assets\/(media|images)\/|media\/)[a-zA-Z0-9/_\-.]+$/.test(q[key])||q[key].includes('..'))) fail(`${q.id}: unsafe media path.`);
    if(!Number.isInteger(q.difficulty)||q.difficulty<1||q.difficulty>5||!Number.isInteger(q.estimatedTime)||q.estimatedTime<1||q.estimatedTime>7200) fail(`${q.id}: invalid difficulty/duration.`);
    const fingerprint=JSON.stringify([q.exam,q.level||'',q.fieldId||'',q.category,q.type,q.prompt.trim(),(q.passage||'').trim(),q.options.map(option=>option.text.trim())]);
    if(fingerprints.has(fingerprint)) fail(`${q.id}: duplicate question content.`);
    fingerprints.add(fingerprint);
  }
  return ids;
}

function prepareCatalog(raw,questionIds) {
  if(!isObject(raw)||raw.schemaVersion!==1) fail('Invalid catalog schema.');
  const catalog=JSON.parse(JSON.stringify(raw));
  for(const key of ['lessons','vocabulary','kanji','sswFields','sources','examConfigs']) {
    if(!Array.isArray(catalog[key])||catalog[key].length>2000) fail(`Invalid ${key} list.`);
    const ids=new Set();
    for(const item of catalog[key]) {
      if(!isObject(item)||!ID.test(item.id||'')||ids.has(item.id)) fail(`Invalid/duplicate ${key} ID.`);
      ids.add(item.id);
      if(['lessons','vocabulary','kanji'].includes(key)) {
        if(item.copyrightStatus!=='original'||(item.reviewStatus&&!['starter-reviewed','approved','published'].includes(item.reviewStatus))||item.isPublished===false) fail(`Catalog ${item.id}: drafts and restricted content are blocked.`);
        // The bundled original pilot has no independent educator approval.
        item.reviewStatus='starter-reviewed'; item.isPublished=true;
        if(key==='lessons'&&(typeof item.title!=='string'||!item.title.trim()||typeof item.body!=='string'||!item.body.trim()||!Array.isArray(item.questionIds)||item.questionIds.some(id=>!questionIds.has(id)))) fail(`Catalog ${item.id}: invalid lesson references.`);
        if(key!=='lessons'&&(typeof item.meaning!=='string'||!item.meaning.trim())) fail(`Catalog ${item.id}: meaning required.`);
      }
      if(key==='sources') {
        let url; try { url=new URL(item.url); } catch { fail(`Catalog ${item.id}: invalid source URL.`); }
        if(url.protocol!=='https:'||!url.hostname) fail(`Catalog ${item.id}: source must use HTTPS.`);
      }
    }
  }
  catalog.contentNotice='Original pilot practice questions, lessons, vocabulary and kanji. These are not official exam questions. Independent educator review is still required; recorded listening audio is not included. Internet access is required to use Michi.';
  return catalog;
}

function buildPublication(questions,rawCatalog,revision) {
  if(!Number.isInteger(revision)||revision<2) fail('Revision must be an integer of at least 2.');
  const questionIds=validatePilotQuestions(questions),catalog=prepareCatalog(rawCatalog,questionIds);
  const pages=[];
  function page(suffix,data) {
    const id=`r${revision}-${suffix}`,payload=JSON.stringify(data),checksum=hash(payload);
    if(Buffer.byteLength(payload,'utf8')>384*1024) fail(`${id}: page exceeds 384 KiB.`);
    pages.push({id,data:{schemaVersion:1,revision,isPublished:true,payload,checksum}});
  }
  for(let start=0;start<questions.length;start+=40) page(`questions-${String(start/40+1).padStart(3,'0')}`,{questions:questions.slice(start,start+40)});
  page('catalog',{catalog});
  if(pages.length>80) fail('Library exceeds 80 bounded pages.');
  const pageIds=pages.map(page=>page.id),checksums=Object.fromEntries(pages.map(page=>[page.id,page.data.checksum]));
  const contentChecksum=hash(pageIds.map(id=>checksums[id]).join('\n'));
  return {pages,manifest:{schemaVersion:1,revision,isPublished:true,questionCount:questions.length,pageIds,checksums,contentChecksum,
    reviewStatus:'starter-reviewed',academicReviewRequired:true,publicationKind:'original-pilot',contentNotice:catalog.contentNotice}};
}

async function main() {
  const args=process.argv.slice(2);
  const value=name=>args.includes(name)?args[args.indexOf(name)+1]:undefined;
  if(value('--project')!==PROJECT) fail(`This publisher is restricted to --project ${PROJECT}.`);
  const revision=Number(value('--revision'));
  const sourceFiles=[resolve(__dirname,'../assets/content/starter.json')];
  for(let index=0;index<args.length;index++) if(args[index]==='--extra') {
    if(!args[index+1]||args[index+1].startsWith('--')) fail('--extra requires a JSON file.');
    sourceFiles.push(resolve(args[index+1]));
  }
  const questions=sourceFiles.flatMap(file=>{
    const raw=JSON.parse(readFileSync(file,'utf8'));
    return Array.isArray(raw)?raw:raw.questions;
  });
  const requiredCount=Number(value('--require-question-count')||300);
  if(!Number.isInteger(requiredCount)||questions.length!==requiredCount) fail(`Expected ${requiredCount} questions; found ${questions.length}. No publication was attempted.`);
  const publication=buildPublication(questions,JSON.parse(readFileSync(resolve(__dirname,'../assets/content/catalog.json'),'utf8')),revision);
  if(args.includes('--validate-only')) {
    console.log(JSON.stringify({validated:true,revision,questionCount:questions.length,pageCount:publication.pages.length,contentChecksum:publication.manifest.contentChecksum}));
    return;
  }
  const adminRequire=createRequire(resolve(__dirname,'../firebase/functions/package.json'));
  const {initializeApp,applicationDefault}=adminRequire('firebase-admin/app');
  const {getFirestore,FieldValue}=adminRequire('firebase-admin/firestore');
  initializeApp({credential:applicationDefault(),projectId:PROJECT});
  const db=getFirestore(),pointer=db.doc('online_library/current');
  const current=(await pointer.get()).data();
  if(current && current.revision>=revision) {
    if(current.revision===revision&&current.contentChecksum===publication.manifest.contentChecksum) {
      console.log(JSON.stringify({published:true,unchanged:true,revision,questionCount:questions.length})); return;
    }
    fail('Current revision is equal or newer. Immutable content requires a higher revision.');
  }
  // Complete immutable page storage before advancing the learner-visible pointer.
  const refs=publication.pages.map(page=>db.doc(`online_library_pages/${page.id}`));
  const snapshots=await db.getAll(...refs),batch=db.batch();
  for(let index=0;index<publication.pages.length;index++) {
    const page=publication.pages[index],existing=snapshots[index].data();
    if(existing) {
      if(existing.checksum!==page.data.checksum||existing.payload!==page.data.payload||existing.revision!==revision||existing.isPublished!==true) fail(`${page.id}: immutable revision collision.`);
    } else batch.create(refs[index],page.data);
  }
  await batch.commit();
  await db.runTransaction(async transaction=>{
    const fresh=(await transaction.get(pointer)).data();
    if(fresh&&fresh.revision>=revision) {
      if(fresh.revision===revision&&fresh.contentChecksum===publication.manifest.contentChecksum) return;
      fail('A newer library was published concurrently; pointer unchanged.');
    }
    transaction.set(pointer,{...publication.manifest,publishedAt:FieldValue.serverTimestamp()});
  });
  console.log(JSON.stringify({published:true,project:PROJECT,revision,questionCount:questions.length,pageCount:publication.pages.length,contentChecksum:publication.manifest.contentChecksum}));
}

module.exports={validatePilotQuestions,prepareCatalog,buildPublication};
if(require.main===module) main().then(()=>process.exit(0)).catch(error=>{console.error(error.message||'Publication failed.');process.exit(1);});
