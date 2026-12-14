# JPT content update, December 14, 2026

The [source QA report](../QA-REPORT.md) records the eight files reviewed, the question ranges that need human review, the missing Test 3 question document, and the rights decision. The app uses independently written Michi questions.

The Firestore pilot in `michi-japan-prep-20261013` was refreshed in place. It contains 11 N4 and 11 N5 questions. Each level has nine normal questions and two with images and audio. N1–N3 show Coming soon. Read-back compared every published field, including options, correct indices and marks, and verified the checksums of all eight hosted media files. The [pilot receipt](jpt-pilot-verification.json) lists every question ID.

The question schema records a question type and marks per question. The category field preserves reading and grammar labels in study progress. The app also accepts the earlier records. Three independently written prompts or sets of distractors were clarified while keeping the question IDs and correct answers.

The project remains on Spark. Original audio and images use the existing dedicated Firebase Hosting site. The YBM documents and recordings remain in private local storage.
