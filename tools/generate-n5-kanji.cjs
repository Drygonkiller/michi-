#!/usr/bin/env node
'use strict';

// Builds locally reviewed N5 kanji drills from the pinned OpenJLPT checkout.
const { createHash } = require('node:crypto');
const { mkdirSync, readFileSync, writeFileSync } = require('node:fs');
const path = require('node:path');

const projectRoot = path.resolve(__dirname, '..');
const sourceRoot = path.resolve(projectRoot, '../openjlpt-source/data/json');
const kanji = readJson(path.join(sourceRoot, 'kanji/n5.json'));
const vocabulary = readJson(path.join(sourceRoot, 'vocab/n5.json'));
const kanjiByCharacter = new Map(kanji.map(entry => [entry.character, entry]));
const vocabularyById = new Map(vocabulary.map(entry => [entry.id, entry]));

const level = 'N5';
const wantedCount = 500;
const han = /\p{Script=Han}/u;
const katakana = /^[ァ-ヺー]+$/u;
const hiragana = /^[ぁ-ゖー]+$/u;
const enabledTypes = new Set(['meaning', 'onyomi', 'kunyomi', 'word_using_kanji', 'reading_in_word']);

// Choose clearer N5 senses already present in the dictionary record.
const preferredMeaning = {
  出: 'go out', 行: 'journey', 中: 'middle', 分: 'segment',
  川: 'river', 学: 'study', 校: 'school', 語: 'language',
  話: 'talk', 天: 'sky', 先: 'ahead',
  男: 'male', 貼: 'paste', 無: 'none',
};

const preferredKunyomi = {
  一: 'ひと.つ', 二: 'ふた.つ', 三: 'みっ.つ', 四: 'よっ.つ',
  五: 'いつ.つ', 六: 'むっ.つ', 七: 'なな.つ', 八: 'やっ.つ',
  九: 'ここの.つ', 入: 'はい.る', 食: 'た.べる', 白: 'しろ', 語: 'かた.る',
};

// Gloss overlap can exist without verbatim equality. Do not put these closely
// related dictionary records together, even when their displayed glosses differ.
const overlappingMeaningGroups = [
  '日月年時分間午今毎半',
  '前後先上下中間右左',
  '人大長高小丈',
  '国本日西土',
  '人子男女母父友',
  '出行入来',
  '話書語聞読名見',
  '学校',
  '気電天水雨火',
  '無休',
  '半中分',
];
const numbers = '一二三四五六七八九十百千万';
const directions = '東西南北';

// These source spellings are deliberately not used as full-word reading
// prompts. They have common alternative readings, a misleading signed gloss,
// or an English hint that does not identify one pronunciation clearly.
const excludedReadingPrompts = new Set([
  '一日', '一月', '四日', '半分', '九', '四', '七', '十', '何', '毎月', '毎年',
  '上', '下', '中', '後', '先', '本', '人', '男', '女', '前', '土', '間', '行く',
]);

function readJson(file) {
  return JSON.parse(readFileSync(file, 'utf8'));
}

function rank(key) {
  return createHash('sha256').update(key).digest('hex');
}

function normalizeGloss(value) {
  return value.normalize('NFKC').toLowerCase().trim().replace(/^to\s+/u, '').replace(/[^\p{L}\p{N}]/gu, '');
}

function normalizedReading(value) {
  return value.normalize('NFKC').replace(/[.\s-]/g, '').replace(/[ァ-ヶ]/g, letter => String.fromCodePoint(letter.codePointAt(0) - 0x60));
}

function shownKunyomi(raw) {
  return raw.replace('.', '');
}

function uniqueInOrder(items, key) {
  const seen = new Set();
  return items.filter(item => {
    const id = key(item);
    if (seen.has(id)) return false;
    seen.add(id);
    return true;
  });
}

function byPreference(items, key, score, identity) {
  return items
    .map(item => ({ item, score: score(item), tie: rank(`${key}|${identity(item)}`) }))
    .sort((a, b) => b.score - a.score || a.tie.localeCompare(b.tie))
    .map(ranked => ranked.item);
}

function compareReadings(first, second) {
  const a = [...normalizedReading(first)];
  const b = [...normalizedReading(second)];
  return (a.length === b.length ? 6 : -Math.abs(a.length - b.length) * 3)
    + (a[0] === b[0] ? 9 : 0)
    + (a.at(-1) === b.at(-1) ? 3 : 0)
    + a.filter(letter => b.includes(letter)).length;
}

function checkedDistractors(candidates, key, score, identity, optionText = candidate => candidate.text) {
  const chosen = uniqueInOrder(byPreference(candidates, key, score, identity), optionText).slice(0, 3);
  if (chosen.length !== 3) throw new Error(`Only ${chosen.length} distractors for ${key}`);
  return chosen;
}

function meaningsOverlap(a, b) {
  if (overlappingMeaningGroups.some(group => group.includes(a.character) && group.includes(b.character))) return true;
  const allowed = new Set(a.meanings.map(normalizeGloss));
  return b.meanings.some(gloss => allowed.has(normalizeGloss(gloss)));
}

function glossary(entry) {
  const selected = preferredMeaning[entry.character] ?? entry.meanings[0];
  if (!entry.meanings.includes(selected)) throw new Error(`Meaning must be in the source for ${entry.character}`);
  return selected;
}

function makeMeaning(entry) {
  const correct = { text: glossary(entry), sourceId: entry.character };
  const category = numbers.includes(entry.character) ? numbers : directions.includes(entry.character) ? directions : null;
  const distractors = checkedDistractors(
    kanji.filter(other => other !== entry && !meaningsOverlap(entry, other))
      .map(other => ({ text: glossary(other), sourceId: other.character })),
    `meaning|${entry.character}`,
    candidate => Number(Boolean(category?.includes(candidate.sourceId))) * 20,
    candidate => candidate.sourceId,
  );
  return {
    entry, type: 'meaning', correct, distractors,
    prompt: `Which English meaning is listed for 「${entry.character}」?`,
    explanation: `「${entry.character}」 can mean “${correct.text}.”`,
  };
}

function makeSingleReading(entry, type) {
  const isOnyomi = type === 'onyomi';
  const label = isOnyomi ? 'on’yomi' : 'kun’yomi';
  const rawOptions = isOnyomi
    ? entry.onyomi.filter(reading => katakana.test(reading))
    : entry.kunyomi.filter(reading => hiragana.test(shownKunyomi(reading)));
  if (!rawOptions.length) return null;

  const preferred = !isOnyomi && preferredKunyomi[entry.character];
  const raw = preferred && rawOptions.includes(preferred) ? preferred : rawOptions[0];
  const correct = { text: isOnyomi ? raw : shownKunyomi(raw), sourceId: entry.character };
  const accepted = new Set([...entry.onyomi, ...entry.kunyomi, ...(entry.nanori ?? [])].map(normalizedReading));
  const candidates = [];
  for (const other of kanji) {
    if (other === entry) continue;
    for (const otherRaw of other[type]) {
      const text = isOnyomi ? otherRaw : shownKunyomi(otherRaw);
      if (!(isOnyomi ? katakana : hiragana).test(text) || accepted.has(normalizedReading(text))) continue;
      candidates.push({ text, sourceId: other.character });
    }
  }
  return {
    entry, type, correct,
    distractors: checkedDistractors(candidates, `${type}|${entry.character}`,
      item => compareReadings(correct.text, item.text), item => `${item.sourceId}|${item.text}`),
    prompt: `Which ${label} is listed for 「${entry.character}」?`,
    explanation: `「${correct.text}」 is a listed ${label} of 「${entry.character}」.`,
    source_reading: raw,
  };
}

function associatedWords(entry) {
  // Require the canonical written word in both source files.
  return vocabulary.filter(word => word.word.includes(entry.character) && entry.words?.includes(word.word));
}

function associateDistinctWords() {
  const wordByCharacter = new Map();
  const ownerByWordId = new Map();
  const candidates = new Map(kanji.map(entry => [entry.character, byPreference(
    associatedWords(entry), `associate|${entry.character}`,
    word => (word.word === entry.character ? -8 : 0) + Number(word.word.length === 2) * 4,
    word => word.id,
  )]));
  function assign(character, visited) {
    for (const word of candidates.get(character)) {
      if (visited.has(word.id)) continue;
      visited.add(word.id);
      const owner = ownerByWordId.get(word.id);
      if (owner && !assign(owner, visited)) continue;
      ownerByWordId.set(word.id, character);
      wordByCharacter.set(character, word);
      return true;
    }
    return false;
  }
  for (const entry of kanji) assign(entry.character, new Set());
  return wordByCharacter;
}

function makeWordUsingKanji(entry, word) {
  const correct = { text: word.word, sourceId: word.id };
  const sameWordPart = [...word.word].filter(letter => han.test(letter) && letter !== entry.character);
  const candidates = vocabulary.filter(other => han.test(other.word)
    && ![other.word, ...(other.other_forms ?? [])].some(form => form.includes(entry.character)))
    .map(other => ({ text: other.word, sourceId: other.id }));
  return {
    entry, type: 'word_using_kanji', correct,
    distractors: checkedDistractors(candidates, `word|${entry.character}`,
      item => sameWordPart.filter(letter => item.text.includes(letter)).length * 10
        - Math.abs(word.word.length - item.text.length) * 3, item => item.sourceId),
    prompt: `Which written word contains the kanji 「${entry.character}」?`,
    explanation: `「${word.word}」 contains 「${entry.character}」 and is read 「${word.reading}」.`,
    source_vocab_id: word.id,
  };
}

function makeWordReading(entry, word) {
  const correct = { text: word.reading, sourceId: word.id };
  const allForms = new Set([word.word, ...(word.other_forms ?? [])]);
  const accepted = new Set([word.reading, ...(word.other_readings ?? [])].map(normalizedReading));
  for (const other of vocabulary) {
    if ([other.word, ...(other.other_forms ?? [])].some(form => allForms.has(form))) {
      for (const reading of [other.reading, ...(other.other_readings ?? [])]) accepted.add(normalizedReading(reading));
    }
  }
  const candidates = vocabulary.filter(other => !allForms.has(other.word)
    && hiragana.test(other.reading)
    && !accepted.has(normalizedReading(other.reading))
    && !other.word.includes(entry.character))
    .map(other => ({ text: other.reading, sourceId: other.id }));
  const hint = word.meanings[0];
  return {
    entry, type: 'reading_in_word', correct,
    distractors: checkedDistractors(candidates, `reading|${word.id}`,
      item => compareReadings(correct.text, item.text), item => item.sourceId),
    prompt: `How do you read the whole word 「${word.word}」 (“${hint}”)?`,
    explanation: `「${word.word}」 is read 「${word.reading}」 and means “${hint}.”`,
    source_vocab_id: word.id,
  };
}

function emitQuestion(draft, offset, correctIndex) {
  const { entry, correct, distractors, type, prompt, explanation, ...evidence } = draft;
  const id = `jlpt-n5-kanji-${String(offset + 1).padStart(3, '0')}`;
  const wrongOptions = byPreference(distractors, id, () => 0, item => item.text);
  const options = wrongOptions.map(item => item.text);
  options.splice(correctIndex, 0, correct.text);
  return {
    id, level, section: 'kanji', type, prompt, options, correctIndex,
    source: 'OpenJLPT', openjlpt_id: entry.character, explanation,
    ...evidence, distractor_ids: wrongOptions.map(item => item.sourceId),
  };
}

function validate(questions) {
  const failures = [];
  const seen = new Set();
  const characters = new Set();
  const typeCounts = {};
  const answerPositions = [0, 0, 0, 0];
  for (const question of questions) {
    const entry = kanjiByCharacter.get(question.openjlpt_id);
    const word = question.source_vocab_id ? vocabularyById.get(question.source_vocab_id) : null;
    const correct = question.options[question.correctIndex];
    const check = (condition, message) => { if (!condition) failures.push({ id: question.id, message }); };
    check(entry?.level === level && question.level === level && question.section === 'kanji'
      && enabledTypes.has(question.type) && question.source === 'OpenJLPT', 'Invalid level, type or source.');
    check(question.options.length === 4 && question.options.every(option => typeof option === 'string' && option.trim())
      && new Set(question.options.map(option => option.normalize('NFKC').trim())).size === 4, 'Options must be nonempty and distinct.');
    check(Number.isInteger(question.correctIndex) && question.correctIndex >= 0 && question.correctIndex <= 3, 'Invalid answer index.');
    check(question.prompt.trim() && question.prompt.endsWith('?') && question.explanation.trim(), 'Incomplete prompt or explanation.');
    const contentKey = `${question.prompt}\t${correct}`;
    check(!seen.has(contentKey), 'Question and answer are repeated.');
    seen.add(contentKey);
    if (!entry) continue;
    const wrongOptions = question.options.filter((_, index) => index !== question.correctIndex);
    if (question.type === 'meaning') {
      check(entry.meanings.includes(correct), 'Correct meaning is absent from the source.');
      for (const [index, sourceId] of question.distractor_ids.entries()) {
        const other = kanjiByCharacter.get(sourceId);
        check(other?.meanings.includes(wrongOptions[index]) && !meaningsOverlap(entry, other), 'Invalid or overlapping distractor meaning.');
      }
    } else if (question.type === 'onyomi' || question.type === 'kunyomi') {
      const script = question.type === 'onyomi' ? katakana : hiragana;
      const normalizedCorrect = question.type === 'onyomi' ? question.source_reading : shownKunyomi(question.source_reading);
      const accepted = new Set([...entry.onyomi, ...entry.kunyomi, ...(entry.nanori ?? [])].map(normalizedReading));
      check(entry[question.type].includes(question.source_reading) && normalizedCorrect === correct
        && question.options.every(option => script.test(option)), 'Reading or kana does not match the source.');
      for (const [index, sourceId] of question.distractor_ids.entries()) {
        const other = kanjiByCharacter.get(sourceId);
        check(other?.[question.type].some(raw => normalizedReading(raw) === normalizedReading(wrongOptions[index]))
          && !accepted.has(normalizedReading(wrongOptions[index])), 'Invalid distractor or another accepted reading.');
      }
    } else {
      check(word?.level === level && word.word.includes(entry.character) && entry.words?.includes(word.word), 'Word must link both N5 source entries.');
      check(correct === (question.type === 'word_using_kanji' ? word?.word : word?.reading), 'Correct option differs from source vocabulary.');
      const accepted = new Set([word?.reading, ...(word?.other_readings ?? [])].filter(Boolean).map(normalizedReading));
      for (const [index, sourceId] of question.distractor_ids.entries()) {
        const other = vocabularyById.get(sourceId);
        check(other?.level === level && (question.type === 'word_using_kanji'
          ? other.word === wrongOptions[index] && ![other.word, ...(other.other_forms ?? [])].some(form => form.includes(entry.character))
          : other.reading === wrongOptions[index] && !accepted.has(normalizedReading(other.reading))), 'Invalid word choice or additional accepted answer.');
      }
    }
    characters.add(entry.character);
    typeCounts[question.type] = (typeCounts[question.type] ?? 0) + 1;
    answerPositions[question.correctIndex]++;
  }
  return { count: questions.length, distinctKanji: characters.size, typeCounts, answerPositions, failures };
}

function build() {
  const wordsForKanji = associateDistinctWords();
  const questions = [];
  for (const entry of kanji) {
    questions.push(makeMeaning(entry));
    for (const type of ['onyomi', 'kunyomi']) {
      const item = makeSingleReading(entry, type);
      if (item) questions.push(item);
    }
    const associated = wordsForKanji.get(entry.character);
    if (associated) questions.push(makeWordUsingKanji(entry, associated));
  }

  const readingCandidates = [];
  for (const word of vocabulary) {
    if (excludedReadingPrompts.has(word.word) || !hiragana.test(word.reading)) continue;
    const associations = [...word.word].filter(character => kanjiByCharacter.get(character)?.words?.includes(word.word));
    if (associations.length) readingCandidates.push({ word, associations: [...new Set(associations)] });
  }
  const needed = wantedCount - questions.length;
  const typesByCharacter = new Map(kanji.map(entry => [entry.character, 0]));
  const chosen = [];
  while (readingCandidates.length && chosen.length < needed) {
    const sorted = byPreference(readingCandidates, 'readings',
      candidate => -Math.min(...candidate.associations.map(character => typesByCharacter.get(character))),
      candidate => candidate.word.id);
    const candidate = sorted[0];
    readingCandidates.splice(readingCandidates.indexOf(candidate), 1);
    const character = [...candidate.associations].sort((a, b) => typesByCharacter.get(a) - typesByCharacter.get(b))[0];
    typesByCharacter.set(character, typesByCharacter.get(character) + 1);
    chosen.push(makeWordReading(kanjiByCharacter.get(character), candidate.word));
  }
  const mixed = byPreference([...questions, ...chosen], 'n5-kanji-order', () => 0,
    question => `${question.type}|${question.entry.character}|${question.source_vocab_id ?? ''}`);
  const answerPositions = byPreference(mixed.map((_, index) => index),
    'n5-kanji-answer-positions', () => 0, index => index).map(index => index % 4);
  return mixed.map((draft, index) => emitQuestion(draft, index, answerPositions[index]));
}

const questions = build();
const qa = validate(questions);
if (qa.failures.length || qa.distinctKanji !== kanji.length) {
  throw new Error(`Kanji validation failed: ${JSON.stringify(qa)}`);
}
const output = path.join(projectRoot, 'content/jlpt/n5/kanji.json');
const evidenceFile = path.resolve(projectRoot, '../jlpt-n5-qa/kanji.json');
for (const file of [output, evidenceFile]) mkdirSync(path.dirname(file), { recursive: true });
writeFileSync(output, JSON.stringify(questions, null, 2) + '\n');
writeFileSync(evidenceFile, JSON.stringify({
  ...qa, target: wantedCount,
  noListedKunyomi: kanji.filter(entry => !entry.kunyomi.length).map(entry => entry.character),
  noCanonicalN5WordOverlap: kanji.filter(entry => !associatedWords(entry).length).map(entry => entry.character),
  excludedAmbiguousReadingPrompts: [...excludedReadingPrompts],
  attribution: 'OpenJLPT 0.3.0 (CC BY-SA 4.0); original English prompts with source-derived options',
}, null, 2) + '\n');
console.log(JSON.stringify(qa));
