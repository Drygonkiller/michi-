'use strict';
const {createHash} = require('node:crypto');
const {gunzipSync} = require('node:zlib');
const ID = /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$/;
const COPYRIGHT = new Set(['original','licensed','public-information-derived']);
const TYPES = new Set(['single','multiple','fill','ordering','matching','reading','image','audio','audioImage','conversation','timed','trueFalse','kanji','vocabulary','grammar','correction']);

/** Pure validator used by trusted publication and CLI; never trust client metadata. */
function validatePackage(compressed, manifest) {
  if (!Buffer.isBuffer(compressed)) throw new Error('Package must be bytes.');
  if (compressed.length > 32*1024*1024) throw new Error('Compressed package exceeds 32 MB.');
  if (!manifest || !/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$/.test(manifest.packageId || manifest.id || '')) throw new Error('Invalid package ID.');
  if(typeof manifest.title!=='string'||!manifest.title.trim()) throw new Error('Package title required.');
  if (!Number.isInteger(manifest.version) || manifest.version < 1) throw new Error('Version must be a positive integer.');
  const checksum = createHash('sha256').update(compressed).digest('hex');
  if (manifest.checksum && manifest.checksum !== checksum) throw new Error('Checksum does not match uploaded file.');
  let raw;
  try { raw = gunzipSync(compressed, {maxOutputLength: 96*1024*1024}); }
  catch { throw new Error('Invalid gzip or expanded package exceeds 96 MB.'); }
  let payload;
  try { payload = JSON.parse(raw.toString('utf8')); }
  catch { throw new Error('Package is not valid UTF-8 JSON.'); }
  if(!payload || Array.isArray(payload) || typeof payload!=='object') throw new Error('Package must be a JSON object containing questions.');
  const questions = payload.questions;
  if (!Array.isArray(questions) || questions.length < 1 || questions.length > 20000) throw new Error('Package requires 1–20,000 questions.');
  const ids = new Set();
  const fingerprints = new Set();
  const errors = [];
  const warnings = [];
  questions.forEach((q, i) => {
    if(!q || typeof q!=='object' || Array.isArray(q)) { errors.push(`Question ${i+1}: expected a JSON object`); return; }
    const id = q.id || q.questionId;
    const label = `Question ${i + 1} (${id || 'missing ID'})`;
    if (!ID.test(id || '')) errors.push(`${label}: invalid ID`);
    if (ids.has(id)) errors.push(`${label}: duplicate ID`);
    ids.add(id);
    for(const key of ['id','exam','category','type','prompt','copyrightStatus','reviewStatus']) {
      if(typeof q[key]!=='string'||!q[key].trim()) errors.push(`${label}: canonical ${key} required`);
    }
    if(q.isPublished!==true) errors.push(`${label}: question must be published`);
    if (!COPYRIGHT.has(q.copyrightStatus)) errors.push(`${label}: copyrightStatus is restricted or absent`);
    if (!['Approved','Published','approved','published'].includes(q.reviewStatus)) errors.push(`${label}: academic approval required`);
    if (!q.exam && !q.examType) errors.push(`${label}: exam is required`);
    if(!['jlpt','jpt','jft','ssw'].includes(q.exam)) errors.push(`${label}: unsupported exam`);
    if(q.exam==='jlpt'&&!['N5','N4','N3','N2','N1'].includes(q.level)) errors.push(`${label}: valid JLPT level required`);
    if(q.exam==='ssw'&&!q.fieldId) errors.push(`${label}: SSW fieldId required`);
    if(['jlpt','jpt','jft','ssw'].includes(manifest.exam) && q.exam!==manifest.exam) errors.push(`${label}: exam does not match manifest`);
    if(['N5','N4','N3','N2','N1'].includes(manifest.level) && q.level!==manifest.level) errors.push(`${label}: level does not match manifest`);
    const type=q.type || q.questionType;
    if (!q.category || !type) errors.push(`${label}: category and type required`);
    if (type && !TYPES.has(type)) errors.push(`${label}: unsupported question type`);
    const prompt = q.prompt || q.questionJapanese;
    if (!prompt || (typeof prompt === 'object' && !prompt.ja)) errors.push(`${label}: Japanese prompt required`);
    const options = q.options;
    const correct = q.correct ?? q.correctAnswer ?? q.correctAnswers;
    if(!Array.isArray(q.correctAnswers)||q.correctAnswers.some(a=>typeof a!=='string')) errors.push(`${label}: canonical correctAnswers string list required`);
    const answer = Array.isArray(correct) ? correct : (correct === undefined ? [] : [correct]);
    if (!Array.isArray(options) || options.length > 12 || (type!=='fill' && options.length < 2)) errors.push(`${label}: 2–12 options required (fill accepts no options)`);
    const optionIds=Array.isArray(options) ? options.map(o=>o.id) : [];
    if (optionIds.some(id=>typeof id!=='string' || !id) || new Set(optionIds).size!==optionIds.length) errors.push(`${label}: unique option IDs required`);
    if(Array.isArray(options) && options.some(o=>typeof o.text!=='string'||!o.text.trim())) errors.push(`${label}: option text required`);
    if(Array.isArray(options)) {
      const fingerprint=JSON.stringify([q.exam,q.level||'',q.fieldId||'',q.category,type,String(q.prompt||'').trim(),String(q.passage||'').trim(),options.map(o=>String(o.text||'').trim())]);
      if(fingerprints.has(fingerprint)) errors.push(`${label}: duplicate question content`);
      fingerprints.add(fingerprint);
    }
    if (answer.length < 1) errors.push(`${label}: answer required`);
    if(answer.some(a=>typeof a!=='string'||!a.trim())) errors.push(`${label}: answers must be nonempty strings`);
    if (type!=='fill' && answer.some(a => !optionIds.includes(a))) errors.push(`${label}: answer ID outside options`);
    if (!['multiple','ordering','matching','fill'].includes(type) && answer.length!==1) errors.push(`${label}: exactly one correct answer required`);
    if (['ordering','matching'].includes(type) && answer.length!==optionIds.length) errors.push(`${label}: every item requires an ordered match`);
    if (new Set(answer).size !== answer.length) errors.push(`${label}: duplicate answer index`);
    if (typeof q.explanations?.en!=='string'||!q.explanations.en.trim()) errors.push(`${label}: English explanation required`);
    for(const key of ['explanations','translations']) {
      if(q[key]!==undefined && (typeof q[key]!=='object'||Array.isArray(q[key])||q[key]===null||Object.values(q[key]).some(v=>typeof v!=='string'))) errors.push(`${label}: authored ${key} strings required`);
    }
    if(type==='reading'&&!q.passage?.trim()) errors.push(`${label}: reading passage required`);
    if(['audio','audioImage'].includes(type)&&!q.audioAsset) errors.push(`${label}: recorded audio required`);
    if(['image','audioImage'].includes(type)&&!q.imageAsset) errors.push(`${label}: image required`);
    if((q.estimatedTime??30)<1 ||(q.estimatedTime??30)>7200 ||(q.difficulty??1)<1 ||(q.difficulty??1)>5) errors.push(`${label}: invalid time/difficulty`);
    if(String(q.prompt||'').length>10000||String(q.passage||'').length>100000) errors.push(`${label}: text too large`);
    if (q.copyrightStatus === 'licensed' && !(q.sourceReference || q.source)) errors.push(`${label}: license reference required`);
    if (!q.searchTerms || q.searchTerms.length === 0) warnings.push(`${label}: searchTerms missing`);
    for (const key of ['audioAsset','imageAsset']) {
      if (q[key] && (!/^(assets\/(media|images)\/|media\/)[a-zA-Z0-9/_\-.]+$/.test(q[key]) || q[key].includes('..'))) errors.push(`${label}: ${key} must be packaged asset or trusted media path`);
    }
  });
  if (manifest.questionCount && manifest.questionCount !== questions.length) errors.push('Manifest questionCount does not match.');
  if (errors.length) throw Object.assign(new Error(`Publication blocked: ${errors.length} errors.`), {validationErrors: errors.slice(0,100)});
  return {checksum, fileSize: compressed.length, questionCount: questions.length, warnings, questions};
}

function cappedDailyScore(attempts) {
  const distinct = new Set(attempts.map(a => a.questionId).filter(id => ID.test(id || '')));
  return Math.min(200, distinct.size * 5);
}

function questionMembership(questions) {
  const chunks=Object.fromEntries(Array.from({length:256},(_,i)=>[i.toString(16).padStart(2,'0'),[]]));
  for(const question of questions) {
    const hash=createHash('sha256').update(question.id).digest('hex');
    chunks[hash.slice(0,2)].push(hash);
  }
  return chunks;
}

module.exports = {validatePackage, cappedDailyScore, questionMembership, ID};
