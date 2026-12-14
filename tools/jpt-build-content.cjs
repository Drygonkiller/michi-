#!/usr/bin/env node
'use strict';
// Original Michi exercises. This authoring tool never reads the private YBM files.
const fs=require('node:fs');
const path=require('node:path');
const {MARKS_BY_LEVEL}=require('./jpt-content.cjs');
const root=path.resolve(__dirname,'..');
const mediaBaseUrl='https://michi-jpt-media-20261013.web.app';
const common={exam:'JPT',isActive:true,sourceType:'original',rightsStatus:'original',copyrightNotice:'Original Michi practice question; not an official JPT/YBM item.'};
const normal=(n,prompt,options,correctIndex,en,ne,type='grammar',releaseStage='pilot')=>({n,prompt,options,correctIndex,en,ne,type,releaseStage});
const n5=[
 normal(1,'毎朝、七時（　）起きます。',['を','に','が','と'],1,'Use に with a specific time: 七時に起きます.','निश्चित समय बताउँदा に प्रयोग हुन्छ: 七時に起きます।'),
 normal(2,'この白いかさは、私（　）です。',['の','を','へ','で'],0,'の can replace a possessed noun: 私の means mine.','の ले स्वामित्व जनाउँछ। 私の को अर्थ मेरो हो।'),
 normal(3,'昨日、友達と公園（　）行きました。',['の','が','へ','と'],2,'へ marks the destination of 行く.','へ ले 行く क्रियाको गन्तव्य जनाउँछ।'),
 normal(4,'「これは（　）ですか。」「りんごです。」',['いつ','だれ','どこ','何'],3,'何 asks what something is. The reply names an apple.','何 ले के हो भनेर सोध्छ। उत्तरमा स्याउको नाम दिइएको छ।'),
 normal(5,'「食べます」の辞書形はどれですか。',['食べた','食べる','食べて','食べない'],1,'The dictionary form of 食べます is 食べる.','食べます को शब्दकोश रूप 食べる हो।'),
 normal(6,'「寒いです」の過去の形を選んでください。',['寒いでした','寒かったです','寒くです','寒いかった'],1,'An い-adjective changes its final い to かった in the past.','い विशेषणको भूतकालमा अन्तिम い लाई かった बनाइन्छ।'),
 normal(7,'教室で写真を撮って（　）ですか。',['いい','いる','ある','なる'],0,'て-form + もいい asks permission; 撮っていいですか is also a natural shortened form.','て रूपपछि いいですか राखेर अनुमति सोध्न सकिन्छ।'),
 normal(8,'月曜日の次の日は何曜日ですか。',['水曜日','日曜日','土曜日','火曜日'],3,'Tuesday, 火曜日, is the day after Monday.','सोमबारपछिको दिन मंगलबार, 火曜日, हो।','reading'),
 normal(9,'三百円のノートを二冊買います。全部でいくらですか。',['三百円','五百円','六百円','九百円'],2,'300 yen × 2 notebooks = 600 yen.','३०० येनका दुई कापीको मूल्य ६०० येन हुन्छ।','reading'),
 normal(12,'ここは図書館です。大きな声で話さ（　）ください。',['ないで','なくて','ないと','ないに'],0,'ないでください politely asks someone not to do an action.','ないでください ले कुनै काम नगर्न विनम्र अनुरोध गर्छ।','grammar','final'),
 normal(13,'猫は箱の中に（　）。',['あります','います','します','読みます'],1,'Use います for the existence of people and animals.','मानिस र जनावरको अस्तित्व बताउन います प्रयोग हुन्छ।','grammar','final'),
 normal(14,'ミナさんは学校へ行く日は、バスに乗ります。日曜日は学校へ行きません。\nミナさんは日曜日に学校へ行きますか。',['バスで行きます','友達と行きます','はい、行きます','いいえ、行きません'],3,'The passage explicitly says she does not go to school on Sunday.','अनुच्छेदमा उनी आइतबार विद्यालय जाँदिनन् भनिएको छ।','reading','final'),
];
const n4=[
 normal(1,'天気予報で聞きました。明日は雨が降る（　）です。',['つもり','そう','ところ','ため'],1,'A plain verb + そうです reports something you heard.','साधारण क्रियारूपपछि そうです राख्दा सुनेको कुरा बताइन्छ।'),
 normal(2,'日本に来てから、一度も富士山を見た（　）がありません。',['もの','よう','こと','はず'],2,'た-form + ことがある describes an experience. ことがありません means no such experience.','た रूप + ことがある ले अनुभव जनाउँछ। ことがありません ले त्यस्तो अनुभव छैन भन्छ।'),
 normal(3,'忘れない（　）、手帳に書いておきます。',['ような','ための','ことの','ように'],3,'ないように expresses a goal of preventing an action: so that I do not forget.','ないように ले काम नहोस् भन्ने उद्देश्य जनाउँछ: नबिर्सियोस् भनेर।'),
 normal(4,'このボタンを押す（　）、ドアが自動で開きます。',['と','ながら','ため','ばかり'],0,'と describes an automatic or regular result: press the button and the door opens.','と ले स्वाभाविक वा नियमित परिणाम जनाउँछ: बटन थिच्दा ढोका खुल्छ।'),
 normal(5,'約束の時間に遅れない（　）、早く出発しましょう。',['そうで','ために','ながら','ところで'],1,'ないために gives a purpose: to avoid being late.','ないために ले उद्देश्य जनाउँछ: ढिलो नहोस् भनेर।'),
 normal(6,'部長は今、電話をして（　）です。',['みる','おく','いるところ','しまう'],2,'ているところです means an action is in progress right now.','ているところです ले अहिले नै काम भइरहेको छ भन्ने जनाउँछ।'),
 normal(7,'この漢字は難し（　）て、読めません。',['すぎ','そう','がり','らし'],0,'Adjective stem + すぎる means too much: 難しすぎる, too difficult.','विशेषणको मूलपछि すぎる राख्दा अत्यधिक भन्ने अर्थ हुन्छ: अति गाह्रो।'),
 normal(8,'「財布を電車に忘れてしまいました。」話し手の気持ちはどれですか。',['楽しみにしています','ほっとしています','うれしいです','困っています'],3,'てしまいました can express regret about an unwanted completed action. Losing a wallet causes trouble.','てしまいました ले अनिच्छित काम भइसकेकोमा पछुतो जनाउन सक्छ। पर्स छुट्दा समस्या हुन्छ।','reading'),
 normal(9,'今日は大切な約束があります。残業を頼まれましたが、できません。\nこの人は今日、どうしますか。',['残業をします','約束へ行きます','会社に泊まります','約束を忘れます'],1,'The person cannot work overtime because they have an important appointment.','महत्त्वपूर्ण भेट भएकाले उनी अतिरिक्त काम गर्न सक्दैनन् र भेटमा जान्छन्।','reading'),
 normal(12,'雨がやんだ（　）、散歩に出かけましょう。',['ながら','ばかり','ら','のに'],2,'た-form + ら gives a condition: when the rain stops.','た रूप + ら ले सर्त जनाउँछ: पानी रोकिएपछि।','grammar','final'),
 normal(13,'この薬は、一日に二回、食事の後で飲んでください。\nいつ薬を飲みますか。',['食事の前に二回','寝る前に一回','食事の後に一日二回','一時間ごと'],2,'The instructions say twice a day, after meals.','निर्देशनअनुसार औषधि दिनमा दुई पटक खाना खाएपछि खानुपर्छ।','reading','final'),
 normal(14,'アパートの窓から、海が（　）。',['見えます','見せます','見ます','見ています'],0,'見える describes something being visible. It takes が for the visible thing.','見える ले कुनै कुरा देखिने अवस्था जनाउँछ। देखिने वस्तुसँग が प्रयोग हुन्छ।','grammar','final'),
];
const special=[
 {level:'N5',n:10,scene:'apples',prompt:'絵を見て、音声の質問に答えてください。',speech:'絵を見てください。赤いりんごは、いくつありますか。',options:['一つ','二つ','三つ','四つ'],correctIndex:2,en:'There are three red apples and one green apple. Count only the red apples.',ne:'चित्रमा तीन रातो र एउटा हरियो स्याउ छन्। रातो स्याउ मात्र गन्नुहोस्।'},
 {level:'N5',n:11,scene:'clock',prompt:'時計を見て、音声の質問に答えてください。',speech:'時計を見てください。今、何時ですか。',options:['七時','七時半','八時半','六時半'],correctIndex:1,en:'The minute hand points to 6, and the hour hand is halfway between 7 and 8: 7:30.',ne:'मिनेट सुई ६ मा र घण्टा सुई ७ र ८ को बीचमा छ। समय साढे सात हो।'},
 {level:'N5',n:15,scene:'desk',prompt:'絵を見て、音声の質問に答えてください。',speech:'赤いかばんは、どこにありますか。',options:['机の上','机の下','いすの上','いすの下'],correctIndex:1,en:'The red bag is under the desk: 机の下.',ne:'रातो झोला टेबलमुनि छ: 机の下।',releaseStage:'final'},
 {level:'N4',n:10,scene:'bus',prompt:'時刻を見て、音声の質問に答えてください。',speech:'このバスは、八時十五分に出発して、九時五分に着きます。何分かかりますか。',options:['四十分','四十五分','五十分','六十分'],correctIndex:2,en:'From 08:15 to 09:05 is 50 minutes: 45 minutes to 09:00 plus 5 minutes.',ne:'८:१५ देखि ९:०५ सम्म ५० मिनेट हुन्छ: ९ बजेसम्म ४५ मिनेट र थप ५ मिनेट।'},
 {level:'N4',n:11,scene:'shop',prompt:'店の案内を見て、音声の質問に答えてください。',speech:'今日は月曜日です。この店は、火曜日が休みです。明日、この店に行けますか。',options:['はい、十時からです。','はい、十八時までです。','いいえ、明日は休みです。','いいえ、今日は休みです。'],correctIndex:2,en:'Tomorrow is Tuesday. The sign says the shop is closed on Tuesdays, so it is closed tomorrow.',ne:'आज सोमबार भएकाले भोलि मंगलबार हो। पसल मंगलबार बन्द हुने भएकाले भोलि जान मिल्दैन।'},
 {level:'N4',n:15,scene:'train',prompt:'路線図を見て、音声の質問に答えてください。',speech:'十四時に、エー駅を出ます。ビー駅まで十分、そこで六分待って、シー駅まで八分です。シー駅には、何時に着きますか。',options:['十四時十八分','十四時二十分','十四時二十二分','十四時二十四分'],correctIndex:3,en:'10 minutes travelling + 6 waiting + 8 travelling = 24 minutes, so arrival is 14:24.',ne:'यात्रा १० मिनेट, प्रतीक्षा ६ मिनेट र अर्को यात्रा ८ मिनेट गरी २४ मिनेट लाग्छ। पुग्ने समय १४:२४ हो।',releaseStage:'final'},
];
function question(level,item){const id=`michi-jpt-${level.toLowerCase()}-${String(item.n).padStart(3,'0')}`;return {...common,id,level,hasStar:level==='N5',sourceTest:`michi-original-elementary-${level.toLowerCase()}-20261211`,sourceQuestionNo:item.n,questionType:item.scene?'imageAudio':'normal',...(!item.scene&&{category:item.type}),marksPerQuestion:MARKS_BY_LEVEL[level],promptText:item.prompt,options:item.options,correctIndex:item.correctIndex,imagePath:item.scene?`/jpt/${level}/images/${id}.png`:null,audioPath:item.scene?`/jpt/${level}/audio/${id}.mp3`:null,explanation:{en:item.en,ne:item.ne},releaseStage:item.releaseStage||'pilot'};}
const questions=[...n5.map(q=>question('N5',q)),...n4.map(q=>question('N4',q)),...special.map(q=>question(q.level,q))].sort((a,b)=>a.level.localeCompare(b.level)||a.sourceQuestionNo-b.sourceQuestionNo);
const data={schemaVersion:2,revision:'michi-original-20261214-v2',mediaBaseUrl,rightsStatement:'All question wording, illustrations and speech scripts in this dataset were authored for Michi. No YBM content was imported. Synthetic speech uses Mei/Open JTalk; see hosted ATTRIBUTION.txt.',questions};
const output=path.join(root,'firebase','jpt');fs.mkdirSync(output,{recursive:true});
fs.writeFileSync(path.join(output,'questions.original.json'),JSON.stringify(data,null,2)+'\n');
fs.writeFileSync(path.join(output,'media-scripts.original.json'),JSON.stringify({mediaBaseUrl,items:special.map(q=>({id:`michi-jpt-${q.level.toLowerCase()}-${String(q.n).padStart(3,'0')}`,level:q.level,scene:q.scene,text:q.speech,releaseStage:q.releaseStage||'pilot'}))},null,2)+'\n');
console.log(JSON.stringify({questions:questions.length,pilot:questions.filter(q=>q.releaseStage==='pilot').length,finalAdditional:questions.filter(q=>q.releaseStage==='final').length,mediaPairs:special.length,mediaBaseUrl}));
