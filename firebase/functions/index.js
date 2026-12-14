'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getAuth} = require('firebase-admin/auth');
const {getStorage} = require('firebase-admin/storage');
const {getMessaging} = require('firebase-admin/messaging');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const {validatePackage, cappedDailyScore, questionMembership, ID} = require('./validation');
initializeApp();
const db = getFirestore();
const options = {region:'asia-northeast1', enforceAppCheck:true, maxInstances:10};

async function requireAdmin(request) {
  if (!request.auth || request.auth.token.admin !== true) throw new HttpsError('permission-denied','Owner-approved administrator access is required.');
  const approved = await db.doc(`admins/${request.auth.uid}`).get();
  if (approved.data()?.enabled !== true) throw new HttpsError('permission-denied','Administrator access has been disabled.');
  return request.auth.uid;
}

exports.publishPackage = onCall({...options, timeoutSeconds:300, memory:'1GiB'}, async request => {
  const uid = await requireAdmin(request);
  const {stagingPath, manifest} = request.data || {};
  if (typeof stagingPath !== 'string' || !stagingPath.startsWith(`staging/${uid}/`) || !/^staging\/[a-zA-Z0-9_-]+\/[a-zA-Z0-9_\-.]+$/.test(stagingPath)) throw new HttpsError('invalid-argument','Invalid staging path.');
  const bucket = getStorage().bucket();
  const staged = bucket.file(stagingPath);
  const [metadata] = await staged.getMetadata();
  if (Number(metadata.size) > 32*1024*1024) throw new HttpsError('invalid-argument','Package exceeds 32 MB.');
  const [bytes] = await staged.download();
  let validated;
  try { validated = validatePackage(bytes, manifest); }
  catch (error) { throw new HttpsError('invalid-argument', error.message, error.validationErrors || []); }
  const id = manifest.packageId || manifest.id;
  const filePath = `packages/${id}/${manifest.version}/questions.json.gz`;
  const existing = await db.doc(`content_manifests/${id}`).get();
  if (existing.exists && existing.data().version >= manifest.version) throw new HttpsError('already-exists','Increase package version to preserve immutable releases.');
  await bucket.file(filePath).save(bytes, {resumable:false, preconditionOpts:{ifGenerationMatch:0}, metadata:{contentType:'application/gzip',cacheControl:'public,max-age=3600',metadata:{checksum:validated.checksum,copyrightValidated:'true'}}});
  const published = {
    packageId:id, id, title:String(manifest.title || id).slice(0,120), exam:String(manifest.exam || 'JLPT'),
    level:String(manifest.level || ''), category:String(manifest.category || ''), version:manifest.version,
    filePath, fileSize:validated.fileSize, checksum:validated.checksum, questionCount:validated.questionCount,
    releaseNotes:String(manifest.releaseNotes || '').slice(0,2000), minimumAppVersion:String(manifest.minimumAppVersion || '1.0.0'),
    isPublished:true, createdAt:FieldValue.serverTimestamp(), updatedAt:FieldValue.serverTimestamp(), publishedBy:uid,
  };
  await db.runTransaction(async tx => {
    const current=await tx.get(db.doc(`content_manifests/${id}`));
    if(current.exists && current.data().version>=manifest.version) throw new HttpsError('already-exists','A newer release was published during upload. Increase the package version.');
    tx.set(db.doc(`content_releases/${id}/versions/${manifest.version}`),published);
    tx.set(db.doc(`content_manifests/${id}`),published);
    for(const [prefix,hashes] of Object.entries(questionMembership(validated.questions))) {
      tx.set(db.doc(`question_membership/${prefix}`),{packages:{[id]:hashes}},{merge:true});
    }
    tx.create(db.collection('admin_audit').doc(),{action:'publish_package',packageId:id,version:manifest.version,actor:uid,at:FieldValue.serverTimestamp()});
  });
  await staged.delete().catch(() => {});
  return {packageId:id,version:manifest.version,questionCount:validated.questionCount,checksum:validated.checksum,warnings:validated.warnings.slice(0,50)};
});

exports.setPackagePublication = onCall(options, async request => {
  const uid = await requireAdmin(request);
  const {packageId,isPublished} = request.data || {};
  if (!ID.test(packageId || '') || typeof isPublished !== 'boolean') throw new HttpsError('invalid-argument','Invalid publication request.');
  await db.doc(`content_manifests/${packageId}`).update({isPublished,updatedAt:FieldValue.serverTimestamp()});
  await db.collection('admin_audit').add({actor:uid,action:isPublished?'republish_package':'unpublish_package',packageId,at:FieldValue.serverTimestamp()});
  return {ok:true};
});

// Entire user tree is deleted before Auth. A failure leaves the account available
// for retry. Raw tokens and private notes are never written to logs.
exports.deleteMyAccount = onCall({...options,timeoutSeconds:300}, async request => {
  if (!request.auth) throw new HttpsError('unauthenticated','Sign in before deleting the account.');
  const uid = request.auth.uid;
  if (!Number.isFinite(request.auth.token.auth_time) || Date.now()/1000 - request.auth.token.auth_time > 300) throw new HttpsError('failed-precondition','Sign in again to confirm account deletion.');
  const admin = await db.doc(`admins/${uid}`).get();
  if (admin.exists && admin.data().enabled) throw new HttpsError('failed-precondition','Transfer ownership and revoke administrator access before deleting this account.');
  await db.recursiveDelete(db.doc(`users/${uid}`));
  const reports = await db.collection('question_reports').where('uid','==',uid).get();
  const entries = await db.collectionGroup('entries').where('uid','==',uid).get();
  for (const documents of [reports.docs]) {
    for (let i=0;i<documents.length;i+=400) {
      const batch = db.batch();
      documents.slice(i,i+400).forEach(doc => batch.delete(doc.ref));
      await batch.commit();
    }
  }
  for(const entry of entries.docs) await db.recursiveDelete(entry.ref);
  await db.doc(`admins/${uid}`).delete();
  await db.recursiveDelete(db.doc(`subscriptions/${uid}`));
  await getStorage().bucket().deleteFiles({prefix:`users/${uid}/`,force:true});
  await getAuth().deleteUser(uid);
  return {deleted:true};
});

exports.sendAnnouncement = onCall(options, async request => {
  const uid = await requireAdmin(request);
  const {announcementId,topic} = request.data || {};
  if (!ID.test(announcementId || '') || !['content','exam','study'].includes(topic)) throw new HttpsError('invalid-argument','Choose a published announcement and consent topic.');
  const ref = db.doc(`announcements/${announcementId}`);
  const announcement = await ref.get();
  if (!announcement.exists || announcement.data().isPublished !== true) throw new HttpsError('failed-precondition','Publish the announcement first.');
  const reservation = db.doc(`notification_dispatches/${announcementId}_${topic}`);
  await db.runTransaction(async tx => {
    if ((await tx.get(reservation)).exists) throw new HttpsError('already-exists','This announcement was already dispatched.');
    tx.create(reservation,{actor:uid,topic,at:FieldValue.serverTimestamp()});
  });
  // Send only to device records explicitly opted into this category. Topic
  // subscriptions alone could outlive account deletion on an offline device.
  let after;
  let sent=0;
  for (;;) {
    let query=db.collectionGroup('devices').where('topics','array-contains',topic).orderBy('__name__').limit(400);
    if (after) query=query.startAfter(after);
    const devices=await query.get();
    if (devices.empty) break;
    const tokens=devices.docs.map(doc=>doc.data().token).filter(Boolean);
    if(tokens.length) {
      const result=await getMessaging().sendEachForMulticast({tokens,notification:{title:String(announcement.data().title || 'Michi').slice(0,120),body:String(announcement.data().body || '').slice(0,500)},data:{announcementId,category:topic}});
      sent+=result.successCount;
    }
    after=devices.docs.at(-1);
    if(devices.size<400) break;
  }
  await reservation.update({sent,completedAt:FieldValue.serverTimestamp()});
  return {sent};
});

exports.scoreStudyActivity = onDocumentCreated({document:'users/{uid}/progress/{attemptId}',region:'asia-northeast1',maxInstances:10}, async event => {
  const attempt = event.data?.data()?.payload;
  if(!attempt || !/^\d{4}-\d{2}-\d{2}$/.test(attempt.day || '')) return;
  const studyDate = new Date(`${attempt.day}T00:00:00Z`);
  // Backdated/future records remain useful for personal sync but earn no rank.
  if(Math.abs(Date.now() - studyDate.getTime()) > 48*3600*1000) return;
  const day = new Date(studyDate);
  day.setUTCDate(day.getUTCDate()-((day.getUTCDay()+6)%7));
  const week = day.toISOString().slice(0,10);
  const {uid} = event.params;
  const scoreRef = db.doc(`leaderboards/${week}/entries/${uid}`);
  const markerRef = scoreRef.collection('days').doc(attempt.day);
  const answerKey = require('node:crypto').createHash('sha256').update(String(attempt.questionId)).digest('hex');
  // Numeric leaderboard writes are impossible from clients, and inventing
  // arbitrary question IDs also earns no score. Membership is server-managed
  // during publication and requires a currently published package.
  const membership=await db.doc(`question_membership/${answerKey.slice(0,2)}`).get();
  const matching=Object.entries(membership.data()?.packages || {}).filter(([,hashes])=>hashes.includes(answerKey)).map(([id])=>id);
  if(matching.length===0) return;
  let eligible=false;
  for(const packageId of matching) {
    if((await db.doc(`content_manifests/${packageId}`).get()).data()?.isPublished===true) { eligible=true; break; }
  }
  if(!eligible) return;
  await db.runTransaction(async tx => {
    const marker = await tx.get(markerRef);
    const entry = await tx.get(scoreRef);
    const seen = marker.data()?.questions || [];
    if(seen.includes(answerKey) || seen.length>=40) return;
    const next = [...seen,answerKey];
    const delta=cappedDailyScore(next.map(questionId=>({questionId})))-cappedDailyScore(seen.map(questionId=>({questionId})));
    tx.set(markerRef,{questions:next,updatedAt:FieldValue.serverTimestamp()});
    tx.set(scoreRef,{uid,displayName:'Learner',score:Math.min(1400,(entry.data()?.score || 0)+delta),updatedAt:FieldValue.serverTimestamp()});
  });
});
