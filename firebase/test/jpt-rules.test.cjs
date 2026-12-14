'use strict';
const test = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const {initializeTestEnvironment, assertSucceeds, assertFails} = require('@firebase/rules-unit-testing');
const {doc, setDoc, getDoc, updateDoc, deleteDoc, collection, query, where, getDocs} = require('firebase/firestore');
let environment;
test.before(async () => {
  environment = await initializeTestEnvironment({
    projectId: 'demo-michi',
    firestore: {rules: fs.readFileSync(path.resolve(__dirname, '../../firestore.rules'), 'utf8')},
  });
});
test.after(async () => { await environment?.cleanup(); });
test.beforeEach(async () => {
  await environment.clearFirestore();
  await environment.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    for (const collectionName of ['jpt_levels', 'jpt_questions']) {
      await setDoc(doc(db, collectionName, 'active'), {isActive: true, level: 'N5'});
      await setDoc(doc(db, collectionName, 'draft'), {isActive: false, level: 'N5'});
    }
    await setDoc(doc(db, 'private_source/jpt'), {filename: 'private-source.docx'});
    await setDoc(doc(db, 'admins/owner'), {enabled: true});
  });
});

test('guests and learners can read active levels and questions only', async () => {
  for (const context of [environment.unauthenticatedContext(), environment.authenticatedContext('learner')]) {
    const db = context.firestore();
    for (const name of ['jpt_levels', 'jpt_questions']) {
      await assertSucceeds(getDoc(doc(db, name, 'active')));
      await assertFails(getDoc(doc(db, name, 'draft')));
      await assertSucceeds(getDocs(query(collection(db, name), where('isActive', '==', true))));
      await assertFails(getDocs(collection(db, name)));
    }
  }
});

test('JPT create, update and delete are denied even to a content admin', async () => {
  for (const context of [environment.unauthenticatedContext(),
    environment.authenticatedContext('learner'),
    environment.authenticatedContext('owner', {admin: true})]) {
    const db = context.firestore();
    for (const name of ['jpt_levels', 'jpt_questions']) {
      await assertFails(setDoc(doc(db, name, 'forbidden-probe'), {isActive: true}));
      await assertFails(updateDoc(doc(db, name, 'active'), {isActive: false}));
      await assertFails(deleteDoc(doc(db, name, 'active')));
    }
  }
});

test('private source data rejects all app and public reads and writes', async () => {
  for (const context of [environment.unauthenticatedContext(),
    environment.authenticatedContext('learner'),
    environment.authenticatedContext('owner', {admin: true})]) {
    const db = context.firestore();
    await assertFails(getDoc(doc(db, 'private_source/jpt')));
    await assertFails(setDoc(doc(db, 'private_source/new'), {isActive: true}));
    await assertFails(deleteDoc(doc(db, 'private_source/jpt')));
    await assertFails(getDoc(doc(db, 'private_source/jpt/originals/test')));
  }
});
