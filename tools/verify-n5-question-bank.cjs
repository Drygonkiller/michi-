'use strict';

// Independent read-back of the generated banks and their local source records.
// Usage: node tools/verify-n5-question-bank.cjs <OpenJLPT clone> <audio receipt> <report output>
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const [sourcePath, audioReceiptPath, reportPath] = process.argv.slice(2);
if (!sourcePath || !audioReceiptPath || !reportPath) {
  throw new Error('Provide the OpenJLPT clone path, audio receipt path, and report output path.');
}

const content = path.resolve(__dirname, '../content/jlpt/n5');
const source = path.resolve(sourcePath, 'data/json');
const sections = { vocabulary: [500, 'vocab'], kanji: [500, 'kanji'], listening: [250, 'listening'] };
const readJson = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/u, ''));
const hash = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const norm = text => String(text).normalize('NFKC').trim().toLowerCase();
const gloss = text => norm(text).replace(/^(?:to|a|an|the)\s+/u, '').replace(/[^\p{L}\p{N}]/gu, '');
const kana = text => norm(text).replace(/[.\s-]/gu, '').replace(/[ァ-ヶ]/gu, ch => String.fromCodePoint(ch.codePointAt(0) - 0x60));
const sentence = text => norm(text).replace(/[^\p{L}\p{N}]/gu, '');
const vocab = readJson(path.join(source, 'vocab/n5.json'));
const kanji = readJson(path.join(source, 'kanji/n5.json'));
const grammar = readJson(path.join(source, 'grammar/n5.json'));
const vocabById = new Map(vocab.map(row => [row.id, row]));
const kanjiById = new Map(kanji.map(row => [row.character, row]));
const grammarIds = new Set(grammar.map(row => row.id));
const authoredMeanings = new Set(fs.readFileSync(path.join(__dirname, 'n5-listening-sentences.txt'), 'utf8')
  .split(/\r?\n/u).filter(line => line.includes(' :: ') && !line.startsWith('#'))
  .map(line => line.split(' :: ')[1].trim()));
const examples = new Set();
for (const category of ['vocab', 'grammar']) {
  for (const level of ['n5', 'n4', 'n3', 'n2', 'n1']) {
    for (const entry of readJson(path.join(source, category, level + '.json'))) {
      for (const item of entry.examples || []) if (item.ja) examples.add(sentence(item.ja));
    }
  }
}
const receipt = readJson(audioReceiptPath);
const audioById = new Map(receipt.files.map(row => [row.id, row]));
const summary = { sourceVersion: readJson(path.join(source, 'meta.json')).version, sections: {}, failures: [] };

function auditVocabulary(question, answer, wrong, check) {
  const entry = vocabById.get(question.openjlpt_id);
  if (!entry) return check(false, 'Incorrect or unknown OpenJLPT vocabulary ID');
  const distractors = question.distractor_ids?.map(id => vocabById.get(id));
  if (distractors?.length !== 3 || distractors.some(row => !row || row === entry)) {
    return check(false, 'Distractor provenance must reference three other N5 words');
  }
  const readingSet = rows => new Set(rows.flatMap(row => [row.reading, ...(row.other_readings || [])].map(kana)));
  if (question.type === 'word_to_meaning') {
    check(entry.meanings.includes(answer), 'Correct meaning does not match the source');
    wrong.forEach((option, i) => {
      check(distractors[i].meanings.includes(option), 'English distractor does not match its N5 source');
      check(!entry.meanings.some(value => gloss(value) === gloss(option)), 'English distractor is another listed meaning');
    });
    check(question.prompt.includes(entry.word), 'Prompt does not show the referenced word');
  } else if (question.type === 'reading') {
    const spellings = new Set([entry.word, ...(entry.other_forms || [])]);
    const readings = readingSet(vocab.filter(row => [row.word, ...(row.other_forms || [])].some(form => spellings.has(form))));
    check(answer === entry.reading && question.prompt.includes(entry.word), 'Correct reading or written word does not match the source');
    wrong.forEach((option, i) => {
      check(distractors[i].reading === option && !readings.has(kana(option)), 'Reading distractor is invalid or a listed alternative reading');
    });
  } else if (question.type === 'meaning_to_word' || question.type === 'example_sentence') {
    check(answer === entry.word, 'Correct Japanese word does not match the source');
    if (question.type === 'meaning_to_word') {
      check(entry.meanings.some(value => question.prompt.includes(`“${value}”`)), 'Prompt meaning does not match the source');
    } else {
      const blank = question.example?.blanked_ja;
      const original = entry.examples?.find(row => row.tatoeba_id === question.example?.tatoeba_id);
      check(original && blank?.split('＿＿＿').length === 2 && blank.replace('＿＿＿', answer) === original.ja
        && original.en === question.example.english_hint && question.prompt.includes(blank), 'Sentence blank or English hint does not reproduce the cited source example');
    }
    wrong.forEach((option, i) => {
      check(distractors[i].word === option && !entry.other_forms?.includes(option), 'Wrong Japanese choice is not its source word or is an alternative spelling');
      check(!distractors[i].meanings.some(value => entry.meanings.some(correct => gloss(value) === gloss(correct))), 'Distractor shares a normalized source meaning');
    });
  } else {
    check(false, 'Unrecognized vocabulary question type');
  }
}

function auditKanji(question, answer, wrong, check) {
  const entry = kanjiById.get(question.openjlpt_id);
  if (!entry) return check(false, 'Incorrect or unknown N5 kanji character');
  const type = question.type;
  if (type === 'meaning' || type === 'onyomi' || type === 'kunyomi') {
    const field = type === 'meaning' ? 'meanings' : type;
    const compare = type === 'meaning' ? gloss : kana;
    const accepted = type === 'meaning' ? entry.meanings : [...entry.onyomi, ...entry.kunyomi, ...(entry.nanori || [])];
    check(entry[field].some(value => compare(value) === compare(answer)), 'Kanji answer does not match the listed source meaning or reading');
    check(question.prompt.includes(entry.character), 'Prompt omits the source kanji');
    wrong.forEach((option, i) => {
      const other = kanjiById.get(question.distractor_ids?.[i]);
      check(other?.[field].some(value => compare(value) === compare(option)), 'Kanji distractor does not match its N5 source');
      check(!accepted.some(value => compare(value) === compare(option)), 'Kanji distractor is another listed answer');
    });
  } else if (type === 'word_using_kanji' || type === 'reading_in_word') {
    const word = vocabById.get(question.source_vocab_id);
    const field = type === 'word_using_kanji' ? 'word' : 'reading';
    if (!word) return check(false, 'Kanji word ID does not match the N5 word list');
    check(entry.words?.includes(word.word) && word.word.includes(entry.character) && word[field] === answer, 'Correct word or reading does not match the N5 sources');
    const readings = [word.reading, ...(word.other_readings || [])].map(kana);
    wrong.forEach((option, i) => {
      check(vocabById.get(question.distractor_ids?.[i])?.[field] === option, 'Word distractor does not match its N5 source');
      check(type === 'word_using_kanji' ? !option.includes(entry.character) : !readings.includes(kana(option)), 'Word distractor is another valid answer');
    });
  } else {
    check(false, 'Unrecognized kanji question type');
  }
}

function auditListening(question, answer, check) {
  const spoken = question.japaneseText || '';
  const script = question.ttsText || spoken;
  check(question.source === 'original' && question.type === 'sentence_meaning', 'Listening type or source is inconsistent');
  check(spoken.length >= 5 && /[。！？]$/u.test(spoken), 'Japanese listening sentence is missing, too short, or unfinished');
  check(!examples.has(sentence(spoken)), 'Japanese listening script duplicates an OpenJLPT example');
  check(authoredMeanings.has(answer) && question.explanation === `${spoken} — ${answer}`, 'Correct answer or explanation differs from the authored bilingual key');
  check(Array.isArray(question.vocabularyIds) && question.vocabularyIds.length > 0
    && question.vocabularyIds.every(id => vocabById.has(id)), 'Unknown N5 vocabulary references in listening');
  check(Array.isArray(question.grammarIds) && question.grammarIds.length > 0
    && question.grammarIds.every(id => grammarIds.has(id)), 'Unknown N5 grammar references in listening');
  const record = audioById.get(question.id);
  const relative = `audio/${question.id}.mp3`;
  const target = path.join(content, relative);
  check(question.audioPath === relative, 'Audio path differs from question ID');
  check(question.audioStatus === 'ready' && record?.audioDurationSeconds > 0 && fs.existsSync(target), 'Audio missing or not marked ready after decoding');
  if (!record || !fs.existsSync(target)) return;
  const encoded = fs.readFileSync(target);
  check(record.audioSha256 === hash(encoded) && record.audioSha256 === question.audioSha256
    && record.audioScriptSha256 === hash(Buffer.from(script, 'utf8')) && record.audioScriptSha256 === question.audioScriptSha256
    && question.audioDurationSeconds === record.audioDurationSeconds
    && question.audioBytes === encoded.length && record.audioBytes === encoded.length
    && record.channels === 1 && record.sampleRateHz === 24000, 'Audio file, script hash, or verified decode metadata does not match');
}

const ids = new Set();
for (const [section, [target, idPrefix]] of Object.entries(sections)) {
  const file = path.join(content, section + '.json');
  const entries = readJson(file);
  if (!Array.isArray(entries)) throw new Error(`Expected a question array in ${file}`);
  const stats = {
    target, generated: entries.length, sha256: hash(fs.readFileSync(file)),
    typeCounts: {}, correctPositions: [0, 0, 0, 0], sourceRecords: 0,
  };
  const promptAndAnswer = new Set();
  const seenSourceRecords = new Set();
  const spokenScripts = new Set();
  if (entries.length !== target) summary.failures.push({ id: section, issue: `Expected ${target} questions; found ${entries.length}` });
  for (const [index, question] of entries.entries()) {
    const check = (pass, issue) => { if (!pass) summary.failures.push({ id: question.id || `${section}:${index}`, issue }); };
    check(question.id === `jlpt-n5-${idPrefix}-${String(index + 1).padStart(3, '0')}` && !ids.has(question.id), 'Invalid, unordered or duplicate question ID');
    ids.add(question.id);
    check(question.level === 'N5' && question.section === section, 'Unexpected section or level');
    check(typeof question.prompt === 'string' && question.prompt.trim().length >= 8 && /[.!?。！？]$/u.test(question.prompt.trim()), 'Question prompt is empty, too short, or unfinished');
    check(typeof question.explanation === 'string' && question.explanation.trim().length > 0, 'Missing answer explanation');
    const validOptions = Array.isArray(question.options) && question.options.length === 4
      && question.options.every(option => typeof option === 'string' && option.trim());
    check(validOptions, 'Expected four nonempty string options');
    const validIndex = Number.isInteger(question.correctIndex) && question.correctIndex >= 0 && question.correctIndex <= 3;
    check(validIndex, 'Answer index must be an integer from 0 to 3');
    if (!validOptions || !validIndex) continue;
    check(new Set(question.options.map(norm)).size === 4, 'Repeated normalized options');
    stats.correctPositions[question.correctIndex]++;
    stats.typeCounts[question.type] = (stats.typeCounts[question.type] || 0) + 1;
    const answer = question.options[question.correctIndex];
    const wrong = question.options.filter((_, i) => i !== question.correctIndex);
    const key = JSON.stringify([norm(question.prompt), section === 'listening' ? sentence(question.japaneseText || '') : null, norm(answer)]);
    check(!promptAndAnswer.has(key), 'Repeated question text and correct answer');
    promptAndAnswer.add(key);
    if (section === 'listening') {
      const scriptKey = sentence(question.japaneseText || '');
      check(!spokenScripts.has(scriptKey), 'Repeated Japanese listening sentence');
      spokenScripts.add(scriptKey);
      auditListening(question, answer, check);
    } else {
      check(question.source === 'OpenJLPT' && typeof question.openjlpt_id === 'string', 'Missing OpenJLPT provenance');
      if (section === 'vocabulary') {
        check(!seenSourceRecords.has(question.openjlpt_id), 'Vocabulary target word is reused');
        auditVocabulary(question, answer, wrong, check);
      } else {
        auditKanji(question, answer, wrong, check);
      }
      seenSourceRecords.add(question.openjlpt_id);
    }
  }
  stats.sourceRecords = section === 'listening' ? spokenScripts.size : seenSourceRecords.size;
  summary.sections[section] = stats;
}

if (summary.sections.kanji.sourceRecords !== kanjiById.size) {
  summary.failures.push({ id: 'kanji', issue: 'Kanji coverage does not include every N5 character' });
}
if (receipt.failures.length || receipt.audioFilesVerified !== sections.listening[0] || audioById.size !== sections.listening[0]) {
  summary.failures.push({ id: 'listening', issue: 'The independent MP3 decode receipt does not verify every listening question' });
}
summary.localSourceCounts = { vocabulary: vocab.length, kanji: kanji.length, grammar: grammar.length };
summary.checkedExistingExamples = examples.size;
fs.mkdirSync(path.dirname(path.resolve(reportPath)), { recursive: true });
fs.writeFileSync(reportPath, JSON.stringify(summary, null, 2) + '\n');
console.log(JSON.stringify(summary));
if (summary.failures.length) process.exitCode = 1;
