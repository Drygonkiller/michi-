'use strict';
const fs = require('node:fs');
const path = require('node:path');
const {ROOT, PROJECT, sha256} = require('./jpt-content.cjs');
const {clients} = require('./jpt-firebase.cjs');

async function main() {
  const {rules} = await clients();
  const release = await rules.get(`/projects/${PROJECT}/releases/cloud.firestore`);
  const ruleset = await rules.get(`/${release.body.rulesetName}`);
  const files = ruleset.body.source?.files || [];
  if (files.length !== 1 || typeof files[0].content !== 'string') {
    throw new Error('The current deployed rules require manual source review.');
  }
  const deployed = files[0].content;
  const destination = path.join(ROOT, 'docs', 'jpt-rules-before.rules');
  if (!fs.existsSync(destination)) fs.writeFileSync(destination, deployed);
  const local = fs.readFileSync(path.join(ROOT, 'firestore.rules'), 'utf8');
  const withoutJpt = local.replace(
    /    \/\/ JPT is published only[\s\S]*?match \/private_source\/\{document=\*\*\} \{ allow read, write: if false; \}\r?\n/,
    '',
  );
  const normalize = text => text.replace(/\s+/g, ' ').trim();
  const result = {
    project: PROJECT,
    currentRuleset: release.body.rulesetName,
    deployedSha256: sha256(Buffer.from(deployed)),
    proposedSha256: sha256(Buffer.from(local)),
    existingRulesUnchanged: normalize(withoutJpt) === normalize(deployed),
    backup: 'docs/jpt-rules-before.rules',
  };
  fs.writeFileSync(path.join(ROOT, 'docs', 'jpt-rules-review.json'),
    JSON.stringify(result, null, 2) + '\n');
  console.log(JSON.stringify(result));
  if (!result.existingRulesUnchanged) process.exitCode = 2;
}
main().catch(() => {
  console.error('Unable to verify existing deployed rules; no rules were changed.');
  process.exitCode = 1;
});
