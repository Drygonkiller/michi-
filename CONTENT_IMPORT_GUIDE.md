# Content authoring and imports

Michi ships an original starter collection. Content is read from bundled assets or Firebase Storage packages and then stored in the local database; no content or translation API is called while a learner studies.

## What is bundled

- `assets/content/starter.json`: 100 questions and their local manifest.
- `assets/content/michi-starter-v1.json.gz`: the same questions in downloadable form, with payload `{ "questions": [...] }`.
- `assets/content/manifest.json`: external manifest, including compressed-byte SHA-256 and file size.
- `assets/content/catalog.json`: 22 lessons, 48 vocabulary cards, 20 kanji cards, three starter SSW study fields, four official-source references, and editable exam configuration.
- `assets/images/`: three original Japanese notice illustrations.

The starter is tagged `starter-reviewed`, meaning automated checks and authoring review have been performed. Independent native-speaker, translator, and educator review remains required before public release. This status is permitted only for bundled starter initialization. The normal package publisher and importer require `approved` or `published`. Changing a label does not substitute for that review.

## Canonical JSON

Use an object with a `questions` array. For uncompressed local authoring you can also include a manifest. Supply the manifest separately for downloadable gzip; embedding the final checksum in the bytes it hashes would create a circular definition.

```json
{
  "questions": [
    {
      "id": "owner-n5-grammar-001",
      "exam": "jlpt",
      "level": "N5",
      "fieldId": "",
      "category": "Grammar",
      "type": "grammar",
      "prompt": "私は毎朝、水（　）飲みます。",
      "furigana": "私[わたし]は毎朝[まいあさ]、水[みず]（　）飲[の]みます。",
      "passage": "",
      "translations": {
        "en": "Read the sentence and choose the correct particle.",
        "ja": "私は毎朝、水（　）飲みます。",
        "ne": "वाक्य पढेर सही विभक्ति छान्नुहोस्।",
        "hi": "वाक्य पढ़कर सही विभक्ति चुनें।"
      },
      "explanations": {
        "en": "を marks water as the thing being drunk.",
        "ja": "飲む物を示すので「を」を使います。",
        "ne": "पिइने वस्तु जनाउन を प्रयोग हुन्छ।",
        "hi": "पी जाने वाली वस्तु बताने के लिए を लगता है।"
      },
      "options": [{"id": "a", "text": "を"}, {"id": "b", "text": "へ"}],
      "correctAnswers": ["a"],
      "audioAsset": null,
      "imageAsset": null,
      "tags": ["particles"],
      "searchTerms": ["水", "みず", "water", "particles"],
      "difficulty": 1,
      "estimatedTime": 30,
      "sourceType": "original",
      "sourceReference": "",
      "copyrightStatus": "original",
      "reviewStatus": "draft",
      "isPublished": false,
      "version": 1
    }
  ]
}
```

This example is a **draft** and intentionally fails publication validation until it has completed language and academic review and its approved publication metadata is recorded.

Required publication fields: stable nonempty `id`, `exam`, `category`, `type`, `prompt`, `copyrightStatus`, `reviewStatus`; boolean `isPublished`; a nonempty list of `correctAnswers`; text maps for `explanations` and `translations`; and valid options for every non-fill type. At least the English explanation is required. Missing initial-language explanations produce editorial warnings in the developer validator.

`exam` is `jlpt`, `jpt`, `jft`, or `ssw`. JLPT requires `level` N5–N1. SSW requires an existing configurable `fieldId`, such as `food-service`. Categories use `Vocabulary`, `Kanji`, `Grammar`, `Reading`, `Listening`, `Safety`, or `Workplace`. Optional fields include `section`, `subcategory`, `relatedLessonId`, `sourceReference`, `tags`, `searchTerms`, `createdAt`, and `updatedAt`. Some optional editorial metadata stays in package JSON rather than the learner's question model.

## Answer representation

| `type` | Representation |
|---|---|
| `single`, `vocabulary`, `kanji`, `grammar`, `correction`, `reading`, `image`, `audio`, `audioImage`, `conversation`, `timed` | One correct option ID |
| `trueFalse` | One correct option ID from two options |
| `multiple` | Every correct option ID; selections are compared as a set |
| `fill` | One or more accepted answer strings; the learner enters one string |
| `ordering` | Every option ID in the correct sentence order |
| `matching` | Right-side option IDs in left-side target order; prompt lists the numbered left-side targets |

The engine normalizes case and surrounding whitespace for fill answers. It does not transliterate Japanese or automatically equate kanji, hiragana, half-width kana, and romaji. Add explicitly accepted variants when appropriate. IDs survive option display reordering. Do not make ordering ambiguous by publishing interchangeable tokens or two equally natural sentence sequences without a clear contextual constraint.

Reading requires `passage`. A shared passage can be repeated under stable question IDs to support multiple questions. Image types require `imageAsset`. Audio types require `audioAsset`; `audioImage` requires both. Conversation questions can be transcript-only when explicitly labeled as transcript study.

## Media and rights

Bundled image paths use `assets/images/name.png`. Bundled audio paths can use `assets/media/name.mp3`; register that directory in `pubspec.yaml` when adding it. Remote media can be a verified HTTPS URL; use Firebase Storage for production content. The validator checks safe local path syntax and local file existence. Remote URL availability, storage access rules, caching, offline playback, and licensing need an additional release check.

Primary listening practice and mock exams require human-recorded or properly licensed audio. No such recording is bundled. Never publish silent placeholder files or claim transcript-only questions are a listening mock. Store consent, performer and producer credits, distribution rights, and the underlying script version for a new recording. Provide the transcript through the learning flow and hide it until answering where the exam mode requires it.

Allowed redistributable `copyrightStatus` values are `original`, `licensed`, and `public-information-derived`. `restricted` and `external-link-only` content must not be distributed as question text. Link official source information without reproducing protected examinations or textbooks. Preserve license records outside the learner app.

## Validate before publishing

From the application root:

```powershell
dart run tools/validate_content.dart path/to/questions.json --manifest path/to/manifest.json --media-root . --report work/validation.json
```

For bundled starter QA only:

```powershell
dart run tools/validate_content.dart assets/content/starter.json --allow-starter --report docs/content-validation.json
dart run tools/validate_content.dart assets/content/michi-starter-v1.json.gz --manifest assets/content/manifest.json --allow-starter --report docs/content-gzip-validation.json
```

The tool prints totals and produces a JSON report of blocking errors and warnings. Exit code 0 means no blocking structural error, not academic approval. Exit code 1 rejects the pack. `--allow-starter` never produces a publishable result. Repeated normalized questions, duplicate options, answer references, media omissions, missing passages, unsafe paths, unsupported types, rights, review states, and gzip integrity are checked. Near-duplicate detection is a bounded candidate heuristic, so editorial review remains necessary.

The whole pack must pass before import; the application commits it transactionally. Never publish a pack with blocking errors.

## CSV authoring

For simple questions, use UTF-8 CSV with headers:

```text
id,exam,level,fieldId,category,type,prompt,option_a,option_b,option_c,option_d,correctAnswers,explanation_en,explanation_ja,explanation_ne,explanation_hi,copyrightStatus,reviewStatus,isPublished
```

Separate correct IDs or fill variants with semicolons. Optional columns include `passage`, `furigana`, `translation_en`, `translation_ja`, `translation_ne`, `translation_hi`, `audioAsset`, `imageAsset`, `tags`, `difficulty`, `estimatedTime`, `version`, and `sourceReference`. Quote commas and multiline passages using standard CSV rules. The converter preserves publication state; it does not approve drafts.

```powershell
python tools/content_csv.py work/questions.csv work/questions.json
```

JSON is preferred for ordering, matching, complex passages, and media-rich authoring.

## Package and upload

After review has been completed and recorded:

```powershell
dart run tools/content_pack.dart work/approved.json work/release --id jlpt-n5-vocab --title "JLPT N5 Vocabulary" --version 1 --exam jlpt --level N5 --category Vocabulary
dart run tools/validate_content.dart work/release/jlpt-n5-vocab-v1.json.gz --manifest work/release/jlpt-n5-vocab-v1.manifest.json --media-root . --report work/release/validation.json
```

The packer refuses draft and `starter-reviewed` content, creates gzip `{questions:[]}`, computes SHA-256 over the **compressed bytes**, and writes a separate manifest. It refuses to overwrite an existing release version. Upload the package to the manifest's Firebase Storage `filePath`, then publish its metadata through the owner/admin workflow. See `FIREBASE_SETUP.md` for configuration, seed tooling, and administrator authorization.

For 100,000+ questions, split packages by exam, level, category, and content version. The importer bounds one pack to 20,000 questions, 32 MB compressed, and 96 MB expanded. Prefer substantially smaller packs for budget devices. Packages are local database units, not one Firestore document per question.

## Versioning and rollback

Keep question IDs stable when correcting the same question. Increment package versions and retain previous immutable package files. Progress, notes, and bookmarks remain attached to stable IDs. Create a new ID if the educational meaning changes enough that old answers no longer describe the same item.

The learner verifies size and checksum before import. Failed validation or import leaves the installed pack intact. For a cloud rollback, republish the prior verified question payload as a **new higher manifest version** rather than decreasing the manifest version; clients compare installed versions and will not install an older one. Record the rollback reason and prior content version in release notes. Validate the new package and update its size/checksum accordingly.

## Search and localization

Add Japanese, kana, and useful meaning/tag terms to `searchTerms`. Include romaji only where it helps the learner and is correctly authored. The local repository indexes downloaded content; no search API is needed.

Question explanations are provided in English, Japanese, Nepali, and Hindi. Starter `translations` localize the answer instruction; they are not full translations of every Japanese stem and passage. Starter lesson bodies and card meanings are currently English. Review and extend them before advertising complete lesson localization. Interface strings live in `lib/core/l10n.dart`; new locale dictionaries can be added without a runtime translation service.

## Rebuild the original starter

`python tools/content_source.py` regenerates authored JSON, its reproducible gzip, the catalog, and original notice PNGs. It needs Pillow and a Japanese font (Yu Gothic on Windows or Noto Sans CJK on Linux). It makes no network request. It does not publish or academically approve the collection.
