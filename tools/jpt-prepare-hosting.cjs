#!/usr/bin/env node
'use strict';
const fs=require('node:fs');
const path=require('node:path');
const {ROOT,PUBLIC_ROOT,safeMediaFile,validate,validatePublic,listFiles}=require('./jpt-content.cjs');
const stage=process.argv.includes('--stage')?process.argv[process.argv.indexOf('--stage')+1]:'pilot';
const release=validate(stage);
const allowed=new Set(['ATTRIBUTION.txt','index.html',...release.files.map(f=>f.path.slice(1))]);
// Never recursively delete a build tree. Fail if staging could expose extra content.
for(const file of listFiles(PUBLIC_ROOT)){const relative=path.relative(PUBLIC_ROOT,file).replaceAll(path.sep,'/');if(!allowed.has(relative))throw new Error(`Staging contains content outside ${stage}: ${relative}`);}
fs.mkdirSync(PUBLIC_ROOT,{recursive:true});
for(const media of release.files){const destination=safeMediaFile(media.path,PUBLIC_ROOT);fs.mkdirSync(path.dirname(destination),{recursive:true});fs.copyFileSync(safeMediaFile(media.path),destination);}
fs.copyFileSync(path.join(ROOT,'hosting','jpt-media','ATTRIBUTION.txt'),path.join(PUBLIC_ROOT,'ATTRIBUTION.txt'));
fs.writeFileSync(path.join(PUBLIC_ROOT,'index.html'),'<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Michi audio credits</title><body><main><h1>Michi original practice media</h1><p>Independent Japanese exercises. Not official JPT/YBM content.</p><p>Japanese synthetic speech: Mei / MMDAgent Project Team, Nagoya Institute of Technology, CC BY 3.0. Original Michi scripts; locally synthesized and MP3 encoded.</p><p><a href="/ATTRIBUTION.txt">Full audio and illustration credits</a></p></main></body></html>\n');
const checked=validatePublic(stage);
fs.writeFileSync(path.join(ROOT,'firebase','jpt',`levels.${stage}.json`),JSON.stringify(checked.levels,null,2)+'\n');
console.log(JSON.stringify({stage,counts:checked.counts,mediaBytes:checked.mediaBytes,hostingFiles:checked.hostingFiles,hostingBytes:checked.hostingBytes,privateSourcesExposed:false}));
