'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {data,manifest,validate,validatePublic,safeMediaFile,listFiles,PUBLIC_ROOT}=require('./jpt-content.cjs');
const clone=()=>structuredClone(data());
test('pilot is 11 per level, with9normal+2special and no advanced questions',()=>{const r=validate('pilot');assert.equal(r.questions.length,22);for(const level of ['N4','N5'])assert.deepEqual(r.counts.find(c=>c.level===level),{level,questions:11,imageAudio:2,normal:9});assert.deepEqual(r.levels.map(l=>l.level),['N1','N2','N3','N4','N5']);assert.ok(r.levels.slice(0,3).every(l=>l.isComingSoon&&l.questionCount===0));});
test('final is30original questions and six image/audio pairs',()=>{const r=validate('final');assert.equal(r.questions.length,30);assert.equal(r.files.length,12);assert.equal(r.mediaBytes,326885);});
test('star mismatch is rejected before upload',()=>{const d=clone();d.questions[0].hasStar=!d.questions[0].hasStar;assert.throws(()=>validate('pilot',d,manifest()),/Star\/level mismatch/);});
test('options and correctIndex are validated before upload',()=>{const d=clone();d.questions[0].options[0]=' ';assert.throws(()=>validate('pilot',d,manifest()),/four distinct/);const e=clone();e.questions[0].correctIndex=4;assert.throws(()=>validate('pilot',e,manifest()),/correctIndex/);});
test('duplicate question IDs and source positions are rejected',()=>{const d=clone();d.questions[1].id=d.questions[0].id;assert.throws(()=>validate('pilot',d,manifest()),/Duplicate/);const e=clone();e.questions[1].sourceQuestionNo=e.questions[0].sourceQuestionNo;assert.throws(()=>validate('pilot',e,manifest()),/Duplicate sourceTest/);});
test('uncleared source rights and missing media are rejected',()=>{const d=clone();d.questions[0].rightsStatus='restricted';assert.throws(()=>validate('pilot',d,manifest()),/Uncleared rights/);const e=clone();const q=e.questions.find(q=>q.imagePath);q.imagePath=q.imagePath.replace('.png','-missing.png');assert.throws(()=>validate('pilot',e,manifest()),/Missing generated media/);});
test('media path cannot escape the original-only Hosting tree',()=>{for(const p of ['/private_source/jpt/source.docx','../../google-services.json','/jpt/N5/images/../../secret.png'])assert.throws(()=>safeMediaFile(p),/Invalid public media path/);});
test('question type and marks match the canonical format before upload',()=>{
  const source=clone();
  assert.equal(source.schemaVersion,2);
  assert.ok(source.questions.every(q=>q.marksPerQuestion===(q.level==='N4'?3:2)));
  assert.ok(source.questions.filter(q=>q.questionType==='normal').every(q=>['reading','grammar'].includes(q.category)));
  assert.ok(source.questions.every(q=>['normal','imageAudio','listening'].includes(q.questionType)));
  source.questions[0].marksPerQuestion=2;
  assert.throws(()=>validate('pilot',source,manifest()),/Invalid marksPerQuestion/);
  const invalid=clone();
  invalid.questions[0].questionType='grammar';
  assert.throws(()=>validate('pilot',invalid,manifest()),/Invalid exam\/level\/type/);
});
test('staging exposes only complete pilot or final original media and credits',()=>{
  const stage=listFiles(PUBLIC_ROOT).length===10?'pilot':'final';
  const result=validatePublic(stage);
  assert.equal(result.hostingFiles,result.files.length+2);
});
