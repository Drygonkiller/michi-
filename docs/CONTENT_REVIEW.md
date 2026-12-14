# Original pilot content review record

Updated **2026-10-15, Asia/Tokyo**. The collection contains **300 original authored questions**, including 200 additions to the initial 100. It is **published as original pilot revision 2** and server-verified. No independent academic approval is claimed.

## Authored scope

| Track | Existing | Added | Total in source |
|---|---:|---:|---:|
| JLPT N5 | 12 | 20 | 32 |
| JLPT N4 | 12 | 20 | 32 |
| JLPT N3 | 12 | 20 | 32 |
| JLPT N2 | 12 | 20 | 32 |
| JLPT N1 | 12 | 20 | 32 |
| JPT | 12 | 30 | 42 |
| JFT-Basic | 12 | 30 | 42 |
| SSW Food Service | 6 | 20 | 26 |
| SSW Agriculture | 5 | 20 | 25 |
| SSW Nursing Care | 5 | 0 | 5 |
| **Total** | **100** | **200** | **300** |

Source files are `assets/content/starter.json`, `expanded-jlpt.json` and `expanded-workplace.json`. The existing catalog has 22 lessons, 48 vocabulary cards, 20 kanji cards and three original notice images. The new question count does not imply additional lessons/cards, recorded audio or complete syllabus coverage. Four-language explanation fields are authored in English, Japanese, Nepali and Hindi; lesson bodies and card meanings remain English.

The original bank populates 14 renderer types: single/multiple/fill/ordering/matching/reading/image/conversation/timed/trueFalse/kanji/vocabulary/grammar/correction. Audio/audioImage renderers exist in code, but **human-recorded or properly licensed listening assets have not been added**. A transcript exercise does not constitute a recorded listening assessment. Full mocks remain blocked when required content is insufficient.

## Current review and publication state

- Final publisher structural validation: **passed** for 300 items and nine pages.
- Firestore publication/server readback: **passed Oct 15**, revision 2; 300 unique IDs, four explanation languages and all nine page checksums verified. [Publication](online-library-publication.json) · [Server receipt](online-library-server-verification.json).
- Catalog server counts: **22 lessons, 48 vocabulary cards and 20 kanji cards**, verified.
- Current native Samsung question-count view: **passed** on final `1.0.0+4`; 300 total, JFT-Basic 42 and each JLPT level 32 observed. [Current receipt](android-internet-required-verification.json).
- Independent Japanese-language, academic and native Nepali/Hindi review: **still required**.

`starter-reviewed` means original pilot material has received developer/editorial checks; it is not external educator approval. The online manifest explicitly retains `academicReviewRequired: true` and `publicationKind: original-pilot`. Publication must not convert these items to academically approved status. The client/publisher reject draft, restricted and invalid content.

The Oct 6 `content-validation.json` and `content-gzip-validation.json` concern the initial 100-item starter only. They do not validate the 200 additions. Stable IDs and per-session choice randomization remain part of scoring/presentation, with new regression results recorded in [QA_STATUS.md](QA_STATUS.md).

## Review required before public release

Qualified Japanese educators should check naturalness, level estimates, distractor quality, readings, grammar, answer uniqueness and explanations. Native Nepali/Hindi reviewers should check translation accuracy and terminology. SSW subject educators should check workplace scope and wording so exam exercises are not mistaken for real operational guidance. Retain item-level review/change records.

Vocabulary/kanji levels are editorial estimates, not an official JLPT word list. These 300 questions are an expanded pilot collection, not complete exam coverage or an official-length mock bank. Commission original Japanese scripts/recordings or acquire redistribution licenses before adding listening assessments; verify device playback, speed, replay limits, transcript timing and interruption while internet access is required.

## Online delivery

The `1.0.0+4` app uses Firestore's published versioned library rather than automatically installing a bundled starter at launch. Revision 2 publication, anonymous server readback and the final native 300-question library view passed. Future reviewed library updates can reach phones without an APK update; compatible additions can apply while every active question is exactly unchanged. A changed, missing or malformed active question defers replacement without rewriting the saved session. The installed saved-session Resume card remained after this update. SQLite retains integrity/session data but grants no offline study access; final native offline/reconnect checks passed. See [INTERNET_REQUIRED.md](INTERNET_REQUIRED.md).

## Historical source references

The following official reference pages were checked on **2026-10-06** for exam structure/source attribution. This date does not establish current schedules, eligibility or requirements, and the added questions do not imply a new source verification date.

- [JLPT sections and timing](https://www.jlpt.jp/e/guideline/testsections.html) — The Japan Foundation / Japan Educational Exchanges and Services.
- [JPT composition](https://www.jptest.jp/en/test/composition.php) — JPT organizer.
- [About JFT-Basic](https://www.jpf.go.jp/jft-basic/e/about/index.html) — The Japan Foundation.
- [Specified Skilled Worker support](https://www.ssw.go.jp/en/) — Immigration Services Agency of Japan.

The questions are original practice text; official sources are not a license to copy exam questions. No visa guarantee, fixed legal field count or invented registration schedule is supplied. Michi is independent of the organizers and Japanese government; important requirements must be verified with official sources.
