'use strict';
process.env.GCLOUD_PROJECT='demo-michi';
const test=require('node:test');
const assert=require('node:assert/strict');
const functions=require('../index');
for(const name of ['publishPackage','setPackagePublication','sendAnnouncement']) {
  test(`${name} denies unauthenticated and ordinary learners before data access`,async()=>{
    await assert.rejects(functions[name].run({auth:null,data:{}}),{code:'permission-denied'});
    await assert.rejects(functions[name].run({auth:{uid:'learner',token:{}},data:{}}),{code:'permission-denied'});
  });
}
test('account deletion requires an authenticated user',async()=>{
  await assert.rejects(functions.deleteMyAccount.run({auth:null,data:{}}),{code:'unauthenticated'});
});
test('account deletion rejects a stale authentication before deleting any data',async()=>{
  await assert.rejects(functions.deleteMyAccount.run({auth:{uid:'learner',token:{auth_time:Math.floor(Date.now()/1000)-600}},data:{}}),{code:'failed-precondition'});
});
