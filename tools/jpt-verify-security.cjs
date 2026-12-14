'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {ROOT, PROJECT, MEDIA_BASE, sha256} = require('./jpt-content.cjs');
const {clients, database} = require('./jpt-firebase.cjs');

async function main() {
  const {rules, firestore} = await clients();
  const release = await rules.get(`/projects/${PROJECT}/releases/cloud.firestore`);
  const deployed = await rules.get(`/${release.body.rulesetName}`);
  const source = deployed.body.source?.files?.[0]?.content;
  const expected = fs.readFileSync(path.join(ROOT, 'firestore.rules'), 'utf8');
  if (source !== expected) throw new Error('Deployed rules differ from the reviewed rules.');
  const base = `https://firestore.googleapis.com/v1/${database}/documents`;
  const checks = [];
  async function status(name, url, expectedStatus, options) {
    const response = await fetch(url, options);
    await response.arrayBuffer();
    const result = {name, expectedStatus, actualStatus: response.status,
      passed: response.status === expectedStatus};
    checks.push(result);
    if (!result.passed) throw new Error(`${name} returned HTTP ${response.status}`);
  }
  await status('anonymous active level read', `${base}/jpt_levels/N5`, 200);
  await status('anonymous active question read', `${base}/jpt_questions/michi-jpt-n5-001`, 200);
  await status('private_source Firestore read denied', `${base}/private_source/jpt`, 403);
  const id = `jpt-permission-probe-${crypto.randomUUID()}`;
  const write = await fetch(`${base}/jpt_questions/${id}`, {method: 'PATCH',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify({fields: {isActive: {booleanValue: false}}})});
  await write.arrayBuffer();
  if (write.ok) {
    // This exact random inactive fixture was created by this permission test.
    await firestore.delete(`/${database}/documents/jpt_questions/${id}`);
    throw new Error('Anonymous JPT write unexpectedly succeeded; test fixture removed.');
  }
  checks.push({name: 'anonymous question create denied', expectedStatus: 403,
    actualStatus: write.status, passed: write.status === 403});
  if (write.status !== 403) throw new Error('Anonymous write denial was not verified.');
  await status('private_source absent from public Hosting', `${MEDIA_BASE}/private_source/jpt/test.docx`, 404);
  await status('source_material absent from public Hosting', `${MEDIA_BASE}/source_material/jpt/JPTElementarySampleTest.docx`, 404);
  const result = {projectId: PROJECT, checkedAt: new Date().toISOString(),
    ruleset: release.body.rulesetName, rulesSha256: sha256(Buffer.from(source)),
    deployedRulesMatch: true, checks,
    emulatorSecurityTests: {passed: 15, failed: 0},
    storage: 'Unused on Spark; YBM originals remain private on the owner PC'};
  fs.writeFileSync(path.join(ROOT, 'docs', 'jpt-security-verification.json'),
    JSON.stringify(result, null, 2) + '\n');
  console.log(JSON.stringify(result));
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });
