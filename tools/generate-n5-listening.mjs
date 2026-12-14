import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';

const tools = path.dirname(fileURLToPath(import.meta.url));
const project = path.resolve(tools, '..');
const data = path.resolve(project, '../openjlpt-source/data/json');
const evidence = path.resolve(project, '../jlpt-n5-qa/listening-validation.json');
const lexicon = readJson(path.join(data, 'vocab/n5.json'));
const grammar = readJson(path.join(data, 'grammar/n5.json'));
const wordFor = new Map(lexicon.map((entry) => [entry.word, entry]));
const grammarFor = new Map(grammar.map((entry) => [entry.id, entry]));
const grammarOnly = new Set(['は', 'が', 'を', 'で', 'に', 'の', 'と', 'へ', 'か', 'から', 'まで', 'だけ', 'ながら', 'ほう', 'より', 'です', 'でしょう']);

const godan = {
  う: { stem: 'い', plainNegative: 'わ', te: 'って' },
  く: { stem: 'き', plainNegative: 'か', te: 'いて' },
  ぐ: { stem: 'ぎ', plainNegative: 'が', te: 'いで' },
  す: { stem: 'し', plainNegative: 'さ', te: 'して' },
  つ: { stem: 'ち', plainNegative: 'た', te: 'って' },
  ぬ: { stem: 'に', plainNegative: 'な', te: 'んで' },
  ぶ: { stem: 'び', plainNegative: 'ば', te: 'んで' },
  む: { stem: 'み', plainNegative: 'ま', te: 'んで' },
  る: { stem: 'り', plainNegative: 'ら', te: 'って' },
};

function readJson(filename) {
  return JSON.parse(fs.readFileSync(filename, 'utf8'));
}

function normalizeJapanese(text) {
  return text.normalize('NFKC').replace(/[\p{P}\p{Z}\s]/gu, '');
}

function normalizeEnglish(text) {
  return text.normalize('NFKC').toLowerCase().replace(/[\p{P}\p{Z}\s]/gu, '');
}

function canonicalSpelling(entry) {
  if (entry.word === '上げる' && entry.other_forms?.includes('あげる')) return 'あげる';
  if (entry.word === '曲る' && entry.other_forms?.includes('曲がる')) return '曲がる';
  if (entry.word === '終る' && entry.other_forms?.includes('終わる')) return '終わる';
  return entry.word;
}

function verbForms(entry) {
  const spelling = canonicalSpelling(entry);
  const root = spelling.slice(0, -1);
  if (entry.word === 'する') return { stem: 'し', te: 'して', plainNegative: 'しない' };
  if (entry.word === '来る') return { stem: '来', te: '来て', plainNegative: '来ない' };
  if (entry.pos?.includes('v1')) return { stem: root, te: root + 'て', plainNegative: root + 'ない' };
  const ending = godan[spelling.at(-1)];
  if (ending && entry.pos?.some((part) => part.startsWith('v5'))) {
    return {
      stem: root + ending.stem,
      te: root + (entry.word === '行く' ? 'って' : ending.te),
      plainNegative: entry.word === 'ある' ? 'ない' : root + ending.plainNegative + 'ない',
    };
  }
  throw new Error(`Unsupported verb form for ${entry.word}`);
}

function renderWord(entry, form) {
  const spelling = canonicalSpelling(entry);
  if (form === 'dictionary') return spelling;
  if (form.startsWith('adjective')) {
    if (!entry.pos?.includes('adj-i') || !spelling.endsWith('い')) {
      throw new Error(`Expected an i-adjective: ${entry.word}`);
    }
    const suffix = { adjectivePast: 'かった', adjectiveNegative: 'くない', adjectiveLink: 'くて' }[form];
    if (!suffix) throw new Error(`Unknown adjective form: ${form}`);
    return spelling.slice(0, -1) + suffix;
  }
  const { stem, te, plainNegative } = verbForms(entry);
  switch (form) {
    case 'stem': return stem;
    case 'polite': return stem + 'ます';
    case 'past': return stem + 'ました';
    case 'negativePolite': return stem + 'ません';
    case 'negativePast': return stem + 'ませんでした';
    case 'want': return stem + 'たい';
    case 'invite': return stem + 'ませんか';
    case 'suggest': return stem + 'ましょう';
    case 'progressive': return te + 'います';
    case 'notYet': return te + 'いません';
    case 'link': return te;
    case 'request': return te + 'ください';
    case 'negativeRequest': return plainNegative + 'でください';
    case 'permission': return te + 'もいいですか';
    case 'prohibited': return te + 'はいけません';
    case 'experience': return te.slice(0, -1) + (te.endsWith('で') ? 'だ' : 'た') + 'ことがあります';
    default: throw new Error(`Unsupported verb inflection: ${form}`);
  }
}

function renderChunks(chunks) {
  const vocabularyIds = new Set();
  const phrase = chunks.split('|').map((chunk) => {
    if (chunk.startsWith('@する-')) {
      const suru = wordFor.get('する');
      vocabularyIds.add(suru.id);
      return renderWord(suru, chunk.slice('@する-'.length));
    }
    if (chunk.startsWith('@')) {
      const grammarText = chunk.slice(1);
      if (!grammarOnly.has(grammarText)) throw new Error(`Unrecognized grammar fragment: ${chunk}`);
      return grammarText;
    }
    const [token, form = 'dictionary'] = chunk.split(':');
    const entry = wordFor.get(token);
    if (!entry) throw new Error(`Token is not in the source N5 vocabulary: ${token}`);
    vocabularyIds.add(entry.id);
    return renderWord(entry, form);
  }).join('');
  return { japaneseText: phrase + '。', vocabularyIds: [...vocabularyIds] };
}

function readOriginals() {
  const groups = [];
  for (const rawLine of fs.readFileSync(path.join(tools, 'n5-listening-sentences.txt'), 'utf8').split(/\r?\n/u)) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    if (line.startsWith('[')) {
      const [name, grammarIdsText] = line.slice(1, -1).split(' | ');
      const grammarIds = grammarIdsText.split(',');
      for (const id of grammarIds) if (!grammarFor.has(id)) throw new Error(`Unknown N5 grammar ID: ${id}`);
      groups.push({ name, grammarIds, pairs: [] });
      continue;
    }
    const group = groups.at(-1);
    if (!group) throw new Error('A sentence precedes its group');
    const [annotated, english, extra] = line.split(' :: ');
    if (!english || extra) throw new Error(`Invalid bilingual pair: ${line}`);
    group.pairs.push({ english, ...renderChunks(annotated) });
  }
  if (groups.length !== 50 || groups.some(({ pairs }) => pairs.length !== 5)) {
    throw new Error('Expected 50 authored groups of five bilingual sentences');
  }
  return groups;
}

function existingSentences() {
  const sentences = new Set();
  let checkedExampleCount = 0;
  for (const kind of ['vocab', 'grammar']) {
    for (let level = 1; level <= 5; level++) {
      const entries = readJson(path.join(data, kind, `n${level}.json`));
      for (const entry of entries) {
        for (const { ja } of entry.examples ?? []) {
          if (typeof ja === 'string' && ja.trim()) {
            checkedExampleCount++;
            sentences.add(normalizeJapanese(ja));
          }
        }
      }
    }
  }
  return { sentences, checkedExampleCount };
}

function ranked(values, seed, key) {
  return values.map((value, index) => ({
    value,
    hash: createHash('sha256').update(`${seed}:${key(value, index)}`).digest('hex'),
  })).sort((a, b) => a.hash.localeCompare(b.hash)).map(({ value }) => value);
}

const groups = readOriginals();
const { sentences, checkedExampleCount } = existingSentences();
const japaneseSeen = new Set();
const englishSeen = new Set();
const sourceQuestions = groups.flatMap((group) => group.pairs.map((pair) => {
  const japanese = normalizeJapanese(pair.japaneseText);
  const english = normalizeEnglish(pair.english);
  if (!japanese || !english || japaneseSeen.has(japanese) || englishSeen.has(english)) {
    throw new Error(`Duplicate or blank bilingual pair: ${pair.japaneseText} / ${pair.english}`);
  }
  if (sentences.has(japanese)) throw new Error(`Overlaps a source example: ${pair.japaneseText}`);
  japaneseSeen.add(japanese);
  englishSeen.add(english);
  return { group, pair };
}));
const ordered = ranked(sourceQuestions, 'Michi N5 listening order', ({ pair }) => pair.japaneseText);
const positions = ranked(Array.from({ length: 250 }, (_, index) => index % 4), 'Michi N5 listening positions', (_, index) => index);
const questions = ordered.map(({ group, pair }, index) => {
  const sequence = String(index + 1).padStart(3, '0');
  const id = `jlpt-n5-listening-${sequence}`;
  const distractors = ranked(group.pairs.filter((candidate) => candidate !== pair), id, ({ english }) => english)
    .slice(0, 3).map(({ english }) => english);
  const options = [...distractors];
  const correctIndex = positions[index];
  options.splice(correctIndex, 0, pair.english);
  if (options.length !== 4 || new Set(options.map(normalizeEnglish)).size !== 4 || options[correctIndex] !== pair.english) {
    throw new Error(`Invalid options or answer index for ${id}`);
  }
  return {
    id,
    level: 'N5',
    section: 'listening',
    type: 'sentence_meaning',
    prompt: 'Listen to the sentence. Choose its English meaning.',
    japaneseText: pair.japaneseText,
    options,
    correctIndex,
    source: 'original',
    explanation: `${pair.japaneseText} — ${pair.english}`,
    vocabularyIds: pair.vocabularyIds,
    grammarIds: group.grammarIds,
    audioPath: `audio/${id}.mp3`,
    audioStatus: 'pending',
  };
});

const report = {
  questions: questions.length,
  distinctJapaneseSentences: japaneseSeen.size,
  distinctCorrectEnglishMeanings: englishSeen.size,
  originalGroups: groups.length,
  uniqueN5VocabularyIds: new Set(questions.flatMap(({ vocabularyIds }) => vocabularyIds)).size,
  uniqueN5GrammarIds: new Set(questions.flatMap(({ grammarIds }) => grammarIds)).size,
  checkedExampleCount,
  exactNormalizedSourceExampleMatches: 0,
  answerPositionCounts: Object.fromEntries([0, 1, 2, 3].map((position) => [
    position,
    questions.filter(({ correctIndex }) => correctIndex === position).length,
  ])),
  checks: {
    allWordsMatchN5LexiconOrCheckedInflections: true,
    grammarIdsMatchN5Syllabus: true,
    optionsDistinctAndCorrectIndexMatchesAuthoredPair: true,
    japaneseSentencesDistinctAndComplete: true,
  },
  audioStatus: 'pending external synthesis and verification',
};
const target = path.join(project, 'content/jlpt/n5/listening.json');
if (process.argv.includes('--verify-only')) {
  const saved = readJson(target);
  if (saved.length !== questions.length) throw new Error('Listening question count changed.');
  for (const [index, expected] of questions.entries()) {
    const actual = saved[index];
    for (const [key, value] of Object.entries(expected)) {
      if (key !== 'audioStatus' && !isDeepStrictEqual(actual[key], value)) {
        throw new Error(`${expected.id}: saved ${key} differs from the authored question.`);
      }
    }
  }
  console.log(JSON.stringify({ ...report, audioStatus: 'preserved', authoredReadback: 'passed' }));
  process.exit(0);
}
if (fs.existsSync(target) && readJson(target).some((question) => question.audioStatus === 'ready')) {
  throw new Error('Listening audio has been marked ready. Refusing to overwrite its verified status.');
}
fs.mkdirSync(path.dirname(target), { recursive: true });
fs.mkdirSync(path.dirname(evidence), { recursive: true });
fs.writeFileSync(target, JSON.stringify(questions, null, 2) + '\n');
fs.writeFileSync(evidence, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
