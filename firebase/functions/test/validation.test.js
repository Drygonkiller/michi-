'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {gzipSync}=require('node:zlib');
const {validatePackage,cappedDailyScore,questionMembership}=require('../validation');
const base=()=>({id:'q1',exam:'jlpt',level:'N5',category:'grammar',type:'single',prompt:'私は学生です。',options:[{id:'a',text:'です'},{id:'b',text:'ます'}],correctAnswers:['a'],explanations:{en:'です marks a polite statement.'},reviewStatus:'approved',copyrightStatus:'original',isPublished:true});
const manifest={id:'pack',title:'Original reviewed questions',version:1};
const pack=questions=>gzipSync(Buffer.from(JSON.stringify({questions})));
test('original reviewed pack validates and calculates compressed checksum',()=>{
  const result=validatePackage(pack([base()]),manifest);
  assert.equal(result.questionCount,1);assert.match(result.checksum,/^[a-f0-9]{64}$/);
});
test('restricted and external-link-only playable content cannot publish',()=>{
  for(const copyrightStatus of ['restricted','external-link-only']) assert.throws(()=>validatePackage(pack([{...base(),copyrightStatus}]),manifest),/Publication blocked/);
});
test('draft package cannot bypass academic approval',()=>assert.throws(()=>validatePackage(pack([{...base(),reviewStatus:'draft'}]),manifest),/Publication blocked/));
test('duplicate IDs and invalid answers block entire pack',()=>{
  assert.throws(()=>validatePackage(pack([base(),base()]),manifest),/Publication blocked/);
  assert.throws(()=>validatePackage(pack([{...base(),correctAnswers:['z']}]),manifest),/Publication blocked/);
});
test('licensed content requires a license/source record',()=>assert.throws(()=>validatePackage(pack([{...base(),copyrightStatus:'licensed'}]),manifest),/Publication blocked/));
test('fill answers and ordered items follow mobile scoring semantics',()=>{
  assert.equal(validatePackage(pack([{...base(),type:'fill',options:[],correctAnswers:['です','である']}]),manifest).questionCount,1);
  assert.equal(validatePackage(pack([{...base(),type:'ordering',correctAnswers:['b','a']}]),manifest).questionCount,1);
  assert.throws(()=>validatePackage(pack([{...base(),type:'ordering',correctAnswers:['a']}]),manifest),/Publication blocked/);
});
test('checksum mismatch and corrupt gzip are rejected',()=>{
  assert.throws(()=>validatePackage(pack([base()]),{...manifest,checksum:'wrong'}),/Checksum/);
  assert.throws(()=>validatePackage(Buffer.from('bad'),manifest),/Invalid gzip/);
});
test('daily score uses distinct questions and cannot exceed 200',()=>{
  assert.equal(cappedDailyScore(Array(100).fill({questionId:'q1'})),5);
  assert.equal(cappedDailyScore(Array.from({length:500},(_,i)=>({questionId:`q${i}`}))),200);
  assert.equal(cappedDailyScore([{questionId:'../../../admin'}]),0);
});
test('publication creates bounded private membership buckets for legitimate question IDs',()=>{
  const chunks=questionMembership([base(),{...base(),id:'q2'}]);
  assert.equal(Object.keys(chunks).length,256);
  assert.equal(Object.values(chunks).flat().length,2);
  for(const [prefix,hashes] of Object.entries(chunks)) for(const hash of hashes) assert.equal(hash.slice(0,2),prefix);
});
