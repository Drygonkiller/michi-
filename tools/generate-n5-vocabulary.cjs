'use strict';

// Use the already verified OpenJLPT checkout beside the Michi project.
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const workspace = path.resolve(__dirname, '..', '..');
const input = path.resolve(
  process.argv[2] ?? path.join(workspace, 'openjlpt-source', 'data', 'json', 'vocab', 'n5.json'),
);
const output = path.resolve(
  process.argv[3] ?? path.join(__dirname, '..', 'content', 'jlpt', 'n5', 'vocabulary.json'),
);
const evidence = path.resolve(
  process.argv[4] ?? path.join(workspace, 'jlpt-n5-qa', 'vocabulary-verification.json'),
);
const bytes = fs.readFileSync(input);
const sourceDigest = crypto.createHash('sha256').update(bytes).digest('hex');
const rows = JSON.parse(bytes.toString('utf8'));
const byId = new Map(rows.map((word) => [word.id, word]));
assert.equal(rows.length, 674, 'Expected the verified OpenJLPT N5 list');
const contentDigest = crypto.createHash('sha256').update(JSON.stringify(rows)).digest('hex');
assert.equal(contentDigest, '7ac633cdd24c437736794826771cb550d881f034bdb9c6c21df196b52373a078',
  'The curated examples require the verified OpenJLPT snapshot');
assert.equal(byId.size, rows.length, 'OpenJLPT word IDs must be unique');
assert(rows.every((word) => word.level === 'N5'), 'Found a non-N5 source row');

// Curated row:example pairs in the verified snapshot. Each English line
// describes the displayed sense, rather than a literal but misleading match.
const curatedExamples = `
  1:1 4:0 6:0 10:0 11:0 12:1 13:0 14:1 15:1 16:0 19:0 22:0 23:0 26:1
  27:1 28:1 29:0 30:1 34:1 35:1 36:1 42:1 45:0 49:0 50:0 51:1 54:0
  59:1 60:1 61:1 62:0 63:0 64:1 65:1 66:0 67:1 71:1 73:1 74:1 75:0
  76:1 78:1 79:1 81:1 84:0 85:0 86:0 87:1 88:0 90:1 91:0 92:1 93:0
  95:1 97:1 98:0 100:1 103:1 104:1 105:1 110:1 111:0 112:0 114:0 115:0
  116:1 117:0 118:1 120:1 122:0 124:0 126:1 127:0 131:0 132:1 136:0 138:1
  139:1 140:0 141:0 142:0 143:0 144:0 150:1 152:0 154:0 155:0 156:1 158:0
  159:0 161:0 162:0 163:1 164:0 165:1 166:1 171:0 172:0 173:0 175:1 176:0
  177:0 181:1 182:0 184:1 185:0 186:0 187:1 188:1 189:1 191:0 194:1 200:1
  201:0 204:1 206:1 207:0 209:0 212:1 215:0 218:1 219:0 222:0 227:0 228:1
  231:0 233:0 245:1 246:0 254:1 255:0 257:0 260:1 261:1 263:1 264:0 266:0
  267:1 270:0 272:0 273:1 276:0 278:0 279:1 281:1 282:0 284:1 285:1 287:0
  293:0 294:0 296:0 297:1 305:0 306:0 308:1 309:0 315:1 317:0 321:0 326:0
  329:1 332:0 333:1 335:1 336:1 342:1 345:1 350:0 351:1 353:0 354:0 356:1
  362:1 365:0 483:0 485:1 489:0 491:0 492:0 500:1 501:0 507:1 509:1 512:0
  516:1 518:0 522:1 525:0 527:0 530:0 531:1 534:0 536:1 537:0 542:0 546:0
  548:1 549:0 551:0 554:0 555:0 557:0 558:1 560:1 561:0 563:1 564:1 567:1
  569:1 570:1 572:1 573:1 575:1 576:0 578:0 584:1 587:0 588:1 590:0 593:1
  594:1 597:0 599:0 600:1 602:0 603:0 608:1 611:0 612:0 620:0 621:0 623:1
  624:1 629:0 632:0 633:1 636:1 644:0 645:0 647:0 648:1 650:0 651:0 656:0
  660:1 662:1 663:1 665:0 666:0
`.trim().split(/\s+/).map((pair) => pair.split(':').map(Number));

// Exclude questionable or misleading source glosses from both answers and
// distractors. The verified source stays untouched.
const excluded = new Map([
  ['いただきます', 'The gloss is a conventional eating expression, but its linked examples use other senses.'],
  ['厚い', 'The first gloss is misleading out of context for an N5 prompt.'],
  ['ごちそうさま', 'The first gloss describes a feast, while the examples use a thank-you expression.'],
  ['こんにちは', 'The supplied gloss contains an unprocessed qualifier.'],
  ['せっけん', 'The primary gloss says economy, while the linked examples refer to soap.'],
  ['半分', 'The primary gloss says half minute for the unqualified headword.'],
  ['大好き', 'The supplied English gloss is too awkward for a single-answer prompt.'],
  ['四日', 'One gloss contains a typo.'],
]);

const equivalentConcepts = [
  '青 青い', '赤 赤い', '白 白い', '黒 黒い', '黄色 黄色い',
  '一 一つ', '二 二つ', '三 三つ', '四 四つ', '五 五つ', '六 六つ',
  '七 七つ', '八 八つ', '九 九つ', 'ゼロ 零',
  '朝 午前 今朝', '晩 今晩 夕方 夜', '夕飯 晩御飯 御飯',
  '青 緑', '明るい きれい', '暑い 熱い 暖かい 温い', '寒い 冷たい 涼しい',
  '細い 薄い', '太い 厚い', '大きい 大きな 大勢 多い たくさん',
  '小さい 小さな 少ない 少し ちょっと', '高い 長い', '低い 短い',
  '大丈夫 結構 いい りっぱ', '結構 りっぱ', '嫌 嫌い まずい 悪い',
  '新しい 若い', 'かわいい きれい', 'おもしろい 楽しい おいしい',
  '強い 丈夫', '上手 りっぱ', '忙しい 賑やか',
  '開く 開ける', '閉まる 閉める 締める', '伝える 言う 話す 教える',
  '知る 分かる 覚える', '聞く 頼む 質問', '使う できる', 'なる 生まれる',
  '教える 習う 勉強 練習', '飛ぶ 鳴く', '泣く 鳴く', '作る する やる',
  '行く 出る 出かける 帰る', '来る 着く', '置く 入れる 並べる',
  '返す 渡す 上げる', '要る いる ある', '浴びる あびる シャワー お風呂 ふろ',
  '洗う 洗濯 掃除', '見る 聞く', '撮る 取る 持つ', '消す つける',
  'かける 電話', '働く 勤める 仕事', '寝る 休む', '降りる 下',
  '先生 医者', '学生 生徒 留学生', 'おまわりさん 警官', '人 方 あちら',
  '男 男の子 人', '女 女の子', '友達 あなた', '母 お母さん', '父 お父さん',
  '兄 お兄さん', '姉 お姉さん', '弟 妹', '子供 男の子 女の子',
  'みんな 皆さん 全部 全員', '家 家庭 家族', '家 アパート 建物', '家 おなか',
  '警察 交番', '戸 ドア', 'トイレ お手洗い', 'お茶 紅茶', 'カップ コップ',
  '飲み物 お酒', 'コーヒー 飲み物', 'お菓子 飴', '御飯 ごはん 食べ物', 'お皿 ちゃわん',
  'きれい 掃除', '映画 映画館', 'カメラ 写真', '紙 手紙 葉書', 'ノート 本',
  '辞書 字引', '言葉 文章 作文 話', '鉛筆 ペン ボールペン 万年筆',
  'テーブル 机', '車 自動車', '廊下 道 町 通り', '所 方 辺',
  '上着 コート 背広 ワイシャツ シャツ 洋服 服 セーター', '靴 スリッパ',
  'あそこ あちら あっち そちら そこ そっち 向こう', 'こちら こっち ここ', 'あなた そちら そっち',
  'その あの これ あれ それ この', 'どれ どの どっち どちら', '誰 どなた',
  '近い 近く そば 隣 横', 'あと 後 それから それでは では じゃ そうして',
  'いかが どう どうして なぜ', 'いつ 時々', 'しかし でも',
  'どうぞ ください お願いします', 'ありがとう どうも',
  'ごめんなさい すみません', 'はい ええ', 'すぐ すぐに', 'もう また もう一度',
  'たぶん きっと', 'とても たいへん', '雨 降る', '時間 暇', '先 前',
  '前 まっすぐ', '名前 番号', '宿題 作文', '病気 風邪',
];

// For these examples, prefer nouns that fit the actual sentence frame over
// expressions that share a dictionary category or repeat the English hint.
const examplePreferred = new Map([
  ['男の子', new Set(['女の子', '友達', '大人', '先生', '学生', '生徒', '隣', '弟', '妹'])],
  ['ペット', new Set(['子供', '家族', '友達', '花', '木', '庭', '赤ちゃん', '祖母'])],
]);

const memberships = new Map();
for (const [index, group] of equivalentConcepts.entries()) {
  for (const spelling of group.split(' ')) {
    if (!memberships.has(spelling)) memberships.set(spelling, []);
    memberships.get(spelling).push(index);
  }
}

// Prefer plausible substitutions in an example's grammatical position. For
// example, replace a calendar adverb with another calendar expression and
// a place noun with another place. Synonym exclusions still apply first.
const domains = [
  '朝 今朝 午前 午後 昼 晩 夕方 今晩 夜 昨夜',
  '今日 昨日 明日 あさって 一昨日',
  '今週 先週 来週 今月 先月 来月 今年 去年 来年 一昨年 再来年',
  '毎朝 毎晩 毎日 毎週 毎月 毎年 時々 いつも たまに',
  '月曜日 火曜日 水曜日 木曜日 金曜日 土曜日 日曜日',
  '一日 二日 三日 四日 五日 六日 七日 八日 九日 十日 二十日 一月',
  '一 二 三 四 五 六 七 八 九 十 百 千 万',
  '一つ 二つ 三つ 四つ 五つ 六つ 七つ 八つ 九つ',
  '一人 二人 大勢 みんな 皆さん',
  '朝ごはん 昼御飯 夕飯 晩御飯 お弁当 御飯',
  '秋 冬 春 夏 夏休み 休み',
  '青 赤 白 黒 黄色 緑 茶色',
  '青い 赤い 白い 黒い 黄色い',
  '長い 短い 遠い 近い 広い 狭い 太い 細い 厚い 薄い 重い 軽い 大きい 小さい',
  '古い 新しい 若い 丸い 重い 軽い 小さい 大きい 高い 安い',
  'おいしい 甘い 辛い まずい 暖かい 熱い 冷たい 温い',
  '暑い 寒い 涼しい 暖かい 明るい 暗い',
  '雨 雪 風 曇り 晴れ 天気',
  '上 下 後ろ 前 中 外 隣 横 そば 近く',
  '右 左 北 南 西 東',
  'あなた 私 自分 誰 どなた 皆さん みんな',
  '兄 姉 弟 妹 お兄さん お姉さん お父さん お母さん お祖父さん おばあさん 伯母さん 奥さん 兄弟 両親 家族',
  '子供 男の子 女の子 男 女 大人 友達 人 方 学生 生徒 留学生 先生 医者 警官 おまわりさん 外国人',
  '犬 猫 鳥 動物 魚 ペット',
  '足 手 頭 耳 鼻 目 歯 口 体 おなか 背',
  '学校 教室 大学 会社 図書館 郵便局 病院 公園 銀行 喫茶店 映画館 店 デパート ホテル レストラン 大使館 交番 駅 食堂 八百屋',
  '家 家庭 建物 アパート 部屋 台所 玄関 お手洗い トイレ 入口 出口 プール',
  '町 国 外国 村 庭 池 海 川 山 道 階段 交差点 橋 門 廊下',
  '飛行機 タクシー 車 自動車 電車 地下鉄 バス 自転車',
  'テレビ ラジオ ラジカセ テープレコーダー 電話 カメラ フィルム レコード テープ 時計',
  'テーブル 机 いす 本棚 ベッド カレンダー ストーブ',
  'ドア 戸 窓 エレベーター 階段 鍵 かぎ 玄関',
  '花瓶 コップ カップ ちゃわん お皿 フォーク ナイフ スプーン はし',
  '水 牛乳 コーヒー 紅茶 お茶 お酒 飲み物',
  'カレー 御飯 パン 卵 肉 牛肉 豚肉 鶏肉 野菜 果物 魚 料理 食べ物',
  '飴 お菓子 砂糖 塩 バター しょうゆ',
  '服 洋服 上着 コート シャツ ワイシャツ セーター 背広 ネクタイ スカート ズボン 靴 靴下 スリッパ 帽子',
  '財布 ハンカチ かばん 眼鏡 ポケット ボタン 傘',
  '鉛筆 ペン ボールペン 万年筆 ノート 紙 葉書 封筒 手紙 切手 本 辞書 雑誌 新聞',
  '箱 灰皿 マッチ 薬 たばこ 封筒 荷物',
  '庭 花 木 緑 野菜 果物',
  '絵 写真 映画 音楽 歌 話 言葉 ニュース',
  '音楽 歌 ギター 旅行 散歩 スポーツ 買い物',
  '仕事 授業 勉強 練習 掃除 洗濯 宿題 テスト 作文',
  '質問 意味 名前 番号 問題 理由 時間',
  'お金 切手 切符 時間 暇 仕事 名前 番号',
  'じょうぶ 元気 病気 風邪',
  'がっこう 散歩 買い物 結婚 旅行',
  '簡単 易しい 難しい 大切 便利 好き 嫌い 静か 有名 上手 下手 元気 丈夫',
];
const domainMetadata = new Map(rows.map((row) => [
  row.id,
  new Set(domains.flatMap((group, index) => group.split(' ').includes(row.word) ? [index] : [])),
]));

const emptyWords = new Set((
  'a an the to for at in on of by from with about be is are was were and or as used ' +
  'meaning word expression term type style something someone very e g'
).split(' '));

const segmenter = new Intl.Segmenter('ja', {granularity: 'word'});
const blank = '＿＿＿';
const typeCounts = Object.fromEntries(
  ['word_to_meaning', 'meaning_to_word', 'reading', 'example_sentence'].map((type) => [type, 0]),
);
const target = 125;
const failures = [];

function stableScore(...parts) {
  return crypto.createHash('sha256').update(parts.join('\u001f')).digest().readUInt32BE();
}

function normalize(value) {
  return value.normalize('NFKC').toLowerCase().replace(/[\s\p{P}]/gu, '');
}

function normalizedKana(value) {
  return normalize(value).replace(/[ァ-ヶ]/g, (kana) => String.fromCodePoint(kana.codePointAt(0) - 0x60));
}

function tokens(value) {
  return new Set(
    (value.normalize('NFKC').toLowerCase().replace(/\([^)]*\)/g, ' ').match(/[a-z]+/g) ?? [])
      .filter((token) => !emptyWords.has(token))
      .map((token) => token.length >= 5 ? token.replace(/(?:ing|ed|es|s)$/, '') : token),
  );
}

function intersect(one, two) {
  return [...one].some((element) => two.has(element));
}

function exactGloss(value) {
  return normalize(value.replace(/\([^)]*\)/g, ''));
}

function allSpellings(row) {
  return [row.word, ...(row.other_forms ?? [])].map(normalizedKana);
}

function script(value) {
  if (/^\p{Script=Katakana}[\p{Script=Katakana}ー・]*$/u.test(value)) return 'katakana';
  if (/^\p{Script=Hiragana}[\p{Script=Hiragana}ー]*$/u.test(value)) return 'hiragana';
  return /\p{Script=Han}/u.test(value) ? 'kanji' : 'other';
}

function semanticMetadata(row) {
  return {
    knownGlosses: new Set(row.meanings.map(exactGloss)),
    glossTokens: new Set(row.meanings.flatMap((meaning) => [...tokens(meaning)])),
    spellings: new Set(allSpellings(row)),
    readings: new Set([row.reading, ...(row.other_readings ?? [])].map(normalizedKana)),
    groups: new Set(
      [row.word, ...(row.other_forms ?? [])].flatMap((word) => memberships.get(word) ?? []),
    ),
  };
}

const meta = new Map(rows.map((row) => [row.id, semanticMetadata(row)]));
const usable = rows.filter((row) => row.meanings[0]?.trim() &&
  !excluded.has(row.word) && !/(?:, id\)|\[id\]|\(id\))/i.test(row.meanings[0]));

function similarMeaning(first, second) {
  const a = meta.get(first.id);
  const b = meta.get(second.id);
  return intersect(a.knownGlosses, b.knownGlosses) || intersect(a.glossTokens, b.glossTokens) ||
    intersect(a.groups, b.groups);
}

function similarSpelling(first, second) {
  const a = meta.get(first.id);
  const b = meta.get(second.id);
  return intersect(a.spellings, b.spellings) || intersect(a.readings, b.readings) ||
    (first.jmdict_id != null && first.jmdict_id === second.jmdict_id);
}

function posScore(first, second) {
  const a = first.pos ?? [];
  const b = second.pos ?? [];
  if (a[0] && a[0] === b[0]) return 0;
  if (a.some((tag) => b.includes(tag) && !['vt', 'vi'].includes(tag))) return 1;
  if (a.some((tag) => tag.startsWith('v')) && b.some((tag) => tag.startsWith('v'))) {
    return a.some((tag) => ['vt', 'vi'].includes(tag) && b.includes(tag)) ? 1 : 2;
  }
  return 3;
}

function makeExample(row, example) {
  assert(example && typeof example.tatoeba_id === 'number', 'Expected a Tatoeba source ID');
  const start = example.ja.indexOf(row.word);
  assert(start >= 0 && start === example.ja.lastIndexOf(row.word), 'Target must occur exactly once');
  const end = start + row.word.length;
  const segments = [...segmenter.segment(example.ja)];
  assert(segments.some((part) => part.index === start), 'Example starts in the middle of a word');
  assert(segments.some((part) => part.index + part.segment.length === end), 'Example ends in the middle of a word');
  assert(/[。？！]$/u.test(example.ja) && example.en.trim(), 'Example must contain a complete sentence and translation');
  return {
    tatoeba_id: example.tatoeba_id,
    english_hint: example.en,
    blanked_ja: example.ja.slice(0, start) + blank + example.ja.slice(end),
  };
}

function correctText(row, type) {
  if (type === 'reading') return row.reading;
  if (type === 'word_to_meaning') return row.meanings[0];
  return row.word;
}

function promptFor(row, type, example) {
  if (type === 'word_to_meaning') return `Choose an English meaning for ${row.word}（${row.reading}）.`;
  if (type === 'meaning_to_word') return `Which Japanese word means “${row.meanings[0]}”?`;
  if (type === 'reading') return `How do you read ${row.word}?`;
  return `Fill in the blank so the Japanese matches the English.\n${example.blanked_ja}\n${example.english_hint}`;
}

function eligibility(candidate, subject, type, example, subjectForbiddenReadings) {
  if (candidate.id === subject.id || similarSpelling(candidate, subject)) return false;
  if (type === 'reading') {
    return script(candidate.reading) === script(subject.reading) &&
      /^[\p{Script=Hiragana}\p{Script=Katakana}ー]+$/u.test(candidate.reading) &&
      !subjectForbiddenReadings.has(normalizedKana(candidate.reading));
  }
  if (similarMeaning(candidate, subject)) return false;
  if (type !== 'example_sentence') return true;
  if (subject.word === 'ペット' && ['動物', '犬', '猫', '鳥', '魚'].includes(candidate.word)) return false;
  const match = meta.get(candidate.id);
  return !intersect(tokens(example.english_hint), match.glossTokens) &&
    !example.blanked_ja.includes(candidate.word) && posScore(subject, candidate) < 2;
}

function selectDecoys(subject, type, example) {
  const forbiddenReadings = new Set(
    rows.filter((row) => intersect(meta.get(row.id).spellings, meta.get(subject.id).spellings))
      .flatMap((row) => [...meta.get(row.id).readings]),
  );
  const candidates = usable.filter((candidate) => eligibility(candidate, subject, type, example, forbiddenReadings));
  const subjectAnswer = correctText(subject, type);
  const rank = (candidate) => {
    const answer = correctText(candidate, type);
    const sameScript = type === 'word_to_meaning' || script(answer) === script(subjectAnswer);
    const lengthDistance = Math.abs([...answer].length - [...subjectAnswer].length);
    const sharesDomain = intersect(domainMetadata.get(subject.id), domainMetadata.get(candidate.id));
    const domainPenalty = type === 'reading' || sharesDomain ? 0 : 250;
    const fitsExample = example && examplePreferred.get(subject.word)?.has(candidate.word);
    return posScore(subject, candidate) * 1000 + domainPenalty + (sameScript ? 0 : 90) - (fitsExample ? 2000 : 0) +
      Math.min(lengthDistance, 15) * 3 + stableScore(type, subject.id, candidate.id) / 0x100000000;
  };
  const ranked = candidates.map((candidate) => ({candidate, score: rank(candidate)}))
    .sort((a, b) => a.score - b.score);
  const selected = [];
  for (const {candidate} of ranked) {
    if (selected.some((other) => similarSpelling(other, candidate))) continue;
    if (type !== 'reading' && selected.some((other) => similarMeaning(other, candidate))) continue;
    selected.push(candidate);
    if (selected.length === 3) return selected;
  }
  return null;
}

const selected = [];
const usedIds = new Set();
const usedExampleIds = new Set();
const usedReadingPrompts = new Set();

function add(row, type, example) {
  if (usedIds.has(row.id) || typeCounts[type] === target) return;
  if (example && usedExampleIds.has(example.tatoeba_id)) return;
  if (type === 'reading' && usedReadingPrompts.has(normalize(row.word))) return;
  const distractors = selectDecoys(row, type, example);
  if (!distractors) return;
  selected.push({row, type, example, distractors});
  usedIds.add(row.id);
  if (example) usedExampleIds.add(example.tatoeba_id);
  if (type === 'reading') usedReadingPrompts.add(normalize(row.word));
  typeCounts[type]++;
}

const reviewedExamples = curatedExamples.map(([rowIndex, exampleIndex]) => {
  const row = rows[rowIndex];
  assert(row, 'Missing curated vocabulary row');
  const example = makeExample(row, row.examples[exampleIndex]);
  return {row, example};
});
reviewedExamples.sort((a, b) => stableScore('example', a.row.id) - stableScore('example', b.row.id));
for (const {row, example} of reviewedExamples) {
  if (usable.includes(row)) add(row, 'example_sentence', example);
}

const byStableOrder = (list, seed) => [...list].sort(
  (a, b) => stableScore(seed, a.id) - stableScore(seed, b.id),
);
for (const row of byStableOrder(usable, 'reading').filter((word) => script(word.word) === 'kanji')) {
  add(row, 'reading');
}
for (const row of byStableOrder(usable, 'meanings')) {
  const first = typeCounts.word_to_meaning <= typeCounts.meaning_to_word ? 'word_to_meaning' : 'meaning_to_word';
  const other = first === 'word_to_meaning' ? 'meaning_to_word' : 'word_to_meaning';
  add(row, first);
  add(row, other);
}
assert.deepEqual(Object.values(typeCounts), [125, 125, 125, 125], 'Vocabulary question target was not reached');

selected.sort((a, b) => stableScore('question-order', a.row.id) - stableScore('question-order', b.row.id));
const positions = selected.map((_, index) => index).sort(
  (a, b) => stableScore('position', a) - stableScore('position', b),
).map((index) => index % 4);
const questions = selected.map(({row, type, example, distractors}, index) => {
  const correctIndex = positions[index];
  const selectedOptions = distractors.map((distractor) => correctText(distractor, type));
  selectedOptions.splice(correctIndex, 0, correctText(row, type));
  return {
    id: `jlpt-n5-vocab-${String(index + 1).padStart(3, '0')}`,
    level: 'N5',
    section: 'vocabulary',
    type,
    prompt: promptFor(row, type, example),
    options: selectedOptions,
    correctIndex,
    openjlpt_id: row.id,
    source: 'OpenJLPT',
    explanation: `${row.reading} — ${row.meanings.join('; ')}`,
    distractor_ids: distractors.map((distractor) => distractor.id),
    ...(example ? {example} : {}),
  };
});

const seenQuestions = new Set();
const answerPositions = [0, 0, 0, 0];
let sharedPos = 0;
let sharedPrimaryPos = 0;
for (const question of questions) {
  const row = byId.get(question.openjlpt_id);
  const correct = question.options[question.correctIndex];
  assert.equal(correct, correctText(row, question.type));
  assert(question.options.length === 4 && question.options.every((option) => option.trim()));
  assert.equal(new Set(question.options.map(normalize)).size, 4);
  assert(Number.isInteger(question.correctIndex) && question.correctIndex >= 0 && question.correctIndex <= 3);
  assert(question.prompt.length > 0 && !question.prompt.includes('undefined'));
  assert(!question.explanation.includes('\n'));
  assert.equal(question.source, 'OpenJLPT');
  assert.equal(row.level, 'N5');
  const key = JSON.stringify([normalize(question.prompt), normalize(correct)]);
  assert(!seenQuestions.has(key), `Duplicate question ${question.id}`);
  seenQuestions.add(key);
  answerPositions[question.correctIndex]++;
  let decoyIndex = 0;
  for (const [optionIndex, option] of question.options.entries()) {
    if (optionIndex === question.correctIndex) continue;
    const decoy = byId.get(question.distractor_ids[decoyIndex++]);
    assert.equal(decoy.level, 'N5');
    assert.equal(option, correctText(decoy, question.type));
    assert(!similarSpelling(row, decoy), `Ambiguous spelling in ${question.id}`);
    if (question.type !== 'reading') {
      assert(!similarMeaning(row, decoy), `Overlapping gloss in ${question.id}`);
    }
    const score = posScore(row, decoy);
    if (score <= 1) sharedPos++;
    if (score === 0) sharedPrimaryPos++;
  }
  if (question.example) {
    const sourceExample = row.examples.find((example) => example.tatoeba_id === question.example.tatoeba_id);
    assert.equal(question.example.blanked_ja.replace(blank, correct), sourceExample.ja);
    assert.equal(question.example.english_hint, sourceExample.en);
    assert.equal(question.example.blanked_ja.split(blank).length, 2);
  }
}
assert.equal(new Set(questions.map((question) => question.openjlpt_id)).size, 500);

fs.mkdirSync(path.dirname(output), {recursive: true});
fs.writeFileSync(output, JSON.stringify(questions, null, 2) + '\n');
fs.mkdirSync(path.dirname(evidence), {recursive: true});
fs.writeFileSync(evidence, JSON.stringify({
  source: 'OpenJLPT N5 vocabulary',
  sourceSha256: sourceDigest,
  sourceRows: rows.length,
  total: questions.length,
  uniqueCorrectSourceIds: usedIds.size,
  typeCounts,
  answerPositions,
  validatedOptionSources: questions.length * 4,
  curatedExampleCandidates: reviewedExamples.length,
  verifiedWholeWordExampleBlanks: typeCounts.example_sentence,
  exactPrimaryPosDistractors: sharedPrimaryPos,
  sharedPosDistractors: sharedPos,
  distractorTotal: questions.length * 3,
  failures,
  needsHumanCheck: [],
  excludedSourceRows: rows.filter((row) => excluded.has(row.word))
    .map((row) => ({openjlpt_id: row.id, word: row.word, reason: excluded.get(row.word)})),
  validationScope: 'Exact source cross-checks, known alternate readings, conservative gloss overlap and curated synonym families. The lexical checks are not a proof of all possible paraphrases.',
}, null, 2) + '\n');
console.log(JSON.stringify({total: questions.length, typeCounts, answerPositions, sharedPos, sharedPrimaryPos}));
