'use strict';
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const ROOT=path.resolve(__dirname,'..');
const PROJECT='michi-japan-prep-20261013';
const SITE='michi-jpt-media-20261013';
const MEDIA_BASE=`https://${SITE}.web.app`;
const MEDIA_ROOT=path.join(ROOT,'hosting','jpt-media','original');
const PUBLIC_ROOT=path.join(ROOT,'hosting','jpt-media','public');
const MARKS_BY_LEVEL=Object.freeze({N4:3,N5:2});
const readJson=file=>JSON.parse(fs.readFileSync(file,'utf8').replace(/^\uFEFF/,''));
const sha256=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
function safeMediaFile(relative,root=MEDIA_ROOT){
  if(typeof relative!=='string'||!/^\/jpt\/N[1-5]\/(images|audio)\/[a-zA-Z0-9_-]+\.(png|jpg|mp3|m4a)$/.test(relative))throw new Error(`Invalid public media path: ${relative}`);
  const resolved=path.resolve(root,`.${relative}`);
  if(!resolved.startsWith(path.resolve(root)+path.sep))throw new Error('Media escaped its intended directory');
  return resolved;
}
function data(){return readJson(path.join(ROOT,'firebase','jpt','questions.original.json'));}
function manifest(){return readJson(path.join(ROOT,'firebase','jpt','media.original.manifest.json'));}
function selected(stage='pilot',source=data()){
  if(!['pilot','final'].includes(stage))throw new Error('Stage must be pilot or final');
  return source.questions.filter(q=>stage==='final'||q.releaseStage==='pilot');
}
function validate(stage='pilot',source=data(),media=manifest()){
  if(source.mediaBaseUrl!==MEDIA_BASE||media.mediaBaseUrl!==MEDIA_BASE)throw new Error('Unexpected Hosting media base');
  if(![1,2].includes(source.schemaVersion))throw new Error('Unsupported JPT content schema');
  const isLegacy=source.schemaVersion===1;
  const ids=new Set(),positions=new Set();
  const types=new Set(['normal','imageAudio','listening',...(isLegacy?['reading','grammar']:[])]);
  const categories=new Set(['reading','grammar','listening','vocabulary']);
  const questionMarksByLevel=new Map();
  for(const q of source.questions){
    if(typeof q.id!=='string'||! /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$/.test(q.id)||ids.has(q.id))throw new Error('Duplicate or invalid question ID');
    ids.add(q.id);
    if(q.exam!=='JPT'||!/^N[1-5]$/.test(q.level)||!types.has(q.questionType))throw new Error(`Invalid exam/level/type for ${q.id}`);
    if(!Number.isInteger(q.sourceQuestionNo)||q.sourceQuestionNo<1||typeof q.sourceTest!=='string'||!q.sourceTest.trim())throw new Error(`Invalid source provenance for ${q.id}`);
    const position=JSON.stringify([q.sourceTest,q.sourceQuestionNo]);
    if(positions.has(position))throw new Error('Duplicate sourceTest + sourceQuestionNo');
    positions.add(position);
    if(typeof q.hasStar!=='boolean'||(['N4','N5'].includes(q.level)&&q.hasStar!==(q.level==='N5')))throw new Error(`Star/level mismatch for ${q.id}`);
    if(q.category!==undefined&&!categories.has(q.category))throw new Error(`Invalid category for ${q.id}`);
    if(!isLegacy||q.marksPerQuestion!==undefined){
      const marks=q.marksPerQuestion;
      const expectedMarks=MARKS_BY_LEVEL[q.level]??questionMarksByLevel.get(q.level)??marks;
      if(!Number.isInteger(marks)||marks<=0||marks!==expectedMarks)throw new Error(`Invalid marksPerQuestion for ${q.id}`);
      questionMarksByLevel.set(q.level,marks);
    }
    if(!Array.isArray(q.options)||q.options.length!==4||q.options.some(o=>typeof o!=='string'||!o.trim())||new Set(q.options.map(o=>o.trim())).size!==4)throw new Error(`Exactly four distinct non-empty options are required for ${q.id}`);
    if(!Number.isInteger(q.correctIndex)||q.correctIndex<0||q.correctIndex>3)throw new Error(`Invalid correctIndex for ${q.id}`);
    if(q.isActive!==true||!['pilot','final'].includes(q.releaseStage))throw new Error(`Invalid publication state for ${q.id}`);
    if(q.sourceType==='licensed'&&q.rightsStatus==='licensed'){
      // A future licensed import can be enabled by data + an actual local permission file.
      const permission=path.resolve(ROOT,q.permissionFile||'');
      if(!q.permissionFile||permission===ROOT||permission.startsWith(PUBLIC_ROOT+path.sep)||!fs.statSync(permission,{throwIfNoEntry:false})?.isFile())throw new Error(`Written permission file required for ${q.id}`);
    }else if(q.sourceType!=='original'||q.rightsStatus!=='original')throw new Error(`Uncleared rights for ${q.id}`);
    if(q.questionType==='imageAudio'&&(!q.imagePath||!q.audioPath))throw new Error(`Image/audio pair missing for ${q.id}`);
    if(!isLegacy&&q.questionType==='listening'&&!q.audioPath)throw new Error(`Listening audio missing for ${q.id}`);
    if(q.explanation===null||typeof q.explanation!=='object'||Array.isArray(q.explanation)||!q.explanation.en||!q.explanation.ne)throw new Error(`English/Nepali explanation missing for ${q.id}`);
    for(const p of [q.imagePath,q.audioPath].filter(Boolean)){
      const file=safeMediaFile(p),record=media.files.find(f=>f.path===p);
      if(!record||!fs.existsSync(file))throw new Error(`Missing generated media for ${q.id}`);
      const bytes=fs.readFileSync(file);
      if(bytes.length!==record.bytes||sha256(bytes)!==record.sha256)throw new Error(`Media checksum mismatch for ${q.id}`);
      if(!p.startsWith(`/jpt/${q.level}/`))throw new Error(`Wrong level media for ${q.id}`);
    }
  }
  const questions=selected(stage,source);
  const levels=['N1','N2','N3','N4','N5'].map((level,index)=>({level,title:`JPT ${level}`,order:index+1,marksPerQuestion:MARKS_BY_LEVEL[level]??questionMarksByLevel.get(level)??0,questionCount:questions.filter(q=>q.level===level).length,isComingSoon:!questions.some(q=>q.level===level),isActive:true}));
  const files=media.files.filter(f=>questions.some(q=>q.id===f.questionId));
  return {stage,revision:source.revision,questions,levels,files,counts:levels.map(l=>({level:l.level,questions:l.questionCount,imageAudio:questions.filter(q=>q.level===l.level&&q.imagePath&&q.audioPath).length,normal:questions.filter(q=>q.level===l.level&&!(q.imagePath&&q.audioPath)).length})),mediaBytes:files.reduce((n,f)=>n+f.bytes,0)};
}
function listFiles(root){return fs.existsSync(root)?fs.readdirSync(root,{withFileTypes:true}).flatMap(e=>e.isDirectory()?listFiles(path.join(root,e.name)):[path.join(root,e.name)]):[];}
function validatePublic(stage='pilot'){
  const release=validate(stage);
  const allowed=new Set(['ATTRIBUTION.txt','index.html',...release.files.map(f=>f.path.slice(1))]);
  const files=listFiles(PUBLIC_ROOT);
  for(const file of files){
    const relative=path.relative(PUBLIC_ROOT,file).replaceAll(path.sep,'/');
    if(!allowed.has(relative)||fs.lstatSync(file).isSymbolicLink())throw new Error(`Unexpected or unsafe Hosting file: ${relative}`);
    if(/private_source|source_material|\.docx$|\.xlsx$|\.zip$|paragraphs-private|credential|service.account/i.test(relative))throw new Error('Private source file would be exposed');
    const record=release.files.find(f=>f.path.slice(1)===relative);
    if(record&&sha256(fs.readFileSync(file))!==record.sha256)throw new Error(`Published media differs from original: ${relative}`);
  }
  for(const relative of allowed)if(!fs.existsSync(path.join(PUBLIC_ROOT,relative)))throw new Error(`Missing Hosting output: ${relative}`);
  return {...release,hostingFiles:files.length,hostingBytes:files.reduce((n,f)=>n+fs.statSync(f).size,0)};
}
module.exports={ROOT,PROJECT,SITE,MEDIA_BASE,MEDIA_ROOT,PUBLIC_ROOT,MARKS_BY_LEVEL,readJson,sha256,safeMediaFile,data,manifest,selected,validate,validatePublic,listFiles};
