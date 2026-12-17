'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');

const courses = ['jlpt/n5', 'jlpt/n4', 'jlpt/n3', 'jlpt/n2', 'jlpt/n1', 'jft', 'ssw', 'jpt'];
const root = path.resolve(__dirname, '..');
const sourceRef = process.argv[process.argv.indexOf('--source-ref') + 1];
assert(process.argv.includes('--source-ref') && /^[a-f0-9]{7,40}$/.test(sourceRef),
  'Pass --source-ref with the original bank commit hash.');
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const normalize = text => text.normalize('NFKC').toLowerCase().trim().replace(/^to /, '');
const japanese = text => /[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]/u.test(text)
  && !/[A-Za-zＡ-Ｚａ-ｚ]/u.test(text);
const rank = text => crypto.createHash('sha256').update(text).digest('hex');
function assert(value, message) {
  if (!value) throw new Error(message);
}
function target(row) {
  const word = row.prompt.match(/^Choose an English meaning for (.+)（.+）\.$/u);
  return word?.[1] ?? row.kanji ?? row.kanji_id ?? row.openjlpt_id
    ?? row.prompt.match(/「([^」]+)」/u)?.[1];
}
function promptMeaning(row) {
  return row.prompt.match(/[“"]([^”"]+)[”"]/u)?.[1];
}
function chooseOptions(row, correct, meaning, candidates, meanings, signatures, partsOfSpeech) {
  const known = meanings.get(correct) ?? new Set([normalize(meaning)]);
  const eligible = [...candidates].filter(word => word !== correct && japanese(word)
    && ![...(meanings.get(word) ?? [])].some(gloss => known.has(gloss)));
  // Match common adjective/verb endings when source part-of-speech is absent.
  const wordClass = word => partsOfSpeech.get(word)?.join('|') ?? (/[うくぐすつぬぶむる]$/u.test(word) ? 'verb'
    : /い$/u.test(word) ? 'adjective' : 'other');
  for (let trial = 0; trial < 20; trial++) {
    const choices = eligible.map(word => ({ word, key: rank(row.id + '|' + trial + '|' + word) }))
      .sort((a, b) => Number(wordClass(b.word) === wordClass(correct))
        - Number(wordClass(a.word) === wordClass(correct)) || a.key.localeCompare(b.key))
      .slice(0, 3).map(item => item.word);
    assert(choices.length === 3, 'Too few Japanese distractors for ' + row.id);
    choices.splice(row.correctIndex, 0, correct);
    const signature = row.prompt + '|' + [...choices].sort().join('|');
    if (!signatures.has(signature)) {
      signatures.add(signature);
      return choices;
    }
  }
  throw new Error('Cannot make a distinct question for ' + row.id);
}

const report = [];
for (const course of courses) {
  for (const section of ['vocabulary', 'kanji']) {
    const file = path.join(root, 'content', course, section + '.json');
    const rows = JSON.parse(execFileSync('git', ['show', sourceRef + ':content/' + course + '/' + section + '.json'],
      { cwd: root, maxBuffer: 4 * 1024 * 1024 }).toString());
    const oldType = section === 'vocabulary' ? 'word_to_meaning' : 'meaning';
    const newType = section === 'vocabulary' ? 'meaning_to_word' : 'meaning_to_kanji';
    const candidates = new Set();
    const meanings = new Map();
    const partsOfSpeech = new Map();
    function add(word, gloss) {
      if (!word || !japanese(word)) return;
      candidates.add(word);
      if (!meanings.has(word)) meanings.set(word, new Set());
      if (gloss) meanings.get(word).add(normalize(gloss));
    }
    for (const row of rows) {
      if (row.type === oldType) add(target(row), row.options[row.correctIndex]);
      if (section === 'kanji') add(target(row));
      if (section === 'vocabulary' && row.type === 'meaning_to_word') {
        add(row.options[row.correctIndex], promptMeaning(row));
      }
      if (section === 'vocabulary' && row.type !== oldType && row.type !== 'reading') {
        for (const word of row.options) add(word);
      }
    }
    if (section === 'vocabulary' && course.startsWith('jlpt/')) {
      const sourceFile = path.resolve(root, '../openjlpt-source/data/json/vocab', course.split('/')[1] + '.json');
      for (const word of read(sourceFile)) {
        if (!candidates.has(word.word)) continue;
        partsOfSpeech.set(word.word, word.pos ?? []);
        for (const meaning of word.meanings) meanings.get(word.word).add(normalize(meaning));
      }
    }
    const signatures = new Set(rows.filter(row => row.type !== oldType)
      .map(row => row.prompt + '|' + [...row.options].sort().join('|')));
    let flipped = 0;
    const output = rows.map(row => {
      if (row.type !== oldType) return row;
      const correct = target(row);
      const meaning = row.options[row.correctIndex];
      assert(correct && japanese(correct), 'Invalid target for ' + row.id);
      const next = {
        ...row,
        type: newType,
        prompt: 'Choose the ' + (section === 'vocabulary' ? 'Japanese word' : 'kanji')
          + ' for "' + meaning + '".',
      };
      next.options = chooseOptions(next, correct, meaning, candidates, meanings, signatures, partsOfSpeech);
      delete next.distractor_ids;
      next.distractor_words = next.options.filter((_, index) => index !== next.correctIndex);
      flipped++;
      return next;
    });
    assert(flipped === (section === 'vocabulary' ? 125
      : ({ 'jlpt/n5': 84, 'jlpt/n4': 131, 'jlpt/n3': 290, 'jlpt/n2': 300, 'jlpt/n1': 150, jft: 130, ssw: 100, jpt: 150 })[course]),
    'Unexpected starting format count for ' + course + '/' + section);
    assert(output.length === 500 && output.every(row => row.options.length === 4
      && row.options.every(japanese) && new Set(row.options.map(normalize)).size === 4),
    'Invalid Japanese options in ' + file);
    assert(new Set(output.map(row => row.prompt + '|' + [...row.options].sort().join('|'))).size === 500,
      'Duplicate question in ' + file);
    fs.writeFileSync(file, JSON.stringify(output, null, 2) + '\n');
    report.push({ course, section, flipped, counts: Object.fromEntries(
      [...new Set(output.map(row => row.type))].map(type => [type, output.filter(row => row.type === type).length])),
    positions: [0, 1, 2, 3].map(index => output.filter(row => row.correctIndex === index).length) });
  }
}
console.log(JSON.stringify(report, null, 2));
