import '../../core/models.dart';

typedef BankText = ({String japanese, String english});

final _japaneseCharacter = RegExp(
  r'[\u3005\u3041-\u30ff\u3400-\u9fff\uf900-\ufaff\u{20000}-\u{323af}]',
  unicode: true,
);
final _latinLetter = RegExp(r'[A-Za-zÀ-ÖØ-öø-ɏＡ-Ｚａ-ｚ]');
final _quoted = RegExp(r'「([^」]+)」');
final _gloss = RegExp(r'“([^”]+)”');
final _bilingualSeparator = RegExp(r'\s+[—–]\s+');

BankText bankPrompt(StudyQuestion question) {
  final source = _splitText(question.prompt);
  final target = _target(question);
  final gloss = _gloss.firstMatch(question.prompt)?.group(1);
  const choose = '答えを選んでください。';
  final patterns = switch (question.subcategory) {
    'word_to_meaning' => (
      japanese: target.isEmpty ? choose : '「$target」の英語の意味はどれですか。',
      english: 'Choose the English meaning.',
    ),
    'meaning_to_word' => (
      japanese: '次の英語に合う日本語はどれですか。',
      english: source.english,
    ),
    'meaning_to_kanji' => (
      japanese: '次の英語の意味に合う漢字はどれですか。',
      english: source.english,
    ),
    'reading' || 'reading_in_word' => (
      japanese: target.isEmpty ? choose : '「$target」の読み方はどれですか。',
      english: gloss == null
          ? 'How do you read this word?'
          : 'How do you read this word? ($gloss)',
    ),
    'meaning' => (
      japanese: target.isEmpty ? choose : '漢字「$target」の英語の意味はどれですか。',
      english: 'Choose the English meaning of this kanji.',
    ),
    'onyomi' => (
      japanese: target.isEmpty ? choose : '「$target」の音読みはどれですか。',
      english: 'Choose the on’yomi reading.',
    ),
    'kunyomi' => (
      japanese: target.isEmpty ? choose : '「$target」の訓読みはどれですか。',
      english: 'Choose the kun’yomi reading.',
    ),
    'word_using_kanji' => (
      japanese: target.isEmpty ? choose : '漢字「$target」を含む言葉はどれですか。',
      english: 'Which word contains this kanji?',
    ),
    'example_sentence' => (
      japanese: '空欄に入る言葉を選んでください。\n${source.japanese}'.trim(),
      english: source.english
          .split('\n')
          .where((line) => !line.startsWith('Fill in the blank'))
          .join('\n'),
    ),
    'sentence_meaning' => (
      japanese: '音声を聞いて、内容に合う文を選んでください。',
      english: 'Listen and choose the matching Japanese sentence.',
    ),
    _ => (
      japanese: source.japanese.isEmpty ? choose : source.japanese,
      english: source.english,
    ),
  };
  final authoredJapanese = _splitText(question.translations['ja'] ?? '')
      .japanese;
  final authoredEnglish = question.translations['en']?.trim() ?? '';
  return (
    japanese: authoredJapanese.isEmpty ? patterns.japanese : authoredJapanese,
    english: authoredEnglish.isEmpty ? patterns.english : authoredEnglish,
  );
}

BankText bankOption(StudyQuestion question, QuestionOption option) {
  final text = question.type == 'audio'
      ? option.text.split('\n').first.trim()
      : option.text.trim();
  if (text.isEmpty ||
      !_japaneseCharacter.hasMatch(text) ||
      _latinLetter.hasMatch(text)) {
    throw FormatException(
      'Invalid Japanese option in ${question.id}: ${option.id}',
    );
  }
  return (japanese: text, english: '');
}

String bankJapaneseExplanation(StudyQuestion question) {
  final authored = _japaneseExplanation(question.explanations['ja'] ?? '');
  if (authored.isNotEmpty) return authored;

  final source = question.explanations['en'] ?? '';
  // Kanji templates already supply the Japanese glyphs and, for some word
  // questions, the reading. Reassemble just those facts in Japanese.
  final terms = _quoted
      .allMatches(source)
      .map((match) => _japaneseLine(match.group(1)!))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.length >= 2) {
    final first = terms.first;
    final second = terms[1];
    switch (question.subcategory) {
      case 'onyomi':
        return '「$second」の音読みの一つは「$first」です。';
      case 'kunyomi':
        return '「$second」の訓読みの一つは「$first」です。';
      case 'reading_in_word':
        return '「$first」は「$second」と読みます。';
      case 'word_using_kanji':
        final usage = '「$first」には「$second」が含まれています。';
        return terms.length == 3 ? '$usage「${terms[2]}」と読みます。' : usage;
    }
  }
  if ((question.subcategory == 'meaning' ||
          question.subcategory == 'meaning_to_kanji') &&
      terms.length == 1) {
    return '「${terms.single}」';
  }
  return _japaneseExplanation(source);
}

String _target(StudyQuestion question) {
  final source = question.prompt;
  final quoted = _quoted.firstMatch(source)?.group(1);
  if (quoted != null) return _japaneseLine(quoted);
  final prefix = switch (question.subcategory) {
    'word_to_meaning' => 'Choose an English meaning for ',
    'reading' => 'How do you read ',
    _ => '',
  };
  if (prefix.isEmpty || !source.startsWith(prefix)) return '';
  return _japaneseLine(
    source.substring(prefix.length).replaceFirst(RegExp(r'[.?!。！？]+$'), ''),
  );
}

String _japaneseExplanation(String value) =>
    _splitText(value.replaceAll(_bilingualSeparator, '\n')).japanese;

BankText _splitText(String text) {
  final japanese = <String>[];
  final english = <String>[];
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (_japaneseCharacter.hasMatch(line)) {
      japanese.add(_japaneseLine(line));
    } else if (_latinLetter.hasMatch(line)) {
      english.add(line);
    } else if (RegExp(r'^[0-9０-９]+$').hasMatch(line)) {
      japanese.add(line);
    }
  }
  return (japanese: japanese.join('\n'), english: english.join('\n'));
}

String _japaneseLine(String value) {
  if (!_japaneseCharacter.hasMatch(value)) return '';
  // These three source examples spell foreign terms in fullwidth Latin. Keep
  // their stimulus in Japanese without exposing the word in the blank.
  return value
      .replaceAll('ａｎｄ', '「アンド」')
      .replaceAll('ＷＨＯ', 'ダブリュー・エイチ・オー')
      .replaceAll('１０２゜Ｆ', '華氏１０２度')
      .replaceAll(_latinLetter, '')
      .trim();
}
