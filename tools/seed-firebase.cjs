#!/usr/bin/env node
'use strict';
const {createRequire}=require('node:module');
const {resolve}=require('node:path');
const {readFileSync}=require('node:fs');
const {gzipSync}=require('node:zlib');
const functionsRequire=createRequire(resolve(__dirname,'../firebase/functions/package.json'));
const {initializeApp,applicationDefault}=functionsRequire('firebase-admin/app');
const {getAuth}=functionsRequire('firebase-admin/auth');
const {getFirestore,FieldValue}=functionsRequire('firebase-admin/firestore');
const {getStorage}=functionsRequire('firebase-admin/storage');
const {validatePackage,questionMembership}=require('../firebase/functions/validation');
const args=process.argv.slice(2);
const flag=name=>args.includes(name);
const value=name=>args.includes(name)?args[args.indexOf(name)+1]:undefined;
const projectId=value('--project');
if(!projectId) {
  console.error('Usage: node tools/seed-firebase.cjs --project PROJECT_ID [--admin UID | --revoke UID] [--catalog] [--starter-drafts] [--package FILE --package-id ID --title TITLE --version NUMBER --bucket BUCKET]');
  process.exit(1);
}
initializeApp({credential:applicationDefault(),projectId,storageBucket:value('--bucket')});
const db=getFirestore();
async function main() {
  const adminUid=value('--admin'),revokeUid=value('--revoke');
  if(adminUid||revokeUid) {
    const uid=adminUid||revokeUid;
    const account=await getAuth().getUser(uid);
    const claims={...account.customClaims};
    if(adminUid) claims.admin=true; else delete claims.admin;
    await getAuth().setCustomUserClaims(uid,claims);
    await db.doc(`admins/${uid}`).set({enabled:!!adminUid,updatedAt:FieldValue.serverTimestamp(),seededBy:'project-owner-cli'});
    console.log(adminUid?'Administrator approved. Sign out and back in to refresh the claim.':'Administrator access revoked.');
  }
  if(flag('--catalog')) {
    const catalog=JSON.parse(readFileSync(resolve(__dirname,'../assets/content/catalog.json'),'utf8'));
    const mapping={sources:'official_sources',sswFields:'ssw_fields',examConfigs:'exam_configs'};
    const batch=db.batch();
    for(const [key,collection] of Object.entries(mapping)) {
      for(const item of catalog[key]||[]) {
        if(!item.id) throw new Error(`Catalog ${key} item is missing an ID.`);
        // Preserve owner edits: this bootstrap only creates missing documents.
        const ref=db.doc(`${collection}/${item.id}`);
        if(!(await ref.get()).exists) batch.set(ref,{...item,isPublished:true,updatedAt:FieldValue.serverTimestamp()});
      }
    }
    await batch.commit();
    console.log('Catalog bootstrap complete. Official sources, SSW fields and exam configurations created where absent.');
  }
  if(flag('--starter-drafts')) {
    const pack=JSON.parse(readFileSync(resolve(__dirname,'../assets/content/starter.json'),'utf8'));
    for(let start=0;start<pack.questions.length;start+=400) {
      const batch=db.batch();
      for(const question of pack.questions.slice(start,start+400)) {
        const ref=db.doc(`content_drafts/${question.id}`);
        if(!(await ref.get()).exists) batch.set(ref,{...question,isPublished:false,reviewStatus:'draft',updatedAt:FieldValue.serverTimestamp()});
      }
      await batch.commit();
    }
    console.log('Original starter questions added to the review queue. Academic approval is required before publication.');
  }
  const packageFile=value('--package');
  if(packageFile) {
    if(!value('--bucket')) throw new Error('--bucket is required for package publication. Copy the exact bucket name from Firebase Storage.');
    const file=readFileSync(resolve(packageFile));
    let payload;
    let bytes;
    if(packageFile.endsWith('.gz')) { bytes=file; }
    else {
      payload=JSON.parse(file.toString('utf8'));
      bytes=gzipSync(Buffer.from(JSON.stringify({questions:Array.isArray(payload)?payload:payload.questions})));
    }
    const manifest={id:value('--package-id'),title:value('--title'),version:Number(value('--version')),exam:value('--exam')||'mixed',level:value('--level')||'',category:value('--category')||'all'};
    const result=validatePackage(bytes,manifest);
    const filePath=`packages/${manifest.id}/${manifest.version}/questions.json.gz`;
    const current=await db.doc(`content_manifests/${manifest.id}`).get();
    if(current.exists && current.data().version>=manifest.version) throw new Error('Increase the package version.');
    await getStorage().bucket().file(filePath).save(bytes,{resumable:false,preconditionOpts:{ifGenerationMatch:0},metadata:{contentType:'application/gzip',metadata:{checksum:result.checksum,copyrightValidated:'true'}}});
    const published={...manifest,packageId:manifest.id,filePath,fileSize:result.fileSize,checksum:result.checksum,questionCount:result.questionCount,isPublished:true,minimumAppVersion:'1.0.0',createdAt:FieldValue.serverTimestamp(),updatedAt:FieldValue.serverTimestamp(),publishedBy:'project-owner-cli'};
    await db.runTransaction(async tx=>{
      const current=await tx.get(db.doc(`content_manifests/${manifest.id}`));
      if(current.exists && current.data().version>=manifest.version) throw new Error('Concurrent publication detected; increase version.');
      tx.set(db.doc(`content_releases/${manifest.id}/versions/${manifest.version}`),published);
      tx.set(db.doc(`content_manifests/${manifest.id}`),published);
      for(const [prefix,hashes] of Object.entries(questionMembership(result.questions))) {
        tx.set(db.doc(`question_membership/${prefix}`),{packages:{[manifest.id]:hashes}},{merge:true});
      }
    });
    console.log(`Published ${manifest.id} v${manifest.version}: ${result.questionCount} reviewed questions; SHA-256 ${result.checksum}.`);
  }
}
main().then(()=>process.exit(0)).catch(error=>{
  console.error(error.validationErrors?.join('\n') || error.message || 'Bootstrap failed.');
  process.exit(1);
});
