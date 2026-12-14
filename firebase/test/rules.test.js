'use strict';
const {readFileSync}=require('node:fs');
const {resolve}=require('node:path');
const test=require('node:test');
const {initializeTestEnvironment,assertSucceeds,assertFails}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc,deleteDoc,serverTimestamp,collection,getDocs,query,where}=require('firebase/firestore');
const {ref,uploadBytes,getBytes}=require('firebase/storage');
let env;
const projectRoot=resolve(__dirname,'../..');
test.before(async()=>{
  env=await initializeTestEnvironment({projectId:'demo-michi',firestore:{rules:readFileSync(resolve(projectRoot,'firestore.rules'),'utf8')},storage:{rules:readFileSync(resolve(projectRoot,'storage.rules'),'utf8')}});
});
test.after(async()=>{await env?.cleanup();});
test.beforeEach(async()=>{
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    await setDoc(doc(db,'admins/owner'),{enabled:true});
    await setDoc(doc(db,'content_manifests/published'),{isPublished:true,version:1});
    await setDoc(doc(db,'content_manifests/draft'),{isPublished:false,version:1});
    await setDoc(doc(db,'official_sources/source1'),{isPublished:true,title:'Verified source'});
    await setDoc(doc(db,'online_library/current'),{isPublished:true,revision:2});
    await setDoc(doc(db,'online_library/draft'),{isPublished:false,revision:3});
    await setDoc(doc(db,'online_library_pages/r2-questions-001'),{isPublished:true,revision:2,payload:'{}'});
    await setDoc(doc(db,'online_library_pages/r3-draft'),{isPublished:false,revision:3,payload:'{}'});
  });
});
const auth=(uid,claims={})=>env.authenticatedContext(uid,claims);
const sync=payload=>({payload,clientUpdatedAt:'2026-10-06T12:00:00Z',syncedAt:serverTimestamp()});
const attempt=()=>({id:'a1',questionId:'q1',exam:'jlpt',level:'N5',category:'grammar',answer:['a'],correct:true,seconds:30,studiedAt:'2026-10-06T12:00:00Z',day:'2026-10-06'});
test('guest may read published metadata but may not read drafts',async()=>{
  const db=env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(db,'content_manifests/published')));
  await assertFails(getDoc(doc(db,'content_manifests/draft')));
  await assertSucceeds(getDocs(query(collection(db,'content_manifests'),where('isPublished','==',true))));
});
test('owner approval requires both signed claim and enabled allowlist',async()=>{
  const record={title:'New source',isPublished:true,updatedAt:serverTimestamp()};
  await assertFails(setDoc(doc(auth('owner').firestore(),'official_sources/new'),record));
  await assertFails(setDoc(doc(auth('outsider',{admin:true}).firestore(),'official_sources/new'),record));
  await assertSucceeds(setDoc(doc(auth('owner',{admin:true}).firestore(),'official_sources/new'),record));
});
test('online library permits published point reads but rejects drafts, scans and client writes',async()=>{
  const guest=env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(guest,'online_library/current')));
  await assertSucceeds(getDoc(doc(guest,'online_library_pages/r2-questions-001')));
  await assertFails(getDoc(doc(guest,'online_library/draft')));
  await assertFails(getDoc(doc(guest,'online_library_pages/r3-draft')));
  await assertFails(getDocs(collection(guest,'online_library_pages')));
  await assertFails(setDoc(doc(auth('learner').firestore(),'online_library/current'),{isPublished:true,revision:999}));
  await assertFails(setDoc(doc(auth('owner',{admin:true}).firestore(),'online_library_pages/forged'),{isPublished:true,payload:'{}'}));
});
test('learner cannot self-grant admin, forge subscriptions or leaderboard',async()=>{
  const db=auth('learner').firestore();
  await assertFails(setDoc(doc(db,'admins/learner'),{enabled:true}));
  await assertFails(setDoc(doc(db,'subscriptions/learner'),{premium:true}));
  await assertFails(setDoc(doc(db,'leaderboards/2026-10-05/entries/learner'),{score:999999}));
  await assertFails(setDoc(doc(db,'question_membership/00'),{packages:{invented:['fake']}}));
  await assertFails(getDoc(doc(db,'question_membership/00')));
});
test('personal sync is isolated; append-only progress resists overwrites',async()=>{
  const learner=auth('learner').firestore(),other=auth('other').firestore();
  await assertSucceeds(setDoc(doc(learner,'users/learner/progress/a1'),sync(attempt())));
  await assertFails(getDoc(doc(other,'users/learner/progress/a1')));
  await assertFails(setDoc(doc(other,'users/learner/notes/n1'),sync({text:'steal'})));
  await assertFails(setDoc(doc(learner,'users/learner/progress/a1'),sync({...attempt(),correct:false})));
  await assertFails(deleteDoc(doc(learner,'users/learner/progress/a1')));
});
test('timestamps and protected profile fields cannot be forged',async()=>{
  const db=auth('learner').firestore();
  await assertSucceeds(setDoc(doc(db,'users/learner'),{displayName:'Learner',settings:{language:'en'},updatedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(db,'users/learner'),{displayName:'Learner',settings:{},admin:true,updatedAt:serverTimestamp()}));
  await assertFails(setDoc(doc(db,'users/learner/notes/n1'),{payload:{text:'note'},clientUpdatedAt:'2026-10-06',syncedAt:'fake'}));
});
test('account preferences accept known typed settings and deny nested authority or corrupt types',async()=>{
  const db=auth('learner').firestore();
  const profile=settings=>({displayName:'Learner',settings,updatedAt:serverTimestamp()});
  await assertSucceeds(setDoc(doc(db,'users/learner'),profile({language:'ja',goal:20,analytics:false,theme:'Dark',translations:true})));
  await assertFails(setDoc(doc(db,'users/learner'),profile({admin:true})));
  await assertFails(setDoc(doc(db,'users/learner'),profile({analytics:'false'})));
  await assertFails(setDoc(doc(db,'users/learner'),profile({goal:-1})));
  await assertFails(setDoc(doc(db,'users/learner'),profile({goal:'20'})));
  await assertFails(setDoc(doc(db,'users/learner'),profile({theme:{unsafe:'nested'}})));
  await assertFails(setDoc(doc(auth('other').firestore(),'users/learner'),profile({language:'en'})));
});
test('question reports cannot impersonate another user or mark themselves fixed',async()=>{
  const db=auth('learner').firestore();
  const report={uid:'learner',questionId:'q1',reason:'typo',details:'Original report',status:'Open',createdAt:serverTimestamp()};
  await assertSucceeds(setDoc(doc(db,'question_reports/r1'),report));
  await assertFails(setDoc(doc(db,'question_reports/r2'),{...report,uid:'other'}));
  await assertFails(setDoc(doc(db,'question_reports/r1'),{...report,status:'Fixed'}));
});
test('even admins cannot bypass package validation by writing manifests',async()=>{
  const db=auth('owner',{admin:true}).firestore();
  await assertFails(setDoc(doc(db,'content_manifests/direct'),{isPublished:true,version:1}));
  await assertFails(setDoc(doc(db,'content_drafts/restricted'),{isPublished:false,copyrightStatus:'restricted',updatedAt:serverTimestamp()}));
});
test('storage staging is admin-owned and publication paths are immutable',async()=>{
  const owner=auth('owner',{admin:true}).storage();
  const learner=auth('learner').storage();
  await assertSucceeds(uploadBytes(ref(owner,'staging/owner/pack.json.gz'),new Uint8Array([1,2,3]),{contentType:'application/gzip'}));
  await assertFails(uploadBytes(ref(learner,'staging/learner/pack.json.gz'),new Uint8Array([1]),{contentType:'application/gzip'}));
  await assertFails(uploadBytes(ref(owner,'packages/published/1/questions.json.gz'),new Uint8Array([1]),{contentType:'application/gzip'}));
});
test('unpublished package and private user media are not public',async()=>{
  await env.withSecurityRulesDisabled(async ctx=>{
    await uploadBytes(ref(ctx.storage(),'packages/draft/1/questions.json.gz'),new Uint8Array([1]),{contentType:'application/gzip'});
    await uploadBytes(ref(ctx.storage(),'users/learner/avatar.png'),new Uint8Array([1]),{contentType:'image/png'});
  });
  const guest=env.unauthenticatedContext().storage();
  await assertFails(getBytes(ref(guest,'packages/draft/1/questions.json.gz')));
  await assertFails(getBytes(ref(auth('other').storage(),'users/learner/avatar.png')));
});
test('only the current published Storage version is publicly readable',async()=>{
  await env.withSecurityRulesDisabled(async ctx=>{
    await uploadBytes(ref(ctx.storage(),'packages/published/1/questions.json.gz'),new Uint8Array([1]),{contentType:'application/gzip'});
    await uploadBytes(ref(ctx.storage(),'packages/published/2/questions.json.gz'),new Uint8Array([1]),{contentType:'application/gzip'});
  });
  const guest=env.unauthenticatedContext().storage();
  await assertSucceeds(getBytes(ref(guest,'packages/published/1/questions.json.gz')));
  await assertFails(getBytes(ref(guest,'packages/published/2/questions.json.gz')));
});
