# Michi JLPT N5 question QA

Step 2, reviewed December 14, 2026. The local N5 bank contains 1,250 questions, with all three section targets met. The source is the OpenJLPT 0.3.0 checkout verified in Step 1 at commit `0d1d3410bec90bd4098a7c72de820543cb4f707c`. This step keeps the generated bank under `content/jlpt/n5/`, outside the app assets.

| Section | Target | Generated | Shortfall | Checks failed in final bank |
| --- | ---: | ---: | ---: | ---: |
| [Vocabulary](content/jlpt/n5/vocabulary.json) | 500 | 500 | 0 | 0 |
| [Kanji](content/jlpt/n5/kanji.json) | 500 | 500 | 0 | 0 |
| [Listening](content/jlpt/n5/listening.json) | 250 | 250 | 0 | 0 |

### Vocabulary

There are 125 word-to-meaning, 125 meaning-to-word, 125 reading, and 125 example-sentence questions. The 500 correct source word IDs are distinct. All 2,000 options resolve to their corresponding N5 OpenJLPT records. Of 1,500 distractors, 1,486 share a source part-of-speech class with the answer, with 1,457 sharing the primary class. The remaining 14 are same-level choices selected when compatible source options were insufficient or would introduce a distractor collision. Each of the four correct-answer positions occurs 125 times.

In all 125 example questions, inserting the correct word into the blank reconstructs the cited Japanese sentence. The English hint matches the cited source translation and helps disambiguate the blank. Each example retains its Tatoeba ID.

### Kanji

All **84 of 84** source characters appear as targets. The generated set contains distinct questions across five types.

| Type | Questions |
| --- | ---: |
| Meaning | 84 |
| On’yomi | 84 |
| Kun’yomi | 82 |
| Choose the word containing the kanji | 83 |
| Read the whole word containing the kanji | 167 |

The kanji dataset does not include a separate ID. The exact source `character` serves as `openjlpt_id`, and word-based questions also record the N5 vocabulary ID. The per-kanji reading items retain the raw dictionary reading alongside the complete rendered kana. 電 and 校 lack listed kun’yomi, and 円 has no listed word that also matches a canonical form in N5 vocabulary. Other question types cover those characters. Each of the four correct-answer positions occurs 125 times.

### Listening and audio

All 250 questions use one format: hear an original short Japanese sentence and select its English meaning from four choices. The authored Japanese and English answer pairs are distinct. The lexical checks resolve source tokens and checked inflections to 288 distinct N5 vocabulary IDs. The syllabus checks validate 51 distinct N5 grammar IDs. Normalized matching found no exact overlap with the 15,244 OpenJLPT vocabulary and grammar example rows checked across N1–N5. The final reading pass reproduced all 250 authored Japanese sentences, correct English choices, option orders, and explanations from the local source.

**250 of 250 MP3 files passed full decode, audio level, duration, mono channel, and checksum checks.** Each JSON question stores the MP3 location, its checksum, the input script checksum, and the decoded duration. All 250 audio records are marked ready. Durations range from 2.184 to 4.128 seconds, with 746.280 seconds in total including MP3 encoder padding.

| Audio measurement | Result |
| --- | --- |
| Tool and voice | pyopenjtalk-plus 0.4.1.post10, Open JTalk HTS Voice Mei (normal), synthesized locally at 0.88 speed |
| Before compression | 70,227,360 bytes of mono 48 kHz, 16-bit PCM, excluding file headers |
| After compression | 4,477,680 bytes of mono 24 kHz MP3 at 48 kbps, encoded with lameenc 1.9.0 |
| Size reduction | 93.62%, including the sample-rate reduction |
| Independent decoder | miniaudio 1.73, decoded every file with no failures |
| Missing, silent or invalid audio | 0 |

Open JTalk reported that its optional ONNX-based `何` pronunciation predictor was disabled. None of the 250 scripts contains that character, and the local audio batch completed successfully. The audio review establishes that every file decodes and contains speech-level audio. It does not substitute for a native-speaker listening review of every clip. The [content credits](content/jlpt/n5/ATTRIBUTION.md) identify the voice and upstream content licenses.

### Final checks

| Check | Result | Failed question IDs |
| --- | --- | --- |
| Sections are N5 and counts meet target | 500 vocabulary, 500 kanji, 250 listening | None |
| Four options, all populated and distinct | All 1,250 pass normalized distinctness checks | None |
| Correct index and intended answer | All 1,250 pass. Vocabulary and kanji source forms and answer values were compared with the downloaded files; listening answers were compared with the authored bilingual pairs. | None |
| Distractor correctness | Exact and normalized duplicate choices, overlapping source meanings for word-meaning items, and additional listed readings were checked. The review excluded identified ambiguous options or source prompts. | None identified |
| Repeated question and answer | No repeated prompt-and-answer pairs for vocabulary or kanji. All 250 scripts and keyed English meanings are distinct. | None |
| Listening media | All 250 files exist, decode fully and match the script and file hashes in their records | None |
| Prompt and explanation completeness | All 1,250 have nonempty, complete prompts and explanations. Example blanks were intentional and reconstruct the original sentences. | None |
| Source provenance | All 1,000 vocabulary and kanji questions resolve to N5 source records. Listening records are marked original and reference N5 vocabulary and grammar. | None |

### Needs human check

No specific generated question ID remains unresolved after the final checks. Independent native-speaker review of semantic alternatives and pronunciation is still pending for the bank as a whole.

Eight questionable vocabulary source rows were withheld and have no generated question IDs. Review them against the source before including them in a later bank.

| Source word | OpenJLPT ID | Reason for withholding |
| --- | --- | --- |
| 厚い | `9949d87445` | The first gloss is misleading without context. |
| いただきます | `eac7a22620` | Linked examples do not match the conventional meal expression. |
| ごちそうさま | `a9191729e3` | The first gloss does not match the expression used in examples. |
| こんにちは | `0a65b39cf7` | The supplied gloss has an unprocessed qualifier. |
| せっけん | `b48d0c99d4` | The primary gloss and the linked examples use different senses. |
| 大好き | `9ee7cd3382` | The English gloss needs clearer wording for a single-answer question. |
| 半分 | `a1cda8cb11` | A gloss describes a time measure without context. |
| 四日 | `222ae96df7` | A supplied gloss contains a typo. |

The kanji bank also skipped these ambiguous or misleading whole-word prompt candidates: 一日、一月、四日、半分、九、四、七、十、何、毎月、毎年、上、下、中、後、先、本、人、男、女、前、土、間、行く. These are excluded prompt candidates rather than failures in the generated bank.

The machine-readable evidence is in the sibling `jlpt-n5-qa/` folder: `bank-verification.json`, `vocabulary-verification.json`, `kanji.json`, `listening-validation.json`, and `listening-audio-verification.json`. It records counts, answer positions, per-file checksums, and decoded audio details. The Step 2 deliverables are local generation and verification only.

---

# Michi JPT source review

Reviewed December 14, 2026. **No YBM question is cleared for app use.** Tests 1 and 2 contain all 80 question numbers and both have matching answer sheets. Test 2 has no detectable star markings. The Test 3 question document is missing. The recordings have no verified mapping to individual questions, and the supplied files contain no written permission to redistribute them.

## Folder inventory

The review covered the exact `OneDrive/Desktop/sujanfiles` folder. It contains the eight expected files below and no extra entries. The original spelling of each filename is preserved, including `SanpleTest3`. The existing copies in `source_material/jpt/` have identical SHA-256 checksums. ZIP integrity checks passed for all eight archives, including the DOCX and XLSX containers.

| File | Test | Bytes |
| --- | ---: | ---: |
| `JPTElementarySampleTest.docx` | 1 | 11,138,225 |
| `JPTElementarySampleTest2.docx` | 2 | 2,238,943 |
| `音源.zip` | 1 | 18,103,203 |
| `SampleTest2音源.zip` | 2 | 16,262,242 |
| `SanpleTest3音源.zip` | 3 | 15,285,460 |
| `JPElementarySampleTest_正解データ.xlsx` | 1 | 10,045 |
| `JPElementarySampleTest2_正解データ.xlsx` | 2 | 10,040 |
| `JPElementarySampleTest3_正解データ.xlsx` | 3 | 10,025 |

Total: 63,058,183 bytes. Test 3 has an answer sheet and recording archive but no question document in this folder.

## Question and answer checks

Both DOCX files were rendered locally using Word. Question labels were extracted by page position and column, then compared with the workbook question numbers. The checks use the local Word pagination, which differs from the earlier mailbox preview. Raw extraction, rendered pages, extracted assets, and answer values stay in a private review directory outside this repository.

| Check | Test 1 | Test 2 | Test 3 |
| --- | --- | --- | --- |
| Question numbers vs. answer numbers | DOCX and XLSX both contain Q1–80. No missing, duplicate, or extra numbers. | DOCX and XLSX both contain Q1–80. No missing, duplicate, or extra numbers. | XLSX contains Q1–80. DOCX missing, so no question count or pairing could be verified. |
| Four nonempty, distinct printed options | Q20–80 pass. Q1–19 have no printed options. | Q20–80 pass. Q1–19 have no printed options. | Blocked for Q1–80. |
| Answer value range | All 80 numeric values are integers 1–4. | All 80 numeric values are integers 1–4. | All 80 numeric values are integers 1–4. |
| Answer points to nonempty option | Q20–80 pass for the rendered text. Q1–19 need the spoken choices. | Q20–80 pass for the rendered text. Q1–19 need the spoken choices. | Blocked for Q1–80. |
| Listening and following section | Q1–40 are listening. The following section starts at Q41. | Q1–40 are listening. The following section starts at Q41. | Sections undetermined. |
| Listening audio identified | Q1–40 lack verified question-to-track associations. | Q1–40 lack verified question-to-track associations. | No DOCX or question-to-track map. |
| Images present | Q1–10 each have a photograph. The 18 embedded PNG entries include material outside the numbered photo questions. | Q1–10 each have a photograph. The 18 embedded PNG entries include material outside the numbered photo questions. | Blocked for Q1–80. |
| Prompt printed and complete | Q1–10 have a numeral and photo with no standalone printed prompt. Q11–19 print a shared answer instruction. Q20–80 have printed prompts with no unexplained sentence ending found in the extraction. | Same exceptions and findings. | Blocked for Q1–80. |

The answer cells are `SampleTest!A4:B83` in each workbook. The check confirms that the supplied key points to a populated printed choice where one exists. It does not independently certify the publisher’s answers. The source answer values were left as supplied.

For both tests, Q47–57 present answer choices as underlined fragments of the same sentence. The labels A–D were matched by position to those underlines. Test 1 Q63 spans local Word pages 15 and 16, and Q70’s D option sits below the usual body area on page 17. Their printed options were joined by their visible labels. Inline glyph images in the question regions require a visual transcription check before any future conversion. These regions include Test 1 Q46, Q50, Q59, Q74, and Q75, and Test 2 Q39, Q72, and Q79. The reading passages for Q71–80 also need their shared context carried across if permission is later granted.

## Star evidence

**Test 1 has 51 visible stars.** Each literal `★` in Word’s `word/document.xml` was paired with the question number immediately beneath it in the same column in the render. All 51 marks paired once. For example, local page 3 shows Q1 and Q2 marked. Page 6 shows Q7 and Q8 unmarked, and page 7 shows Q9 and Q10 unmarked. Local page 13 distinguishes the marked Q44 and Q46 in the right column from the unmarked Q45 between them.

Marked Q1–5, Q11–15, Q20–28, Q33–36, Q41, Q44, Q46–54, Q58–67, and Q71–77. Under the requested rule these correspond to 51 N5 and 29 N4 source questions before applying any content QA or rights gate.

**Test 2 has zero visible stars.** No star glyph or symbol-font marking was found in the Word XML or its 19 rendered pages. None of the three answer sheets contains stars or drawing parts. The supplied Test 2 source has no visible difficulty marking for any Q1–80, so its N5/N4 split remains on hold. Test 3 has no DOCX to check.

## Recording inventory and mapping

| Test | Audio tracks | Member naming pattern | Extracted bytes |
| --- | ---: | --- | ---: |
| 1 | 39 | `音源/ENJ 227(PBT)-01.mp3` through `-39.mp3` | 25,885,668 |
| 2 | 39 | `JPT-EL_sample2-01.mp3` through `-39.mp3` | 22,588,461 |
| 3 | 39 | `JPT-EL_sample3-01.mp3` through `-39.mp3` | 21,666,891 |

All 117 MP3s were extracted to the private review location. The track numbers are consecutive 01–39 for each test, but there is no cue sheet or track reference that pairs the filenames with the 40 listening questions in Tests 1 and 2. No one-to-one mapping, missing question number, or split point was assigned. In particular, the track count alone does not establish whether any Q40 recording is missing.

## Needs human check

- **Tests 1 and 2, Q1–19:** obtain the spoken A–D choices from verified recordings or official transcripts. Q1–10 also need verification of the spoken prompt, and Q11–19 need verification of the actual spoken prompt behind the generic printed instruction.
- **Tests 1 and 2, Q1–40:** obtain or confirm an official cue sheet or an audited track and timecode mapping. A ZIP member’s index is insufficient evidence for the question number.
- **Test 1 Q46, Q50, Q59, Q74, Q75 and Test 2 Q39, Q72, Q79:** check the inline graphics in their original sentence context if conversion is authorized. Check preservation of the shared passages supporting Q71–80 in both tests.
- **Test 2, Q1–80:** obtain the intended difficulty markings or confirmation from the source provider before assigning levels.
- **Test 3, Q1–80:** obtain the actual question document before assigning content, recording segments, options, or levels.

## Rights decision

Both DOCX files carry a YBM copyright notice. The exact folder contains no written permission to distribute the questions, options, pictures, or recordings. Keep the YBM files and all review derivatives private. Use only independently written Michi practice content for the app-facing pilot and subsequent uploads.
