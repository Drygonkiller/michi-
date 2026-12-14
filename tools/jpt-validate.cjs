#!/usr/bin/env node
'use strict';
const {validate,validatePublic}=require('./jpt-content.cjs');
try{const stage=process.argv.includes('--stage')?process.argv[process.argv.indexOf('--stage')+1]:'pilot';const release=process.argv.includes('--hosting')?validatePublic(stage):validate(stage);console.log(JSON.stringify({stage,counts:release.counts,mediaFiles:release.files.length,mediaBytes:release.mediaBytes,...(release.hostingFiles?{hostingFiles:release.hostingFiles,hostingBytes:release.hostingBytes}:{}),validation:'passed'}));}catch(error){console.error(error.message);process.exitCode=1;}
