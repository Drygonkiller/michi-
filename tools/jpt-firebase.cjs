'use strict';
// Reuses the user's normal Firebase CLI login in memory. No key/token is exported.
const {createRequire}=require('node:module');
const path=require('node:path');
const {PROJECT}=require('./jpt-content.cjs');
let ready;
async function clients(){
  if(ready)return ready;
  const home=process.env.FIREBASE_TOOLS_PACKAGE||path.join(process.env.APPDATA||'', 'npm','node_modules','firebase-tools','package.json');
  const cliRequire=createRequire(home);
  const {getGlobalDefaultAccount}=cliRequire('./lib/auth');
  const account=getGlobalDefaultAccount();
  if(!account?.user||!account?.tokens)throw new Error('Use the existing Firebase CLI login before running the local importer. No service-account key is required.');
  await cliRequire('./lib/requireAuth').requireAuth({...account,project:PROJECT,nonInteractive:true});
  const {Client}=cliRequire('./lib/apiv2');
  ready={firestore:new Client({urlPrefix:'https://firestore.googleapis.com',apiVersion:'v1'}),rules:new Client({urlPrefix:'https://firebaserules.googleapis.com',apiVersion:'v1'}),billing:new Client({urlPrefix:'https://cloudbilling.googleapis.com',apiVersion:'v1'})};
  return ready;
}
const database=`projects/${PROJECT}/databases/(default)`;
function value(item){
  if(item===null)return {nullValue:null};
  if(typeof item==='boolean')return {booleanValue:item};
  if(typeof item==='number')return Number.isInteger(item)?{integerValue:String(item)}:{doubleValue:item};
  if(typeof item==='string')return {stringValue:item};
  if(Array.isArray(item))return {arrayValue:{values:item.map(value)}};
  if(typeof item==='object')return {mapValue:{fields:fields(item)}};
  throw new Error('Unsupported Firestore field value');
}
function fields(item){return Object.fromEntries(Object.entries(item).filter(([,v])=>v!==undefined).map(([k,v])=>[k,value(v)]));}
function decodeValue(item){
  if('nullValue'in item)return null;
  if('stringValue'in item)return item.stringValue;
  if('booleanValue'in item)return item.booleanValue;
  if('integerValue'in item)return Number(item.integerValue);
  if('doubleValue'in item)return item.doubleValue;
  if('timestampValue'in item)return item.timestampValue;
  if(item.arrayValue)return (item.arrayValue.values||[]).map(decodeValue);
  if(item.mapValue)return decodeFields(item.mapValue.fields||{});
  throw new Error('Unexpected Firestore response value');
}
const decodeFields=item=>Object.fromEntries(Object.entries(item).map(([k,v])=>[k,decodeValue(v)]));
async function list(collection){
  const {firestore}=await clients();let pageToken;const documents=[];
  do{const response=await firestore.get(`/${database}/documents/${collection}`,{queryParams:{pageSize:100,...(pageToken?{pageToken}:{})},resolveOnHTTPError:true});if(response.status!==200)throw new Error(`Cannot read ${collection}: HTTP ${response.status}`);documents.push(...(response.body.documents||[]));pageToken=response.body.nextPageToken;}while(pageToken);
  return documents;
}
async function assertSpark(){
  const {billing}=await clients();
  const response=await billing.get(`/projects/${PROJECT}/billingInfo`);
  if(response.body.billingEnabled!==false)throw new Error('The free setup requires billing to remain disabled for this project. No JPT writes performed.');
  return {projectId:PROJECT,billingEnabled:false,checkedAt:new Date().toISOString()};
}
module.exports={clients,database,fields,decodeFields,list,assertSpark};
