'use strict';
const fs = require('node:fs');
const path = require('node:path');
const {ROOT} = require('./jpt-content.cjs');
const {assertSpark} = require('./jpt-firebase.cjs');
assertSpark().then(result => {
  fs.writeFileSync(path.join(ROOT, 'docs', 'jpt-free-plan-verification.json'),
    JSON.stringify(result, null, 2) + '\n');
  console.log(JSON.stringify(result));
}).catch(() => {
  console.error('Project billing-disabled status was not verified; no JPT writes were performed.');
  process.exitCode = 1;
});
