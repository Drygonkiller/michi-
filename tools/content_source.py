"""Original authoring source for Michi's starter collection; no runtime network calls.

Run from the repository root: python tools/content_source.py
This intentionally small collection demonstrates learning flows. It is not an
official examination, a full syllabus, or an independently reviewed question bank.
"""
from pathlib import Path
import gzip
import hashlib
import json
import random
import unicodedata
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "content"
QUESTIONS = []
BASE_INSTRUCTION = {
    "en": "Read the Japanese question and choose the best answer.",
    "ne": "जापानी प्रश्न पढेर सबैभन्दा उपयुक्त उत्तर छान्नुहोस्।",
    "hi": "जापानी प्रश्न पढ़कर सबसे उपयुक्त उत्तर चुनें।",
}


def q(id, exam, level, category, type, prompt, options, answers,
      en, ja, ne, hi, *, field="", furigana="", passage="", image=None,
      tags=(), instruction=None, lesson="", estimated=45):
    opts = [{"id": chr(97+i), "text": text} for i, text in enumerate(options)]
    if isinstance(answers, int):
        answers = [opts[answers]["id"]]
    elif isinstance(answers, str):
        answers = [answers]
    else:
        answers = [opts[x]["id"] if isinstance(x, int) else x for x in answers]
    # Keep stable IDs while varying display order; avoid a predictable answer slot.
    random.Random(id).shuffle(opts)
    localized = dict(instruction or BASE_INSTRUCTION)
    localized["ja"] = prompt
    QUESTIONS.append({
        "id": id, "exam": exam, "level": level, "fieldId": field,
        "section": category, "category": category, "subcategory": str(tags[0]) if tags else category,
        "difficulty": {"N5":1,"N4":2,"N3":3,"N2":4,"N1":5}.get(level, 2),
        "type": type, "prompt": prompt, "furigana": furigana, "passage": passage,
        "translations": localized, "explanations": {"en":en,"ja":ja,"ne":ne,"hi":hi},
        "options": opts, "correctAnswers": answers,
        "audioAsset": None, "imageAsset": image, "tags": list(tags),
        "estimatedTime": estimated, "relatedLessonId": lesson,
        "sourceType": "original", "sourceReference": None,
        "copyrightStatus":"original", "reviewStatus":"starter-reviewed", "isPublished":True,
        "createdAt":"2026-10-06T00:00:00Z", "updatedAt":"2026-10-06T00:00:00Z", "version":1,
        "searchTerms": [unicodedata.normalize("NFKC", s).casefold() for s in
                        [prompt, en, ne, hi, level, category, *tags]],
    })


# N5: basic words, readings, particles, time, and explicit information.
q("jlpt-n5-001","jlpt","N5","Vocabulary","vocabulary","「あさ」の反対はどれですか。",["よる","きょう","あした","いま"],0,
  "あさ means morning; よる means night. きょう is today, あした tomorrow, and いま now.",
  "あさは morning、よるは night です。きょう・あした・いまは時間や日を表します。",
  "あさ बिहान हो र よる रात हो। きょう आज, あした भोलि र いま अहिले हो।",
  "あさ सुबह और よる रात है। きょう आज, あした कल और いま अभी है।",tags=["daily-life","opposites"])
q("jlpt-n5-002","jlpt","N5","Kanji","kanji","「水」の読み方はどれですか。",["みず","ひ","つち","き"],0,
  "水 is read みず when it means water by itself. ひ is fire, つち soil, and き a tree.",
  "水一字で「みず」と読みます。火はひ、土はつち、木はきです。",
  "水 लाई एक्लै みず पढिन्छ; यसको अर्थ पानी हो। अरू विकल्प आगो, माटो र रूख हुन्।",
  "अकेले 水 को みず पढ़ते हैं, जिसका अर्थ पानी है। अन्य विकल्प आग, मिट्टी और पेड़ हैं。",tags=["水","みず"])
q("jlpt-n5-003","jlpt","N5","Grammar","grammar","毎朝、パン（　）食べます。",["を","に","で","へ"],0,
  "を marks the thing being eaten. パン is the direct object of 食べます. に and へ mark destinations; で can mark a place or means.",
  "食べる物には「を」を付けます。「パンを食べます」が正しい文です。",
  "खाइने वस्तुसँग を लगाइन्छ। パンを食べます को अर्थ रोटी खान्छु हो।",
  "खाई जाने वाली वस्तु के साथ を लगता है। パンを食べます का अर्थ है रोटी खाता/खाती हूँ।",furigana="毎朝[まいあさ]、パン（　）食[た]べます。",tags=["を","particles"],lesson="n5-particles")
q("jlpt-n5-004","jlpt","N5","Grammar","single","きのう、図書館へ（　）。",["行きました","行きます","行きません","行きましょう"],0,
  "きのう means yesterday, so use the past form 行きました. 行きます is non-past, 行きません is non-past negative, and 行きましょう is an invitation.",
  "きのうの出来事なので、過去形の「行きました」を使います。",
  "きのう हिजो हो, त्यसैले भूतकालको 行きました प्रयोग हुन्छ।",
  "きのう का अर्थ कल (बीता हुआ) है, इसलिए भूतकाल 行きました सही है।",furigana="きのう、図書館[としょかん]へ（　）。",tags=["past-tense"])
q("jlpt-n5-005","jlpt","N5","Grammar","ordering","ことばを並べて文を作ってください。",["を","飲みます","私は","お茶"],[2,3,0,1],
  "The sentence is 私はお茶を飲みます: I drink tea. は marks the topic; を marks tea as the object.",
  "「私はお茶を飲みます」の順です。「は」は話題、「を」は飲む物を示します。",
  "क्रम 私はお茶を飲みます हो। は विषय र を पिइने वस्तु जनाउँछ।",
  "सही क्रम 私はお茶を飲みます है। は विषय और を पी जाने वाली वस्तु बताता है।",tags=["sentence-order"],lesson="n5-particles")
q("jlpt-n5-006","jlpt","N5","Vocabulary","fill","「猫」の読み方をひらがなで書いてください。",[],"ねこ",
  "猫 is read ねこ and means cat. Write the reading in hiragana.",
  "猫は「ねこ」と読みます。ひらがなで書きます。",
  "猫 को हिरागाना पढाइ ねこ हो; यसको अर्थ बिरालो हो।",
  "猫 की हिरागाना में पढ़ाई ねこ है; इसका अर्थ बिल्ली है।",furigana="読み方[よみかた]をひらがなで書[か]いてください。",tags=["猫","ねこ"])
q("jlpt-n5-007","jlpt","N5","Vocabulary","matching","順番に意味を合わせてください。\n1. 学校\n2. 先生\n3. 学生",["teacher","student","school"],[2,0,1],
  "学校 is school, 先生 teacher, and 学生 student. Read them がっこう, せんせい, and がくせい.",
  "学校＝school、先生＝teacher、学生＝studentです。読みはがっこう・せんせい・がくせいです。",
  "学校 विद्यालय, 先生 शिक्षक र 学生 विद्यार्थी हो। पढाइ がっこう, せんせい, がくせい हो।",
  "学校 विद्यालय, 先生 शिक्षक और 学生 विद्यार्थी है। पढ़ाई がっこう, せんせい, がくせい है।",tags=["school"])
n5text="田中さんは日曜日に公園へ行きます。午前十時に家を出ます。公園で友達とお弁当を食べます。午後三時に家へ帰ります。"
q("jlpt-n5-008","jlpt","N5","Reading","reading","田中さんは何曜日に公園へ行きますか。",["日曜日","月曜日","金曜日","土曜日"],0,
  "The first sentence says 日曜日に公園へ行きます: Tanaka goes to the park on Sunday. The other days do not appear.",
  "最初の文に「日曜日に公園へ行きます」と書いてあります。",
  "पहिलो वाक्यले तनाका आइतबार पार्क जान्छन् भन्छ। त्यसैले 日曜日 सही हो।",
  "पहला वाक्य बताता है कि तनाका रविवार को पार्क जाते हैं। इसलिए 日曜日 सही है।",passage=n5text,furigana="何曜日[なんようび]に公園[こうえん]へ行[い]きますか。",tags=["explicit-information"],estimated=90)
q("jlpt-n5-009","jlpt","N5","Reading","reading","田中さんは公園で何をしますか。",["友達とお弁当を食べます","一人で勉強します","本を買います","午後十時に帰ります"],0,
  "公園で友達とお弁当を食べます states that Tanaka eats a packed lunch with a friend in the park. The passage does not mention studying or buying books.",
  "公園では「友達とお弁当を食べます」。勉強や買い物は書いてありません。",
  "पार्कमा साथीलाई भेटेर प्याक गरिएको खाना खाने कुरा लेखिएको छ। पढाइ वा किनमेल उल्लेख छैन।",
  "पार्क में मित्र के साथ डिब्बे का भोजन खाने की बात है। पढ़ाई या खरीदारी का उल्लेख नहीं है।",passage=n5text,tags=["activities"],estimated=90)
q("jlpt-n5-010","jlpt","N5","Listening","conversation","会話の続きを選んでください。\nA：お名前は何ですか。\nB：（　）",["リーです","八時です","百円です","日曜日です"],0,
  "お名前は何ですか asks for a name, so リーです answers it. The other options give a time, a price, and a day.",
  "名前を聞いているので「リーです」と答えます。ほかは時間・値段・曜日です。",
  "नाम सोधिएको छ, त्यसैले リーです सही हो। अरू उत्तर समय, मूल्य र बार हुन्।",
  "नाम पूछा गया है, इसलिए リーです सही है। बाकी उत्तर समय, कीमत और दिन बताते हैं।",tags=["transcript-study","introductions"])
q("jlpt-n5-011","jlpt","N5","Vocabulary","vocabulary","「つめたい」の意味はどれですか。",["cold to the touch","large","expensive","new"],0,
  "つめたい describes something cold to the touch, such as water. Cold weather is usually さむい.",
  "つめたいは水などに触れたときの冷たさを表します。天気の寒さは普通「さむい」です。",
  "つめたい छोएपछि चिसो लाग्ने वस्तुको लागि हो। मौसम चिसो भए प्रायः さむい भनिन्छ।",
  "つめたい छूने पर ठंडी वस्तु के लिए है। ठंडे मौसम के लिए आम तौर पर さむい कहते हैं।",tags=["adjectives"])
q("jlpt-n5-012","jlpt","N5","Kanji","timed","「八時」の読み方はどれですか。",["はちじ","はっぷん","はちにち","やっつ"],0,
  "八時 is はちじ, eight o'clock. 分 is used for minutes; 日 for days. やっつ counts eight objects.",
  "八時は「はちじ」です。分は分数、日は日付、やっつは物の数に使います。",
  "八時 लाई はちじ पढिन्छ; अर्थ आठ बजे हो। अरू विकल्प मिनेट, दिन वा वस्तुको गन्ती हुन्।",
  "八時 को はちじ पढ़ते हैं; अर्थ आठ बजे है। अन्य विकल्प मिनट, दिन या वस्तुओं की गिनती हैं।",tags=["time"],estimated=20)

# N4: everyday obligations, experiences, reported plans, and notices.
q("jlpt-n4-001","jlpt","N4","Vocabulary","vocabulary","明日は雨なので、（　）を持っていきます。",["傘","切手","鏡","財布"],0,
  "傘 (かさ), an umbrella, fits the reason that rain is expected. 切手 is a stamp, 鏡 a mirror, and 財布 a wallet.",
  "雨に備えて持つ物は傘（かさ）です。切手・鏡・財布は雨への対策になりません。",
  "पानी पर्न लागेकाले छाता अर्थात् 傘 लैजानु उपयुक्त हुन्छ। अरू वस्तु वर्षाबाट जोगाउने साधन होइनन्।",
  "बारिश होने वाली है, इसलिए छाता अर्थात 傘 ले जाना उचित है। अन्य चीज़ें बारिश से बचाव नहीं करतीं।",furigana="明日[あした]は雨[あめ]なので、（　）を持[も]っていきます。",tags=["weather"])
q("jlpt-n4-002","jlpt","N4","Kanji","kanji","「急ぐ」の読み方はどれですか。",["いそぐ","およぐ","さわぐ","つなぐ"],0,
  "急ぐ is read いそぐ and means to hurry. およぐ is swim, さわぐ make noise, and つなぐ connect.",
  "急ぐは「いそぐ」で、早く行動するという意味です。",
  "急ぐ को पढाइ いそぐ हो र अर्थ हतार गर्नु हो।",
  "急ぐ की पढ़ाई いそぐ है और अर्थ जल्दी करना है।",tags=["急ぐ","いそぐ"])
q("jlpt-n4-003","jlpt","N4","Grammar","grammar","提出は必須です。明日までにこの書類を出さ（　）。",["なければなりません","ないでください","ないほうがいいです","なくてもいいです"],0,
  "出さなければなりません expresses a deadline obligation: the document must be submitted by tomorrow. The other choices prohibit, advise against, or remove the requirement.",
  "「なければなりません」は義務です。「明日までに」が提出の期限を示しています。",
  "なければなりません ले बाध्यता जनाउँछ। कागजात भोलिसम्म बुझाउनुपर्छ।",
  "なければなりません अनिवार्यता बताता है। दस्तावेज़ कल तक जमा करना ज़रूरी है।",furigana="提出[ていしゅつ]は必須[ひっす]です。明日[あした]までにこの書類[しょるい]を出[だ]さ（　）。",tags=["obligation"],lesson="n4-obligation")
q("jlpt-n4-004","jlpt","N4","Grammar","grammar","私は京都へ行った（　）があります。",["こと","もの","ところ","ため"],0,
  "Verb past form + ことがある describes an experience. 行ったことがあります means I have been to Kyoto.",
  "動詞のた形＋ことがあるで経験を表します。京都へ行った経験があるという意味です。",
  "भूतकाल क्रिया + ことがある ले अनुभव बताउँछ। अर्थ क्योटो गएको अनुभव छ हो।",
  "क्रिया के भूतकाल + ことがある से अनुभव बताते हैं। अर्थ है क्योटो जाने का अनुभव है।",tags=["experience"],lesson="n4-experience")
q("jlpt-n4-005","jlpt","N4","Grammar","ordering","ことばを並べて文を作ってください。",["早く","寝た","ほうが","いいです"],[0,1,2,3],
  "早く寝たほうがいいです means you should go to bed early. Past form + ほうがいい gives affirmative advice.",
  "「早く寝たほうがいいです」の順です。た形＋ほうがいいで助言をします。",
  "क्रम 早く寝たほうがいいです हो; चाँडै सुत्नु राम्रो हुन्छ भन्ने सल्लाह हो।",
  "क्रम 早く寝たほうがいいです है; यह जल्दी सोने की सलाह है।",tags=["advice"])
q("jlpt-n4-006","jlpt","N4","Kanji","fill","「病院」の読み方をひらがなで書いてください。",[],"びょういん",
  "病院 is びょういん, hospital. Keep the small ょ in びょう; びよういん means a hair salon (美容院).",
  "病院は「びょういん」です。小さい「ょ」に注意しましょう。美容院は「びよういん」です。",
  "病院 को पढाइ びょういん हो। सानो ょ ध्यान दिनुहोस्; びよういん सौन्दर्य सैलुन हो।",
  "病院 की पढ़ाई びょういん है। छोटे ょ का ध्यान रखें; びよういん ब्यूटी सैलून है।",tags=["病院","びょういん"])
q("jlpt-n4-007","jlpt","N4","Vocabulary","matching","順番に意味を合わせてください。\n1. 予約\n2. 受付\n3. 会計",["reception","payment at the counter","reservation"],[2,0,1],
  "予約 (よやく) is a reservation, 受付 (うけつけ) reception, and 会計 (かいけい) payment or checkout in this context.",
  "予約＝reservation、受付＝reception、ここでの会計＝支払いです。",
  "予約 आरक्षण, 受付 स्वागत कक्ष र यहाँ 会計 काउन्टरमा भुक्तानी हो।",
  "予約 आरक्षण, 受付 रिसेप्शन और यहाँ 会計 काउंटर पर भुगतान है।",tags=["appointments"])
n4text="自転車教室のお知らせ\n土曜日の午前九時から十一時まで、駅前広場で自転車教室を開きます。自転車と飲み物を持ってきてください。雨の場合は翌週の土曜日に行います。申し込みは金曜日までです。"
q("jlpt-n4-008","jlpt","N4","Reading","reading","雨が降ったら、教室はどうなりますか。",["翌週の土曜日に行う","同じ日の午後に行う","駅の中で行う","金曜日に行う"],0,
  "雨の場合は翌週の土曜日に行います explicitly moves the class to the following Saturday if it rains. The venue is not changed to inside the station.",
  "「雨の場合は翌週の土曜日に行います」とあるので、一週間後に延期します。",
  "वर्षा भए अर्को शनिबार गर्ने भनिएको छ। स्थान स्टेशनभित्र सार्ने कुरा छैन।",
  "बारिश होने पर अगले शनिवार को कक्षा होगी। स्टेशन के अंदर स्थान बदलने की बात नहीं है।",passage=n4text,tags=["notice","condition"],estimated=100)
q("jlpt-n4-009","jlpt","N4","Reading","reading","参加する人は何を持っていきますか。",["自転車と飲み物","自転車と弁当","お金と写真","飲み物と申込書"],0,
  "The notice asks participants to bring a bicycle and a drink: 自転車と飲み物. It does not request a lunch or an application form.",
  "「自転車と飲み物を持ってきてください」と書いてあります。",
  "सूचनाले साइकल र पिउने कुरा ल्याउनुहोस् भन्छ। खाना वा आवेदन पत्र मागिएको छैन।",
  "सूचना में साइकिल और पेय लाने को कहा है। भोजन या आवेदन पत्र नहीं माँगा गया।",passage=n4text,tags=["notice","items"],estimated=100)
q("jlpt-n4-010","jlpt","N4","Listening","conversation","会話を読んで、Bの返事を選んでください。\nA：すみません。この席、空いていますか。\nB：（　）",["はい、どうぞ","いいえ、知りません","三時に終わります","先週でした"],0,
  "この席、空いていますか asks whether the seat is free. はい、どうぞ politely allows A to sit. The other responses do not answer the request naturally.",
  "空席か聞かれたときは「はい、どうぞ」で座ることを勧められます。",
  "सिट खाली छ कि भनेर सोधिएको छ। はい、どうぞ ले बस्न विनम्र अनुमति दिन्छ।",
  "सीट खाली है या नहीं पूछा गया है। はい、どうぞ विनम्रता से बैठने की अनुमति देता है।",tags=["transcript-study","polite-response"])
q("jlpt-n4-011","jlpt","N4","Vocabulary","vocabulary","「間に合う」に最も近い意味はどれですか。",["遅れないで到着する","途中で止まる","約束を忘れる","予定を変える"],0,
  "間に合う means to be in time. In this travel context it means arriving without being late, rather than stopping, forgetting, or changing plans.",
  "間に合うは、必要な時刻までに着くことです。遅れないという意味になります。",
  "間に合う को अर्थ समयमा पुग्नु हो। त्यसैले ढिलो नभई आइपुग्नु सही अर्थ हो।",
  "間に合う का अर्थ समय पर पहुँचना है। इसलिए बिना देर किए पहुँचना सही अर्थ है।",tags=["paraphrase"])
q("jlpt-n4-012","jlpt","N4","Grammar","trueFalse","「もう宿題をしました」は、宿題が終わったという意味です。",["正しい","正しくない"],0,
  "もう + past affirmative commonly says an action is already completed. まだしていません would mean it has not been done yet.",
  "「もう＋過去の肯定形」は、すでにしたことを表します。「まだしていません」は未完了です。",
  "もう र सकारात्मक भूतकालले काम पहिले नै सम्पन्न भएको जनाउँछ। まだしていません भने अझै गरेको छैन हो।",
  "もう और सकारात्मक भूतकाल से काम पहले ही पूरा होने का अर्थ है। まだしていません का अर्थ अभी नहीं किया है।",tags=["もう","completion"])

# N3: inference within explicit context, nuanced everyday grammar.
q("jlpt-n3-001","jlpt","N3","Vocabulary","vocabulary","電車が止まったため、会議への到着が（　）。",["遅れた","増えた","壊れた","育った"],0,
  "到着が遅れた means the arrival was delayed. A stopped train explains that delay. 増える, 壊れる, and 育つ do not describe an arrival time.",
  "到着が予定より遅くなることを「到着が遅れる」と言います。電車の運休が理由です。",
  "रेल रोकिएकाले आइपुग्न ढिलो भयो। 到着が遅れた यही अर्थ दिन्छ।",
  "ट्रेन रुकने के कारण पहुँचने में देर हुई। 到着が遅れた यही अर्थ देता है।",tags=["collocations"])
q("jlpt-n3-002","jlpt","N3","Kanji","kanji","「相談」の読み方はどれですか。",["そうだん","しょうだん","そうたん","ぞうだん"],0,
  "相談 is read そうだん and means consultation. 談 is voiced だん in this compound; 相 is そう.",
  "相談の読みは「そうだん」です。「相」はそう、「談」はだんと読みます。",
  "相談 को पढाइ そうだん हो र अर्थ सल्लाह लिनु वा परामर्श हो।",
  "相談 की पढ़ाई そうだん है और अर्थ परामर्श है।",tags=["相談","そうだん"])
q("jlpt-n3-003","jlpt","N3","Grammar","grammar","健康のために、毎日歩く（　）しています。",["ように","ところに","ばかりに","ほどに"],0,
  "Verb dictionary form + ようにしている expresses a deliberate habit or effort. The speaker makes a point of walking every day for health.",
  "「動詞の辞書形＋ようにしている」は、意識して続けている習慣を表します。",
  "क्रियाको शब्दकोश रूप + ようにしている ले सचेत रूपमा कायम गरिएको बानी जनाउँछ।",
  "क्रिया के मूल रूप + ようにしている से जानबूझकर अपनाई गई आदत बताते हैं।",tags=["habit"],lesson="n3-habits")
q("jlpt-n3-004","jlpt","N3","Grammar","grammar","窓が開いている。だれかが開けた（　）だ。",["はず","つもり","ため","まま"],0,
  "はずだ expresses a reasoned expectation: the open window suggests someone must have opened it. つもり is intention; まま is an unchanged state.",
  "窓が開いているという根拠から考えた推測なので「はずだ」を使います。",
  "झ्याल खुला भएकाले कसैले खोलेको हुनुपर्छ भन्ने तर्कसहितको अनुमानमा はずだ प्रयोग हुन्छ।",
  "खुली खिड़की के आधार पर किसी ने खोली होगी—इस तर्कपूर्ण अनुमान में はずだ लगता है।",tags=["expectation"])
q("jlpt-n3-005","jlpt","N3","Grammar","ordering","ことばを並べて文を作ってください。",["忘れない","うちに","メモを","書いておこう"],[0,1,2,3],
  "忘れないうちにメモを書いておこう means let us write a note before we forget. Negative verb + うちに marks the period before an undesired change.",
  "「忘れないうちにメモを書いておこう」の順です。忘れる前に行動することを表します。",
  "क्रम 忘れないうちにメモを書いておこう हो; बिर्सनुअघि टिपोट गरौँ भन्ने अर्थ हो।",
  "क्रम 忘れないうちにメモを書いておこう है; इसका अर्थ है भूलने से पहले नोट लिख लें।",tags=["sentence-order"])
q("jlpt-n3-006","jlpt","N3","Kanji","fill","「約束」の読み方をひらがなで書いてください。",[],"やくそく",
  "約束 is read やくそく and means a promise or arrangement. 約 is やく and 束 is そく in this word.",
  "約束は「やくそく」です。約束を守る、約束をするなどと使います。",
  "約束 लाई やくそく पढिन्छ। यसको अर्थ वाचा वा तय गरिएको भेट हो।",
  "約束 को やくそく पढ़ते हैं। इसका अर्थ वादा या तय मुलाकात है।",tags=["約束","やくそく"])
q("jlpt-n3-007","jlpt","N3","Vocabulary","matching","順番に意味を合わせてください。\n1. 中止\n2. 延期\n3. 変更",["a change","a cancellation","a postponement"],[1,2,0],
  "中止 is cancellation, 延期 postponement, and 変更 a change. A postponed event is moved later; cancellation does not itself promise a new date.",
  "中止は取りやめ、延期は後の日に延ばすこと、変更は内容や予定を変えることです。",
  "中止 रद्द गर्नु, 延期 पछि सार्नु र 変更 परिवर्तन गर्नु हो। पछि सारिएको कार्यक्रमको समय बदलिन्छ।",
  "中止 रद्द करना, 延期 आगे टालना और 変更 परिवर्तन करना है। टाले गए कार्यक्रम का समय बाद का होता है।",tags=["events"])
n3text="駅前の店では、袋を持参した客に五円の割引をしている。最初は割引のために袋を持っていく人が多かったが、最近は『ごみを減らせるから』という声も増えた。店長は、割引を続けながら、袋を忘れた人には繰り返し使える袋を貸すことにした。"
q("jlpt-n3-008","jlpt","N3","Reading","reading","最近、袋を持参する理由として増えたのは何ですか。",["ごみを減らしたいから","割引額が上がったから","店が袋を売らないから","店長が禁止したから"],0,
  "The second sentence says more customers now mention reducing waste. It does not say the discount increased or that bags were banned.",
  "『ごみを減らせるから』という声が増えたと書いてあります。割引額の変更はありません。",
  "हाल फोहोर घटाउन सकिने कारण बताउने ग्राहक बढेका छन्। छुट बढेको वा झोला निषेध भएको छैन।",
  "अब कचरा कम करने का कारण बताने वाले ग्राहक बढ़े हैं। छूट बढ़ने या थैलों पर रोक की बात नहीं है।",passage=n3text,tags=["motivation"],estimated=120)
q("jlpt-n3-009","jlpt","N3","Reading","reading","袋を忘れた客に、店はどうしますか。",["繰り返し使える袋を貸す","買い物を断る","割引を十円にする","ごみを持ち帰らせる"],0,
  "The final sentence says the store decided to lend reusable bags to customers who forget one. 貸す means lend, not give away or refuse service.",
  "最後に『繰り返し使える袋を貸す』とあります。「貸す」は返してもらう前提です。",
  "अन्तिम वाक्यमा पुनः प्रयोग गर्न मिल्ने झोला सापटी दिने भनिएको छ। 貸す को अर्थ उधारो दिनु हो।",
  "अंतिम वाक्य में दोबारा इस्तेमाल होने वाला थैला उधार देने की बात है। 貸す का अर्थ उधार देना है।",passage=n3text,tags=["store-policy"],estimated=120)
q("jlpt-n3-010","jlpt","N3","Listening","conversation","会話を読んで答えてください。\nA：予約は六時でしたね。\nB：ええ。でも電車が遅れているので、六時半に変えてもらえませんか。\nBは何を頼んでいますか。",["予約時間の変更","予約人数の追加","予約の取り消し","駅への迎え"],0,
  "B requests moving the reservation from six to six thirty because the train is delayed. 変えてもらえませんか is a polite request for a change.",
  "Bは予約時刻を六時から六時半に変更してほしいと頼んでいます。取り消しではありません。",
  "B ले रेल ढिलो भएकाले छ बजेको आरक्षण साढे छमा सार्न अनुरोध गरेका छन्।",
  "B ट्रेन की देरी के कारण छह बजे का आरक्षण साढ़े छह बजे करने का अनुरोध कर रहे हैं।",tags=["transcript-study","request"])
q("jlpt-n3-011","jlpt","N3","Vocabulary","vocabulary","「念のため、もう一度確認する」の「念のため」はどれに近いですか。",["問題がないか確かめるため","急いで終えるため","人に見せるため","予定を忘れるため"],0,
  "念のため means as a precaution or just to be sure. Another check reduces the risk of an overlooked problem.",
  "念のためは、万一に備えて確かめるという意味です。速さや人への提示が目的ではありません。",
  "念のため को अर्थ ढुक्क हुन वा सावधानीका लागि हो। फेरि जाँचले छुटेको समस्या पत्ता लगाउन सक्छ।",
  "念のため का अर्थ सावधानी के लिए या सुनिश्चित करने के लिए है। दोबारा जाँच छूटी समस्या पकड़ सकती है।",tags=["paraphrase"])
q("jlpt-n3-012","jlpt","N3","Grammar","multiple","経験を表す文をすべて選んでください。",["富士山に登ったことがある。","納豆を食べたことがある。","明日、映画を見るつもりだ。","今、雨が降っている。"],[0,1],
  "The first two sentences use past form + ことがある for experience. つもりだ indicates an intention, and 降っている an ongoing state.",
  "最初の二文は「た形＋ことがある」で経験です。つもりは意図、降っているは現在の状態です。",
  "पहिला दुई वाक्यमा た形＋ことがある ले अनुभव जनाउँछ। अरू वाक्य योजना र वर्तमान अवस्था हुन्।",
  "पहले दो वाक्यों में た形＋ことがある अनुभव बताता है। बाकी इरादा और वर्तमान स्थिति बताते हैं।",tags=["experience","select-all"])

# N2: relations between clauses, register, abstract passages.
q("jlpt-n2-001","jlpt","N2","Vocabulary","vocabulary","調査の結果を（　）して、改善策を考える。",["分析","診察","応援","通勤"],0,
  "結果を分析する means analyze results. That leads naturally to considering improvements. 診察 is a medical examination, 応援 support, and 通勤 commuting.",
  "結果を詳しく調べて考えることは「分析」です。ほかの語は調査結果には合いません。",
  "नतिजालाई विस्तृत रूपमा जाँच्ने काम 分析 हो। त्यसपछि सुधारका उपाय सोचिन्छन्।",
  "नतीजों को विस्तार से जाँचना 分析 है। इसके बाद सुधार के उपाय सोचे जाते हैं।",tags=["analysis"])
q("jlpt-n2-002","jlpt","N2","Kanji","kanji","「柔軟」の読み方はどれですか。",["じゅうなん","じゅなん","にゅうなん","じゅうぜん"],0,
  "柔軟 is じゅうなん, flexible. 柔 is じゅう and 軟 is なん. The long vowel in じゅう matters.",
  "柔軟は「じゅうなん」です。考え方や体が柔らかいことを表します。",
  "柔軟 को पढाइ じゅうなん हो र अर्थ लचिलो हो। लामो स्वर じゅう ध्यान दिनुहोस्।",
  "柔軟 की पढ़ाई じゅうなん है और अर्थ लचीला है। じゅう के लंबे स्वर का ध्यान रखें।",tags=["柔軟","じゅうなん"])
q("jlpt-n2-003","jlpt","N2","Grammar","grammar","費用が安い（　）、この方法を選んだわけではない。",["からといって","にしたがって","につれて","にかけて"],0,
  "からといって...わけではない denies a presumed reason: it is not simply because the cost is low that this method was chosen. The other phrases express change or a range.",
  "「からといって～わけではない」で、想定された理由だけではないと示します。",
  "からといって...わけではない ले अनुमान गरिएको कारण नकार्छ: सस्तो भएकै कारण यो विधि रोजिएको होइन।",
  "からといって...わけではない अनुमानित कारण को नकारता है: केवल कम लागत के कारण यह तरीका नहीं चुना।",tags=["limited-reason"],lesson="n2-contrast")
q("jlpt-n2-004","jlpt","N2","Grammar","grammar","この図書館は、年齢（　）利用できる。",["を問わず","に限って","をきっかけに","のあまり"],0,
  "年齢を問わず means regardless of age. に限って limits the scope, をきっかけに names a trigger, and のあまり an excessive cause.",
  "「を問わず」は、条件による区別をしないことです。この文では年齢の制限がありません。",
  "を問わず को अर्थ उमेर जेसुकै भए पनि हो। यस वाक्यमा उमेरको सीमा छैन।",
  "を問わず का अर्थ उम्र की परवाह किए बिना है। वाक्य में उम्र की सीमा नहीं है।",tags=["regardless"])
q("jlpt-n2-005","jlpt","N2","Grammar","ordering","ことばを並べて文を作ってください。",["に応じて","方法を","状況","変える必要がある"],[2,0,1,3],
  "状況に応じて方法を変える必要がある means it is necessary to adapt the method to the situation. に応じて introduces the basis for adjustment.",
  "「状況に応じて方法を変える必要がある」の順です。「に応じて」は対応の基準を示します。",
  "क्रम 状況に応じて方法を変える必要がある हो; अवस्था अनुसार विधि बदल्न आवश्यक छ।",
  "क्रम 状況に応じて方法を変える必要がある है; स्थिति के अनुसार तरीका बदलना ज़रूरी है।",tags=["adaptation"])
q("jlpt-n2-006","jlpt","N2","Kanji","fill","「貢献」の読み方をひらがなで書いてください。",[],"こうけん",
  "貢献 is こうけん, contribution. It often appears in 社会に貢献する, contribute to society.",
  "貢献は「こうけん」です。「社会に貢献する」のように使います。",
  "貢献 को पढाइ こうけん हो; अर्थ योगदान हो। 社会に貢献する समाजमा योगदान गर्नु हो।",
  "貢献 की पढ़ाई こうけん है; अर्थ योगदान है। 社会に貢献する समाज में योगदान करना है।",tags=["貢献","こうけん"])
q("jlpt-n2-007","jlpt","N2","Vocabulary","matching","順番に意味を合わせてください。\n1. 妥当\n2. 慎重\n3. 具体的",["careful","specific","reasonable"],[2,0,1],
  "妥当 is reasonable or appropriate, 慎重 careful, and 具体的 specific or concrete. These words often qualify judgments, actions, and proposals.",
  "妥当は適切、慎重は注意深いこと、具体的は内容がはっきりしていることです。",
  "妥当 उचित, 慎重 सावधान र 具体的 स्पष्ट वा ठोस हो।",
  "妥当 उचित, 慎重 सावधान और 具体的 स्पष्ट या ठोस है।",tags=["abstract-vocabulary"])
n2text="市の図書館は貸出冊数を増やしたが、利用者数はほとんど変わらなかった。アンケートでは、開館時間が仕事の時間と重なることが利用しにくい理由として最も多かった。そこで図書館は、まず週に二日だけ夜まで開館し、その利用状況を調べることにした。サービスの量を増やす前に、利用できる機会を確保する必要があったのである。"
q("jlpt-n2-008","jlpt","N2","Reading","reading","図書館が次に行うことは何ですか。",["週二日の夜間開館を試す","毎日二十四時間開館する","貸出冊数をさらに倍にする","仕事中の利用を禁止する"],0,
  "The plan is to open until night on only two days each week and study usage. まず and 二日だけ show a limited trial, not permanent all-day opening.",
  "『まず週に二日だけ夜まで開館』し、利用状況を調べます。限定的な試行です。",
  "पहिले हप्तामा दुई दिन मात्र रातिसम्म खोलेर प्रयोगको अवस्था जाँच्ने योजना छ। यो सीमित परीक्षण हो।",
  "पहले सप्ताह में केवल दो दिन रात तक खोलकर उपयोग देखेंगे। यह सीमित परीक्षण है।",passage=n2text,tags=["policy-trial"],estimated=140)
q("jlpt-n2-009","jlpt","N2","Reading","reading","筆者が示す図書館の課題は何ですか。",["利用できる時間を用意すること","本の種類を減らすこと","アンケートをやめること","職員の仕事をなくすこと"],0,
  "The concluding sentence emphasizes securing opportunities to use the service. The survey shows an opening-hours barrier; more loan capacity alone did not remove it.",
  "最後の文は『利用できる機会を確保する』必要を述べています。開館時間が障害でした。",
  "अन्तिम वाक्यले सेवा प्रयोग गर्ने अवसर उपलब्ध गराउनुपर्ने बताउँछ। खुल्ने समय कामसँग जुध्नु मुख्य बाधा थियो।",
  "अंतिम वाक्य सेवा उपयोग का अवसर सुनिश्चित करने की ज़रूरत बताता है। खुलने का समय काम से टकराना मुख्य बाधा था।",passage=n2text,tags=["main-point"],estimated=140)
q("jlpt-n2-010","jlpt","N2","Listening","conversation","会話を読んで答えてください。\nA：資料は全部配った？\nB：印刷は終わったんですが、会議室にはまだ運んでいません。\nBはこれから何をする必要がありますか。",["資料を会議室へ運ぶ","資料を最初から書き直す","印刷機を買う","会議を取り消す"],0,
  "B says printing is complete but the papers have not yet been taken to the meeting room. The remaining task is carrying them there.",
  "印刷は済んでいますが、会議室への運搬が未完了なので、次は資料を運びます。",
  "छपाइ सकिएको छ तर कागजात बैठक कोठामा लगिएको छैन। बाँकी काम त्यहाँ पुर्‍याउनु हो।",
  "छपाई पूरी है लेकिन दस्तावेज़ बैठक कक्ष में नहीं ले गए हैं। बाकी काम उन्हें वहाँ पहुँचाना है।",tags=["transcript-study","remaining-task"])
q("jlpt-n2-011","jlpt","N2","Vocabulary","vocabulary","「見直す」が「修正を検討する」の意味で使われている文はどれですか。",["予算の配分を見直す。","窓から景色を見直す。","昨日見た映画をまた見る。","友人の姿を遠くから見る。"],0,
  "予算の配分を見直す means reconsider the budget allocation. 見直す can also mean look again or reevaluate someone positively, so context determines the sense.",
  "予算の配分を見直すは、配分が適切か再検討し、必要なら修正するという意味です。",
  "बजेट बाँडफाँटलाई 見直す भन्नाले फेरि मूल्याङ्कन गरी आवश्यक भए सुधार गर्नु हो।",
  "बजट के बँटवारे को 見直す कहने का अर्थ दोबारा जाँचकर ज़रूरत हो तो सुधार करना है।",tags=["polysemy"])
q("jlpt-n2-012","jlpt","N2","Grammar","correction","不自然な文を自然な文に直したものを選んでください。\n誤：資料を確認した上に、返事をします。",["資料を確認した上で、返事をします。","資料を確認した上に、返事をしました。","資料を確認する上に、返事をします。","資料を確認した上から、返事をします。"],0,
  "た形 + 上で expresses the required sequence: after checking the materials, I will reply. 上に adds information and does not establish this procedural sequence.",
  "先に確認し、その後返事をする順序なので「た形＋上で」が適切です。「上に」は付加です。",
  "पहिले जाँचेर त्यसपछि उत्तर दिने क्रम भएकाले た形＋上で सही हुन्छ। 上に ले थप कुरा जोड्छ।",
  "पहले जाँच और उसके बाद जवाब का क्रम है, इसलिए た形＋上で सही है। 上に अतिरिक्त बात जोड़ता है।",tags=["sequence"])

# N1: formal grammar and nuanced argumentation; levels are editorial estimates.
q("jlpt-n1-001","jlpt","N1","Vocabulary","vocabulary","提案には賛成だが、実施時期については（　）の余地がある。",["検討","観測","待遇","採用"],0,
  "検討の余地がある means there is room for consideration. The speaker accepts the proposal but believes its implementation timing still needs discussion.",
  "検討の余地は、まだ考えたり話し合ったりできる部分です。ここでは実施時期が対象です。",
  "検討の余地がある भन्नाले थप विचार वा छलफल गर्ने ठाउँ छ भन्ने हो। यहाँ कार्यान्वयनको समय विषय हो।",
  "検討の余地がある का अर्थ आगे विचार या चर्चा की गुंजाइश है। यहाँ लागू करने का समय विषय है।",tags=["formal-collocation"])
q("jlpt-n1-002","jlpt","N1","Kanji","kanji","「緻密」の読み方はどれですか。",["ちみつ","しみつ","ちびつ","じみつ"],0,
  "緻密 is ちみつ and means detailed or meticulous. 緻 is ち; 密 is みつ. It can describe careful planning or a fine structure.",
  "緻密は「ちみつ」で、細部まで行き届いていることです。緻密な計画などと使います。",
  "緻密 को पढाइ ちみつ हो; अर्थ सूक्ष्म र व्यवस्थित हो। यसले विस्तृत योजना जनाउन सक्छ।",
  "緻密 की पढ़ाई ちみつ है; अर्थ सूक्ष्म और व्यवस्थित है। यह बारीक योजना का वर्णन कर सकता है।",tags=["緻密","ちみつ"])
q("jlpt-n1-003","jlpt","N1","Grammar","grammar","この役職を引き受けた（　）、最後まで責任を果たすつもりだ。",["からには","ものを","とばかりに","なりとも"],0,
  "からには expresses a commitment or consequence that follows from accepting a situation: now that I have taken the role, I intend to fulfill my responsibility.",
  "「からには」は、その事実を前提に当然果たすべきことや決意を述べます。",
  "からには ले कुनै अवस्था स्वीकार गरेपछि त्यससँग आउने जिम्मेवारी वा दृढ सङ्कल्प जनाउँछ।",
  "からには किसी स्थिति को स्वीकार करने के बाद की ज़िम्मेदारी या दृढ़ संकल्प बताता है।",tags=["commitment"],lesson="n1-commitment")
q("jlpt-n1-004","jlpt","N1","Grammar","grammar","長年この町に住んでいる私（　）、すべての道を知っているわけではない。",["といえども","ともなると","を皮切りに","に至っては"],0,
  "といえども means even though or even someone such as. It fits the concession that even this long-term resident does not know every road.",
  "「といえども」は、予想されることと違う結果を述べる譲歩表現です。私でさえ知らないという意味です。",
  "といえども ले भए तापनि भन्ने छुट जनाउँछ। लामो समय बसेको मसमेत सबै बाटो जान्दिनँ भन्ने अर्थ हो।",
  "といえども का अर्थ होने पर भी है। लंबे समय से रहने वाला मैं भी सभी रास्ते नहीं जानता/जानती।",tags=["concession"])
q("jlpt-n1-005","jlpt","N1","Grammar","ordering","ことばを並べて文を作ってください。",["説明は","誤解を","招きかねない","曖昧な"],[3,0,1,2],
  "曖昧な説明は誤解を招きかねない means a vague explanation could cause misunderstanding. かねない expresses a risk of an undesirable outcome.",
  "「曖昧な説明は誤解を招きかねない」の順です。「かねない」は悪い結果の可能性を表します。",
  "क्रम 曖昧な説明は誤解を招きかねない हो; अस्पष्ट व्याख्याले गलत बुझाइ निम्त्याउन सक्छ।",
  "क्रम 曖昧な説明は誤解を招きかねない है; अस्पष्ट व्याख्या गलतफहमी पैदा कर सकती है।",tags=["risk"])
q("jlpt-n1-006","jlpt","N1","Kanji","fill","「妥協」の読み方をひらがなで書いてください。",[],"だきょう",
  "妥協 is だきょう, compromise. It describes adjusting demands to reach agreement, not necessarily complete surrender.",
  "妥協は「だきょう」です。双方が要求を譲って合意することを表します。",
  "妥協 लाई だきょう पढिन्छ। दुवै पक्षले केही माग घटाएर सहमति गर्नु हो।",
  "妥協 को だきょう पढ़ते हैं। दोनों पक्ष कुछ माँगें कम करके सहमति बनाते हैं।",tags=["妥協","だきょう"])
q("jlpt-n1-007","jlpt","N1","Vocabulary","matching","順番に意味を合わせてください。\n1. 示唆\n2. 懸念\n3. 是正",["a concern","a correction of an improper state","a suggestion or implication"],[2,0,1],
  "示唆 is a suggestion or implication, 懸念 a concern, and 是正 correcting an improper state. They are common in formal analysis and proposals.",
  "示唆はそれとなく示すこと、懸念は心配、是正は悪い状態を正すことです。",
  "示唆 सङ्केत वा सुझाव, 懸念 चिन्ता र 是正 अनुचित अवस्था सुधार्नु हो।",
  "示唆 संकेत या सुझाव, 懸念 चिंता और 是正 अनुचित स्थिति सुधारना है।",tags=["formal-vocabulary"])
n1text="効率を測る指標は、比較を可能にする一方で、測りやすいものだけを価値として扱う危険を伴う。相談窓口で一件あたりの対応時間を短くすれば、数値上の効率は上がる。しかし、相談者が同じ問題で何度も訪れるなら、短縮は解決の先送りにすぎない。指標を捨てる必要はないが、その数値が本来の目的をどこまで表しているか、絶えず問い直すべきである。"
q("jlpt-n1-008","jlpt","N1","Reading","reading","筆者は効率の指標について、どう考えていますか。",["目的を表しているか継続的に検討すべきだ","数値が上がれば目的は必ず達成される","相談窓口では指標を全面的に廃止すべきだ","対応時間だけが相談の価値を決める"],0,
  "The conclusion advocates continually checking whether the number represents the underlying purpose. It explicitly says indicators need not be discarded, while warning that a better number may hide an unresolved problem.",
  "最後の文は、本来の目的との関係を絶えず問い直すべきだと述べます。指標そのものの廃止は求めていません。",
  "लेखकले तथ्याङ्कले वास्तविक उद्देश्य कति देखाउँछ भनेर निरन्तर जाँच्नुपर्छ भन्छन्। सूचक हटाउनुपर्ने भनेका छैनन्।",
  "लेखक कहते हैं कि आँकड़ा वास्तविक उद्देश्य कितना दर्शाता है, यह लगातार जाँचना चाहिए। सूचक हटाने को नहीं कहते।",passage=n1text,tags=["argument","main-point"],estimated=180)
q("jlpt-n1-009","jlpt","N1","Reading","reading","相談者が繰り返し訪れる例は、何を示すために挙げられていますか。",["短い対応が必ずしも問題解決につながらないこと","相談者が指標の作成に参加すべきこと","対応時間を測る技術が存在しないこと","窓口の利用者が年々減っていること"],0,
  "The repeated visits show that faster handling can postpone rather than solve the problem. This illustrates the gap between a measurable efficiency figure and the service's actual purpose.",
  "再来訪の例は、対応を短くしても問題が解決しない場合があることを示しています。",
  "बारम्बार आउने उदाहरणले छोटो सेवा समयले सधैँ समस्या समाधान गर्दैन भन्ने देखाउँछ।",
  "बार-बार आने का उदाहरण दिखाता है कि कम सेवा समय से समस्या हमेशा हल नहीं होती।",passage=n1text,tags=["example-function"],estimated=180)
q("jlpt-n1-010","jlpt","N1","Listening","conversation","会話を読んで答えてください。\nA：試験導入の結果は好評でした。すぐ全店舗に広げますか。\nB：評価が高かったことは認めますが、繁忙期の検証なしに広げるのは早計でしょう。\nBの意見はどれですか。",["忙しい時期にも検証してから展開を判断する","好評なので直ちに全店舗へ導入する","試験の結果をすべて無視する","どの店舗でも永久に導入をしない"],0,
  "B acknowledges the positive result but calls immediate rollout premature (早計). The implied next step is testing during a busy period before deciding on expansion.",
  "Bは好評価を認めつつ、繁忙期の検証を経ない展開は早いと言っています。永久の中止ではありません。",
  "B ले राम्रो मूल्याङ्कन स्वीकार गरे पनि व्यस्त समयमा परीक्षण नगरी विस्तार गर्न हतार हुन्छ भन्छन्।",
  "B अच्छे मूल्यांकन को मानते हैं, लेकिन व्यस्त समय में परीक्षण के बिना विस्तार को जल्दबाज़ी कहते हैं।",tags=["transcript-study","qualified-agreement"])
q("jlpt-n1-011","jlpt","N1","Vocabulary","vocabulary","「杓子定規な対応」に最も近いものはどれですか。",["事情に応じず、決まりを一律に当てはめる対応","相手の事情を詳しく調べる対応","担当者の経験を共有する対応","手続きを分かりやすく説明する対応"],0,
  "杓子定規 describes rigid application of a rule without considering individual circumstances. It is a critical expression, unlike careful investigation or clear explanation.",
  "杓子定規は、個別の事情を考えず、決まりを形式的に当てはめることを批判する語です。",
  "杓子定規 ले व्यक्तिगत परिस्थिति नहेरी नियम एकै तरिकाले लगाउने कठोर व्यवहार जनाउँछ।",
  "杓子定規 व्यक्तिगत परिस्थिति देखे बिना नियम एक ही ढंग से लागू करने का कठोर व्यवहार है।",tags=["idiom"])
q("jlpt-n1-012","jlpt","N1","Grammar","grammar","誤りが判明し、修正する以外に方法がない。計画を修正せ（　）。",["ざるを得ない","ずにはいられない","んばかりだ","ずじまいだ"],0,
  "修正せざるを得ない means have no choice but to revise. する changes to せ before ざる. ずにはいられない describes an uncontrollable impulse, not this external necessity.",
  "「せざるを得ない」は修正するほかないという意味です。するは「せ＋ざる」になります。",
  "せざるを得ない ले संशोधन गर्नुबाहेक विकल्प छैन भन्ने जनाउँछ। する को रूप せ हुन्छ।",
  "せざるを得ない का अर्थ संशोधन के अलावा विकल्प नहीं है। する यहाँ せ बनता है।",tags=["necessity"])

# JPT: all-level communication practice, never an official 990-point score.
q("jpt-001","jpt","","Vocabulary","vocabulary","会議の日程は、参加者の都合を（　）して決めます。",["考慮","保管","交換","通過"],0,
  "都合を考慮する means take people's availability into account. 保管 means store, 交換 exchange, and 通過 pass through.",
  "都合を考慮するは、参加できる日時などを考えて決めることです。",
  "都合を考慮する भन्नाले सहभागीलाई उपयुक्त समय विचार गरेर निर्णय गर्नु हो।",
  "都合を考慮する का अर्थ प्रतिभागियों की सुविधा ध्यान में रखकर तय करना है।",tags=["business","scheduling"])
q("jpt-002","jpt","","Kanji","kanji","「出張」の読み方はどれですか。",["しゅっちょう","しゅつじょう","でばり","しゅっしょう"],0,
  "出張 is しゅっちょう, a business trip. 出 becomes しゅっ before 張 (ちょう), producing a small っ.",
  "出張は「しゅっちょう」です。仕事のために普段の職場以外へ行くことです。",
  "出張 लाई しゅっちょう पढिन्छ; कामका लागि अर्को ठाउँ जानु हो। सानो っ ध्यान दिनुहोस्।",
  "出張 को しゅっちょう पढ़ते हैं; काम के लिए दूसरी जगह जाना है। छोटे っ का ध्यान रखें।",tags=["出張","しゅっちょう"])
q("jpt-003","jpt","","Grammar","grammar","ご質問がありましたら、担当者（　）お問い合わせください。",["に","を","で","と"],0,
  "に marks the person receiving an inquiry. 担当者にお問い合わせください politely directs the reader to contact the person in charge.",
  "問い合わせる相手は「に」で示します。担当者に連絡してくださいという丁寧な表現です。",
  "सोधपुछ गरिने व्यक्तिसँग に लाग्छ। यो जिम्मेवार व्यक्तिलाई सम्पर्क गर्न विनम्र निर्देशन हो।",
  "जिस व्यक्ति से पूछताछ हो उसके साथ に लगता है। यह संबंधित व्यक्ति से संपर्क का विनम्र निर्देश है।",tags=["formal-request"])
q("jpt-004","jpt","","Grammar","correction","誤った助詞を直してください。\n誤：新しい社員は、来月からこの部署を働きます。",["この部署で働きます","この部署に働きます","この部署へ働きます","この部署が働きます"],0,
  "で marks the place where an action occurs. 働く does not take the workplace as a direct object with を.",
  "働く場所は「で」で示します。「この部署で働きます」が正しい形です。",
  "काम हुने ठाउँसँग で लगाइन्छ। この部署で働きます सही वाक्य हो।",
  "काम होने की जगह के साथ で लगता है। この部署で働きます सही वाक्य है।",tags=["error-correction","particles"])
q("jpt-005","jpt","","Grammar","correction","昨日の出来事を述べる文を、自然な文に直してください。\n誤：資料を見ながら、昨日の会議に参加しました明日。",["昨日、資料を見ながら会議に参加しました。","明日、資料を見ながら会議に参加しました。","昨日、資料を見ながら会議に参加します。","昨日、会議に参加する予定です。"],0,
  "昨日 agrees with the past tense 参加しました. The corrected sentence puts yesterday at the start and removes the conflicting 明日.",
  "過去形の参加しましたには「昨日」が合います。矛盾する「明日」を除き、自然な語順にします。",
  "参加しました भूतकालसँग 昨日 अर्थात् हिजो मिल्छ। विरोधाभासी 明日 हटाउँदा वाक्य प्राकृतिक हुन्छ।",
  "भूतकाल 参加しました के साथ 昨日 यानी बीता कल मेल खाता है। विरोधी 明日 हटाने पर वाक्य स्वाभाविक होता है।",tags=["error-correction","tense"])
q("jpt-006","jpt","","Vocabulary","fill","「締切」の読み方をひらがなで書いてください。",[],"しめきり",
  "締切 is しめきり, a deadline. 締め切り is an alternative spelling with the same reading.",
  "締切は「しめきり」です。「締め切り」と書くこともあります。",
  "締切 को पढाइ しめきり हो, अर्थ अन्तिम म्याद हो। 締め切り पनि उही शब्द हो।",
  "締切 की पढ़ाई しめきり है, अर्थ अंतिम समय सीमा है। 締め切り भी उसी शब्द की वर्तनी है।",tags=["deadlines"])
jptmail="件名：研修会場の変更\n参加予定の皆様\n金曜日の研修は、第三会議室ではなく二階の多目的室で行います。開始時刻は午後一時のままです。資料は会場で配りますので、筆記用具だけお持ちください。欠席する場合は木曜日の正午までにご連絡ください。"
q("jpt-007","jpt","","Reading","reading","研修について変更されたのは何ですか。",["会場","開始時刻","開催日","持参する資料"],0,
  "The subject and body both announce a venue change: the multipurpose room on the second floor replaces meeting room three. The time remains 1 p.m.",
  "第三会議室から二階の多目的室へ会場が変わります。開始時刻は午後一時のままです。",
  "स्थान तेस्रो बैठक कोठाबाट दोस्रो तलाको बहुउद्देश्यीय कोठामा बदलिएको छ। सुरु समय एक बजे नै हो।",
  "स्थान तीसरे बैठक कक्ष से दूसरी मंज़िल के बहुउद्देशीय कक्ष में बदला है। समय एक बजे ही है।",passage=jptmail,tags=["email","changed-information"],estimated=100)
q("jpt-008","jpt","","Reading","reading","欠席の連絡は、いつまでにする必要がありますか。",["木曜日の正午","木曜日の午後一時","金曜日の正午","金曜日の午後一時"],0,
  "The last sentence gives 木曜日の正午, noon on Thursday, as the deadline to notify an absence. Do not confuse it with the Friday event time.",
  "欠席の連絡は『木曜日の正午まで』です。金曜日の開始時刻とは違います。",
  "अनुपस्थितिको खबर बिहीबार मध्याह्नसम्म दिनुपर्छ। यो शुक्रबारको सुरु समय होइन।",
  "अनुपस्थिति की सूचना गुरुवार दोपहर बारह बजे तक देनी है। यह शुक्रवार का शुरू होने का समय नहीं है।",passage=jptmail,tags=["email","deadline"],estimated=100)
q("jpt-009","jpt","","Listening","conversation","会話を読んで、適切な返答を選んでください。\nA：恐れ入りますが、山田さんはいらっしゃいますか。\nB：ただいま席を外しております。\nA：（　）",["では、伝言をお願いできますか","では、注文を取り消してください","では、料金を教えてください","では、出口はどちらですか"],0,
  "席を外す means be temporarily away from the desk. Asking to leave a message is a natural polite continuation. The other replies ask about an order, a fee, or an exit instead of the unavailable person.",
  "席を外すは一時的に不在という意味です。伝言を頼むのが自然な返答です。",
  "席を外す केही समय आफ्नो ठाउँमा नहुनु हो। सन्देश छोड्न आग्रह गर्नु उपयुक्त उत्तर हो।",
  "席を外す का अर्थ थोड़ी देर के लिए अपनी जगह पर न होना है। संदेश छोड़ने का अनुरोध उचित जवाब है।",tags=["transcript-study","telephone"])
q("jpt-010","jpt","","Listening","conversation","会話を読んで答えてください。\nA：荷物、午前中に届きますか。\nB：道路が混んでいるため、午後二時ごろになる見込みです。\n荷物はいつ届く見込みですか。",["午後二時ごろ","午前二時ごろ","午前中","翌日の夜"],0,
  "B estimates arrival at around 2 p.m. 見込み is an expectation, and ごろ makes the time approximate rather than guaranteed.",
  "午後二時ごろに届く見込みです。ごろはおおよその時刻で、到着を保証する表現ではありません。",
  "दिउँसो दुई बजेतिर आउने अनुमान छ। ごろ ले लगभग समय जनाउँछ, पक्का समय होइन।",
  "दोपहर करीब दो बजे आने का अनुमान है। ごろ लगभग समय बताता है, निश्चित समय नहीं।",tags=["transcript-study","estimated-time"])
q("jpt-011","jpt","","Reading","image","掲示を見てください。土曜日の閉店時刻は何時ですか。",["午後六時","午後八時","午前十時","午前九時"],0,
  "The original sign shows Saturday hours as 10:00–18:00. 18:00 is 6 p.m.; weekdays close at 20:00, or 8 p.m.",
  "土曜日は10:00～18:00なので、閉店は午後六時です。平日の20:00と区別します。",
  "मूल सूचनामा शनिबार १०:००–१८:०० छ। १८:०० साँझ छ बजे हो, आठ बजे होइन।",
  "मूल सूचना में शनिवार 10:00–18:00 है। 18:00 शाम छह बजे है, आठ बजे नहीं।",image="assets/images/shop_hours.png",tags=["original-illustration","hours"])
q("jpt-012","jpt","","Reading","multiple","案内に合うものをすべて選んでください。",["参加費は無料だ","申し込みが必要だ","当日申し込みだけを受け付ける","飲み物を持参してはいけない"],[0,1],
  "The notice says participation is free and advance application is required. Applications close the previous day, and drinks are allowed.",
  "無料で事前申し込みが必要です。締切は前日で、飲み物の持参はできます。",
  "सहभागिता निःशुल्क छ र अग्रिम आवेदन चाहिन्छ। अघिल्लो दिन म्याद सकिन्छ र पेय ल्याउन पाइन्छ।",
  "भाग लेना मुफ़्त है और पहले आवेदन ज़रूरी है। अंतिम समय एक दिन पहले है और पेय लाना अनुमत है।",
  passage="交流会のご案内：参加費は無料です。申し込みは前日の午後五時までにお願いします。飲み物は自由に持参できます。",tags=["notice","select-all"])

# JFT-Basic: original everyday-life situations and functional expressions.
q("jft-001","jft","","Vocabulary","vocabulary","引っ越した後、近所の人に会いました。最初のあいさつはどれですか。",["これからよろしくお願いします","お先に失礼します","いただきます","お大事に"],0,
  "これからよろしくお願いします politely begins a new neighbor relationship. お先に失礼します is used when leaving before others; いただきます before eating; お大事に to an ill person.",
  "新しい近所の人には「これからよろしくお願いします」とあいさつします。",
  "नयाँ छिमेकीलाई भेट्दा これからよろしくお願いします उपयुक्त अभिवादन हो। अरू वाक्य बिदा, खाना र बिरामीका लागि हुन्।",
  "नए पड़ोसी से मिलने पर これからよろしくお願いします उचित अभिवादन है। बाकी विदा, भोजन और बीमार व्यक्ति के लिए हैं।",tags=["daily-life","greetings"])
q("jft-002","jft","","Kanji","kanji","「入口」の読み方はどれですか。",["いりぐち","でぐち","ひじょうぐち","まどぐち"],0,
  "入口 is いりぐち, entrance. 出口 is でぐち, exit. 非常口 is an emergency exit, and 窓口 a service counter.",
  "入口は「いりぐち」で、入る場所です。出口は出る場所です。",
  "入口 को पढाइ いりぐち हो, अर्थ प्रवेशद्वार हो। 出口 बाहिर निस्कने ढोका हो।",
  "入口 की पढ़ाई いりぐち है, अर्थ प्रवेश द्वार है। 出口 बाहर जाने का द्वार है।",tags=["signs","入口"])
q("jft-003","jft","","Grammar","grammar","この申込書に名前を（　）ください。",["書いて","書きて","書くて","書いた"],0,
  "書く changes to 書いて in the て form. て-form + ください makes a polite request: please write your name on this application form.",
  "書くのて形は「書いて」です。「て形＋ください」で丁寧に頼みます。",
  "書く को て रूप 書いて हुन्छ। て形＋ください ले विनम्र अनुरोध गर्छ।",
  "書く का て रूप 書いて है। て形＋ください विनम्र अनुरोध बनाता है।",tags=["forms","request"])
q("jft-004","jft","","Grammar","single","病院に電話をしています。予約したいとき、何と言いますか。",["予約をお願いしたいのですが","診察をキャンセルしたいのですが","場所を教えていただけますか","受付時間を確認したいのですが"],0,
  "予約をお願いしたいのですが politely introduces a booking request. The other responses cancel an appointment, ask the location, or check reception hours; they do not make a booking.",
  "「予約をお願いしたいのですが」は、電話で予約を頼む自然で丁寧な言い方です。",
  "電話मा आरक्षण गर्न 予約をお願いしたいのですが प्राकृतिक र विनम्र वाक्य हो।",
  "फ़ोन पर अपॉइंटमेंट माँगने के लिए 予約をお願いしたいのですが स्वाभाविक और विनम्र है।",tags=["appointment"])
q("jft-005","jft","","Vocabulary","fill","「住所」の読み方をひらがなで書いてください。",[],"じゅうしょ",
  "住所 is じゅうしょ, address. It is a common field on forms; 氏名 (しめい) is name and 電話番号 (でんわばんごう) phone number.",
  "住所は「じゅうしょ」です。申込書などに書く、住んでいる場所を示します。",
  "住所 लाई じゅうしょ पढिन्छ। फारममा लेखिने बसोबासको ठेगाना हो।",
  "住所 को じゅうしょ पढ़ते हैं। यह फ़ॉर्म में लिखा जाने वाला निवास का पता है।",tags=["forms","address"])
q("jft-006","jft","","Vocabulary","matching","順番に意味を合わせてください。\n1. 氏名\n2. 生年月日\n3. 電話番号",["date of birth","telephone number","full name"],[2,0,1],
  "氏名 asks for your full name, 生年月日 your date of birth, and 電話番号 your phone number. Learn the labels before filling a form.",
  "氏名は名前、生年月日は生まれた年月日、電話番号は電話の番号です。",
  "氏名 पूरा नाम, 生年月日 जन्ममिति र 電話番号 फोन नम्बर हो। फारम भर्नुअघि यी शीर्षक बुझ्नुहोस्।",
  "氏名 पूरा नाम, 生年月日 जन्मतिथि और 電話番号 फ़ोन नंबर है। फ़ॉर्म भरने से पहले ये शीर्षक समझें।",tags=["forms"])
jftnotice="ごみ置き場のお願い\n燃えるごみは火曜日と金曜日の朝八時までに出してください。缶と瓶は水曜日です。前日の夜には出さないでください。この場所は住民専用です。"
q("jft-007","jft","","Reading","reading","この建物では、缶は何曜日に出しますか。",["水曜日","火曜日","金曜日","日曜日"],0,
  "In this fictional building's notice, cans and bottles are collected on Wednesday. This scenario is not a citywide waste rule; check your own local notice.",
  "この架空の建物の掲示では、缶と瓶は水曜日です。実際の地域の案内は別に確認します。",
  "यस काल्पनिक भवनको सूचनामा क्यान र बोतल बुधबार भनिएको छ। आफ्नो ठाउँको वास्तविक नियम जाँच्नुहोस्।",
  "इस काल्पनिक भवन की सूचना में कैन और बोतल बुधवार को हैं। अपने इलाके का वास्तविक नियम जाँचें।",passage=jftnotice,tags=["fictional-local-notice","waste"],estimated=90)
q("jft-008","jft","","Reading","trueFalse","この掲示では、前日の夜にごみを出してもよいと言っています。",["正しい","正しくない"],1,
  "The notice explicitly says 前日の夜には出さないでください: do not put rubbish out the previous night. The statement therefore contradicts the notice.",
  "掲示は『前日の夜には出さないでください』と言っているので、文は正しくありません。",
  "सूचनाले अघिल्लो रात फोहोर नराख्नुहोस् भन्छ। त्यसैले दिइएको भनाइ गलत हो।",
  "सूचना में पिछली रात कचरा न रखने को कहा है। इसलिए दिया गया कथन गलत है।",passage=jftnotice,tags=["prohibition"])
q("jft-009","jft","","Listening","conversation","会話を読んで、返事を選んでください。\nA：すみません。もう少しゆっくり話してもらえますか。\nB：（　）",["はい、ゆっくり話しますね","いいえ、三つあります","駅はあちらです","今日は休みです"],0,
  "A requests slower speech, so B's cooperative reply is はい、ゆっくり話しますね. This is a useful way to ask for communication support.",
  "ゆっくり話してほしいという頼みに、速度を落として話すと答えています。",
  "A ले बिस्तारै बोल्न अनुरोध गरेका छन्। B को はい、ゆっくり話しますね ले स्वीकार गर्छ।",
  "A धीमे बोलने का अनुरोध करते हैं। B का はい、ゆっくり話しますね उसे स्वीकार करता है।",tags=["transcript-study","communication-support"])
q("jft-010","jft","","Reading","image","掲示では、午後の受付は何時からですか。",["午後二時","午後一時","午後五時","午前九時"],0,
  "The original fictional clinic sign shows afternoon reception from 14:00 to 17:00. 14:00 is 2 p.m. This is a reading exercise, not real clinic availability.",
  "午後の受付は14:00～17:00です。14:00は午後二時です。実在する病院の案内ではありません。",
  "मूल काल्पनिक सूचनामा दिउँसो受付 १४:०० देखि छ। यो दुई बजे हो, वास्तविक अस्पतालको समय होइन।",
  "मूल काल्पनिक सूचना में दोपहर रिसेप्शन 14:00 से है। यह दो बजे है, वास्तविक अस्पताल का समय नहीं।",image="assets/images/clinic_notice.png",tags=["original-illustration","hours"])
q("jft-011","jft","","Grammar","ordering","店員への注文を自然な順にしてください。",["を","一つ","ください","このパン"],[3,0,1,2],
  "このパンを一つください means one of this bread, please. を follows the requested item, and 一つ gives the quantity.",
  "「このパンを一つください」の順です。品物の後に「を」、数量は「一つ」です。",
  "क्रम このパンを一つください हो; यो रोटी एउटा दिनुहोस् भन्ने विनम्र अर्डर हो।",
  "क्रम このパンを一つください है; इसका अर्थ है इस ब्रेड का एक पीस दीजिए।",tags=["shopping"])
q("jft-012","jft","","Vocabulary","timed","「満員」の表示があるバスは、どんな状態ですか。",["人でいっぱいだ","まだ来ていない","運転手がいない","料金が無料だ"],0,
  "満員 means full of people. It does not say the bus is absent, without a driver, or free of charge.",
  "満員は、人がいっぱいで空きがほとんどない状態です。料金とは関係ありません。",
  "満員 मानिसले भरिएको अवस्था हो। यो बस नआएको वा भाडा नलाग्ने भन्ने होइन।",
  "満員 लोगों से भरी स्थिति है। इसका अर्थ बस न आई हो या किराया मुफ़्त हो नहीं है।",tags=["transport"],estimated=25)

# SSW learning scenarios: workplace Japanese, never legal eligibility advice.
q("ssw-food-001","ssw","","Workplace","vocabulary","「注文」の意味はどれですか。",["a customer's order","a closing day","a cleaning tool","a staff locker"],0,
  "注文 (ちゅうもん) is an order. In food service it is what a customer asks the restaurant to provide; 注文を確認する means confirm the order.",
  "注文は、お客さんが料理や飲み物を頼むことです。注文を確認する、注文を受けると使います。",
  "注文 ग्राहकको खाना वा पेयको अर्डर हो। 注文を確認する अर्डर पुष्टि गर्नु हो।",
  "注文 ग्राहक का भोजन या पेय का ऑर्डर है। 注文を確認する ऑर्डर की पुष्टि करना है।",field="food-service",tags=["food-service","order"],lesson="ssw-food-orders")
q("ssw-food-002","ssw","","Workplace","conversation","客：この料理に卵は入っていますか。\n店員の適切な返答はどれですか。",["材料を確認してまいります","たぶん大丈夫ですから食べてください","分からないので、入っていないと言います","見た目だけで判断します"],0,
  "Confirm the ingredient information rather than guess. 材料を確認してまいります means I will check the ingredients. The other responses rely on uncertainty.",
  "材料について分からない場合は確認します。「たぶん」や見た目だけで答えるのは不適切です。",
  "सामग्री नबुझेमा पुष्टि गर्नुपर्छ। अनुमान वा बाहिरी रूपका आधारमा उत्तर दिनु उपयुक्त हुँदैन।",
  "सामग्री पता न हो तो पुष्टि करनी चाहिए। अनुमान या रूप देखकर उत्तर देना उचित नहीं है।",field="food-service",tags=["allergen-communication","confirmation"])
q("ssw-food-003","ssw","","Safety","multiple","この店の手順に合う行動をすべて選んでください。",["使用後に洗浄する","保管前に乾燥させる","生肉用を野菜用としてそのまま使う","汚れたまま棚に戻す"],[0,1],
  "The scenario's written procedure requires washing after use and drying before storage. It also assigns separate boards for raw meat and vegetables; it does not allow direct reuse between them.",
  "この手順では使用後の洗浄と保管前の乾燥が必要です。生肉用と野菜用は区別します。",
  "यस पसलको प्रक्रियामा प्रयोगपछि धुनु र राख्नुअघि सुकाउनु भनिएको छ। मासु र तरकारीको बोर्ड अलग छन्।",
  "इस दुकान की प्रक्रिया में उपयोग के बाद धोना और रखने से पहले सुखाना है। मांस और सब्ज़ी के बोर्ड अलग हैं।",
  field="food-service",passage="店の作業手順：まな板は使用後に洗浄し、乾燥させてから保管します。生肉用と野菜用は分けます。",tags=["scenario-procedure","hygiene"])
q("ssw-food-004","ssw","","Reading","reading","この注文で、持ち帰りにするのはどれですか。",["サンドイッチ二つ","スープ一つ","コーヒー三つ","サラダ一つ"],0,
  "The order note marks only the two sandwiches 持ち帰り, takeaway. The soup is 店内, for eating in the restaurant.",
  "サンドイッチ二つに『持ち帰り』とあります。スープ一つは店内です。",
  "दुई स्यान्डविचसँग 持ち帰り लेखिएको छ। एउटा सुप पसलमै खाने हो।",
  "दो सैंडविच के साथ 持ち帰り लिखा है। एक सूप दुकान में खाना है।",
  field="food-service",passage="注文メモ\nサンドイッチ：二つ（持ち帰り）\nスープ：一つ（店内）\n飲み物：なし",tags=["order-note"],estimated=70)
q("ssw-food-005","ssw","","Workplace","ordering","確認の文を自然な順にしてください。",["ご注文は","二つで","よろしいですか","サンドイッチ"],[0,3,1,2],
  "ご注文はサンドイッチ二つでよろしいですか politely checks that the order is two sandwiches. Confirmation helps catch quantity misunderstandings.",
  "「ご注文はサンドイッチ二つでよろしいですか」の順です。料理と数量を確認します。",
  "क्रम ご注文はサンドイッチ二つでよろしいですか हो; परिकार र संख्या विनम्र रूपमा पुष्टि गर्छ।",
  "क्रम ご注文はサンドイッチ二つでよろしいですか है; भोजन और मात्रा की विनम्र पुष्टि करता है।",field="food-service",tags=["order-confirmation"])
q("ssw-food-006","ssw","","Safety","image","掲示を見てください。床はどんな状態ですか。",["ぬれている","乾いている","工事が終わった","何も注意する必要がない"],0,
  "The original sign says 床がぬれています: the floor is wet. 足元注意 calls for care where you step. The exercise tests notice comprehension.",
  "『床がぬれています』と書いてあります。『足元注意』は足元への注意を促す表現です。",
  "सूचनामा भुइँ भिजेको छ भनिएको छ। 足元注意 ले हिँड्दा खुट्टामुनि ध्यान दिन आग्रह गर्छ।",
  "सूचना में फ़र्श गीला है लिखा है। 足元注意 चलते समय पैरों के नीचे ध्यान देने को कहता है।",field="food-service",image="assets/images/wet_floor.png",tags=["original-sign","safety-language"])
q("ssw-care-001","ssw","","Vocabulary","matching","順番に意味を合わせてください。\n1. 利用者\n2. 車いす\n3. 手すり",["a handrail","a service user","a wheelchair"],[1,2,0],
  "利用者 (りようしゃ) is the person using the service, 車いす (くるまいす) a wheelchair, and 手すり (てすり) a handrail.",
  "利用者はサービスを使う人、車いすは移動に使う椅子、手すりはつかまるための設備です。",
  "利用者 सेवा प्रयोगकर्ता, 車いす ह्वीलचेयर र 手すり समात्ने रेलिङ हो।",
  "利用者 सेवा उपयोगकर्ता, 車いす व्हीलचेयर और 手すり पकड़ने की रेलिंग है।",field="nursing-care",tags=["care-vocabulary"],lesson="ssw-care-communication")
q("ssw-care-002","ssw","","Workplace","conversation","利用者：少し寒いです。\n職員の返答として適切なのはどれですか。",["毛布をお持ちしましょうか","何も言わないでください","暑いに決まっています","時間がないので我慢してください"],0,
  "毛布をお持ちしましょうか respectfully offers a blanket and asks the person's preference. The other responses dismiss what the person has said.",
  "毛布を持ってくる提案をし、本人の希望を確認する丁寧な返答です。訴えを否定しません。",
  "毛布をお持ちしましょうか ले कम्बल ल्याउने प्रस्ताव गरी व्यक्तिको चाहना सोध्छ। अरू उत्तरले भनाइ बेवास्ता गर्छन्।",
  "毛布をお持ちしましょうか कंबल लाने का प्रस्ताव कर व्यक्ति की इच्छा पूछता है। अन्य उत्तर बात को अनदेखा करते हैं।",field="nursing-care",tags=["respectful-communication"])
q("ssw-care-003","ssw","","Safety","reading","この手順で、移動を手伝う前に何をしますか。",["担当職員に手順を確認する","一人で新しい方法を試す","本人に説明せずに動かす","記録をすべて消す"],0,
  "The provided workplace procedure says to confirm the procedure with the assigned staff member before assisting. This reading exercise does not replace professional training or an individual's care plan.",
  "提示された手順では、介助前に担当職員へ手順を確認します。この問題は実務研修の代わりではありません。",
  "दिइएको कार्यविधिमा सहयोगअघि जिम्मेवार कर्मचारीसँग प्रक्रिया पुष्टि गर्नुपर्छ। यो प्रश्न पेशागत तालिमको विकल्प होइन।",
  "दी गई प्रक्रिया में मदद से पहले जिम्मेदार कर्मचारी से तरीका पुष्टि करना है। यह प्रश्न पेशेवर प्रशिक्षण का विकल्प नहीं है।",
  field="nursing-care",passage="この施設の作業手順：利用者の移動を手伝う前に、担当職員に手順を確認します。本人に説明し、同意を確認してから、決められた方法で介助します。",tags=["scenario-procedure","confirmation"],estimated=90)
q("ssw-care-004","ssw","","Workplace","single","分からない指示を受けたとき、どのように確認しますか。",["すみません。もう一度説明していただけますか","分からなくても分かったと言います","関係のない人の記録を読みます","何も聞かずに違う作業をします"],0,
  "もう一度説明していただけますか politely asks for another explanation. Clarifying an unclear instruction is better than claiming to understand or guessing.",
  "分からない指示は、丁寧に説明をもう一度頼んで確認します。分かったふりや推測はしません。",
  "नबुझेको निर्देशनमा फेरि व्याख्या गर्न विनम्र अनुरोध गर्नु उपयुक्त हुन्छ। बुझेको अभिनय वा अनुमान नगर्नुहोस्।",
  "न समझे निर्देश पर दोबारा समझाने का विनम्र अनुरोध उचित है। समझने का अभिनय या अनुमान न करें।",field="nursing-care",tags=["clarification"])
q("ssw-care-005","ssw","","Vocabulary","kanji","「記録」の読み方はどれですか。",["きろく","きりょく","きのく","きょろく"],0,
  "記録 is きろく, a record. 記録する means to record information; 記憶 (きおく) is memory, a different word.",
  "記録は「きろく」です。情報を書き残すことです。記憶（きおく）と区別します。",
  "記録 लाई きろく पढिन्छ, अर्थ अभिलेख हो। 記憶 (きおく) स्मृति हो र फरक शब्द हो।",
  "記録 को きろく पढ़ते हैं, अर्थ अभिलेख है। 記憶 (きおく) स्मृति है और अलग शब्द है।",field="nursing-care",tags=["記録","きろく"])
q("ssw-agri-001","ssw","","Vocabulary","matching","順番に意味を合わせてください。\n1. 種\n2. 苗\n3. 収穫",["harvest","seed","seedling"],[1,2,0],
  "種 (たね) is a seed, 苗 (なえ) a seedling, and 収穫 (しゅうかく) a harvest. These distinguish planting materials from collecting crops.",
  "種はたね、苗はなえ、収穫はしゅうかくです。種や苗を植え、育った作物を収穫します。",
  "種 बीउ, 苗 बिरुवा र 収穫 बाली टिप्नु हो। पढाइ たね, なえ र しゅうかく हो।",
  "種 बीज, 苗 पौध और 収穫 फ़सल लेना है। पढ़ाई たね, なえ और しゅうかく है।",field="agriculture",tags=["crop-vocabulary"],lesson="ssw-agri-notices")
q("ssw-agri-002","ssw","","Reading","reading","このメモで、収穫するのはどの列ですか。",["三番の列","一番の列","二番の列","全部の列"],0,
  "The note says to harvest only row three today. Row one is for watering, and row two is marked not to harvest.",
  "収穫するのは三番の列だけです。一番は水やり、二番は収穫しません。",
  "आज तेस्रो पङ्क्ति मात्र बाली टिप्ने हो। पहिलोमा पानी हाल्ने र दोस्रोमा नटिप्ने भनिएको छ।",
  "आज केवल तीसरी पंक्ति की फ़सल लेनी है। पहली में पानी देना और दूसरी में न लेना लिखा है।",
  field="agriculture",passage="今日の作業メモ\n一番の列：水やり\n二番の列：まだ収穫しない\n三番の列：収穫する",tags=["work-note"],estimated=70)
q("ssw-agri-003","ssw","","Safety","single","新しい機械の操作方法が分かりません。最初に何と言いますか。",["操作方法を教えてください","説明はいりません","何でも同じです","動けば問題ありません"],0,
  "操作方法を教えてください asks for operating instructions. The other responses reject information or assume all machines work alike. This is language practice, not machinery training.",
  "分からない操作は担当者に教えてもらいます。操作方法を教えてください、が適切な表現です。",
  "प्रयोग गर्ने तरिका नबुझेमा 操作方法を教えてください भनेर सिकाइ माग्नु उचित हुन्छ। यो भाषाको अभ्यास हो।",
  "तरीका न पता हो तो 操作方法を教えてください कहकर निर्देश माँगना उचित है। यह भाषा अभ्यास है।",field="agriculture",tags=["instruction-request"])
q("ssw-agri-004","ssw","","Workplace","conversation","責任者：今日は暑いので、十時に休憩を取ってください。\n作業員：分かりました。\n休憩は何時ですか。",["十時","九時","十一時","十二時"],0,
  "The supervisor's instruction explicitly schedules the break for ten o'clock. 休憩を取る means take a break.",
  "責任者は『十時に休憩を取ってください』と言っています。休憩を取るは休むことです。",
  "जिम्मेवार व्यक्तिले दस बजे विश्राम लिनुहोस् भनेका छन्। 休憩を取る विश्राम लिनु हो।",
  "जिम्मेदार व्यक्ति ने दस बजे विश्राम लेने को कहा है। 休憩を取る आराम लेना है।",field="agriculture",tags=["workplace-dialogue","break"])
q("ssw-agri-005","ssw","","Vocabulary","fill","「収穫」の読み方をひらがなで書いてください。",[],"しゅうかく",
  "収穫 is しゅうかく, harvesting. It refers to collecting crops that have grown, rather than sowing seeds (種まき).",
  "収穫は「しゅうかく」で、育った作物を取り入れることです。種まきとは別の作業です。",
  "収穫 को पढाइ しゅうかく हो। उब्जेको बाली टिप्नु हो, बीउ छर्नु होइन।",
  "収穫 की पढ़ाई しゅうかく है। उगी फ़सल लेना है, बीज बोना नहीं।",field="agriculture",tags=["収穫","しゅうかく"])

LESSONS = []


def lesson(id, title, exam, level, category, subtitle, minutes, body, examples, ids, field=""):
    LESSONS.append({"id":id,"title":title,"exam":exam,"level":level,"fieldId":field,
                    "category":category,"subtitle":subtitle,"minutes":minutes,"body":body,
                    "examples":[{"japanese":j,"translation":t} for j,t in examples],
                    "questionIds":ids,"copyrightStatus":"original","reviewStatus":"starter-reviewed",
                    "searchTerms":[title.casefold(),category.casefold(),level.casefold(),body.casefold()]})


lesson("n5-particles","Small particles, clear meaning","jlpt","N5","Grammar",
       "は · を · に · で — connect the pieces of a sentence",6,
       "は introduces a topic: 私は… means 'As for me…'. を marks the direct object of many action verbs, as in パンを食べます. に can mark an exact time or a destination, while で marks the place where an action happens.\n\nFormation: topic + は + object + を + verb. For location, compare 図書館に行きます (go to the library) with 図書館で勉強します (study at the library). Common mistake: using を after the place where you study. Learn a verb together with the particle pattern it needs.",
       [("私はお茶を飲みます。","I drink tea."),("七時に家を出ます。","I leave home at seven."),("公園で友達と話します。","I talk with a friend in the park.")],
       ["jlpt-n5-003","jlpt-n5-005"])
lesson("n5-past","Yesterday and today","jlpt","N5","Grammar","Use ます and ました to place an action in time",5,
       "For polite verbs, ます is non-past: it can describe a habit or a future action. ました is past affirmative; ませんでした is past negative. Time expressions help you select the form: きのう means yesterday, 毎日 every day, and あした tomorrow.\n\nCompare 昨日行きました with 明日行きます. Japanese does not change the verb according to whether the subject is I, she, or they. Avoid treating ます as only present tense; with 明日 it can express the future.",
       [("きのう、図書館へ行きました。","I went to the library yesterday."),("あした、友達に会います。","I will meet a friend tomorrow.")],
       ["jlpt-n5-004","jlpt-n5-012"])
lesson("n5-words","Words around you","jlpt","N5","Vocabulary","Water, cats, mornings, and a first introduction",5,
       "Learn a small word with a useful phrase rather than in isolation. 水 (みず) is water; 猫 (ねこ) is a cat; 朝 (あさ) is morning and 夜 (よる) is night. For school life, 学校 is がっこう, 先生 is せんせい, and 学生 is がくせい.\n\nNotice the small っ in がっこう: it marks a short closure before the next consonant. Also distinguish つめたい for a cold object from さむい for cold weather or the feeling of cold. Reading practice and spoken vocabulary reinforce one another.",
       [("冷たい水をください。","Cold water, please."),("先生は学校にいます。","The teacher is at school.")],
       ["jlpt-n5-001","jlpt-n5-006","jlpt-n5-007","jlpt-n5-011"])
lesson("n5-read","A day in the park","jlpt","N5","Reading","Find who, when, where, and what",7,
       "Before reading, look at the question. 何曜日 asks the day of the week; 何時 asks the time; 何をしますか asks what someone does. Then locate that information in the passage.\n\nParticles are useful signposts: に often follows the day or time; で often follows where an action occurs; と may introduce the person doing it together. For a beginner passage, choose the answer supported by the text rather than an activity that seems likely.",
       [("日曜日に公園へ行きます。","I go to the park on Sunday."),("公園で友達とお弁当を食べます。","I eat a packed lunch with a friend in the park.")],
       ["jlpt-n5-008","jlpt-n5-009"])
lesson("n4-obligation","Need to, don't need to","jlpt","N4","Grammar","なければなりません and なくてもいいです",7,
       "Negative verb stem + なければなりません expresses an obligation. Start with the plain negative form, remove the final い, and add ければなりません: 出さない → 出さなければなりません.\n\nNegative verb stem + なくてもいいです removes an obligation: 出さなくてもいいです means it is not necessary to submit it. That is different from 出さないでください, which asks someone not to submit it. A deadline with までに tells you when an action must be completed.",
       [("金曜日までに書類を出さなければなりません。","You must submit the documents by Friday."),("今日は来なくてもいいです。","You do not have to come today.")],
       ["jlpt-n4-003"])
lesson("n4-experience","Have you ever?","jlpt","N4","Grammar","Talk about experience with たことがある",6,
       "Past plain verb form + ことがある expresses having had an experience. 京都へ行ったことがあります means 'I have been to Kyoto.' The negative is 行ったことがありません.\n\nAn experience statement usually does not specify the exact time. Compare 去年、京都へ行きました, a particular event last year, with 京都へ行ったことがあります, the fact of experience. Do not use the non-past 行く before ことがある for this meaning.",
       [("日本の映画を見たことがあります。","I have watched a Japanese film."),("雪を見たことがありません。","I have never seen snow.")],
       ["jlpt-n4-004","jlpt-n4-012"])
lesson("n4-notices","Read a simple notice","jlpt","N4","Reading","Dates, things to bring, and a rainy-day plan",8,
       "A notice often includes a time, location, items to bring, an application deadline, and a condition. First identify the question's target. Then match it to a phrase in the text.\n\n場合は means 'in the case of'; 雨の場合は introduces the rainy-day arrangement. 翌週 is the following week, not the same afternoon. Watch the difference between event dates and application deadlines. までに asks for completion by a time; まで can describe how long something continues.",
       [("雨の場合は翌週に行います。","If it rains, it will be held the following week."),("申し込みは金曜日までです。","Applications are accepted until Friday.")],
       ["jlpt-n4-008","jlpt-n4-009"])
lesson("n3-habits","Make it a habit","jlpt","N3","Grammar","ようにしている describes a deliberate effort",6,
       "Dictionary form or negative form + ようにしている describes an ongoing effort to do or avoid something. 毎日歩くようにしています means you make a point of walking each day.\n\nCompare ようになる, which describes a change of ability or habit: 日本語が読めるようになりました means you have become able to read Japanese. Common mistake: using ようになった when you want to emphasize a conscious decision rather than a resulting change.",
       [("寝る前に少し読むようにしています。","I make a habit of reading a little before bed."),("夜はコーヒーを飲まないようにしています。","I try not to drink coffee at night.")],
       ["jlpt-n3-003","jlpt-n3-005"])
lesson("n3-expectation","What the evidence suggests","jlpt","N3","Grammar","Use はずだ for a reasoned expectation",7,
       "Plain form + はずだ expresses an expectation based on information or reasoning. Nouns and な-adjectives take の and な respectively: 休みのはずだ, 静かなはずだ.\n\n窓が開いているから、だれかが開けたはずだ draws an inference from the open window. はずだ does not guarantee that the inference is correct. Compare つもりだ, which states someone's intention, with はずだ, which states what you expect to be true.",
       [("もう出発したので、そろそろ着くはずです。","They have already left, so they should arrive soon."),("今日は休みのはずです。","Today should be a day off.")],
       ["jlpt-n3-004","jlpt-n3-012"])
lesson("n3-read","Why people change habits","jlpt","N3","Reading","Follow an initial reason and a later reason",8,
       "Words such as 最初は, 最近は, and そこで organize change over time. First separate what happened at the beginning from what is happening now. Then identify the action taken in response.\n\nA store's discount and a customer's environmental concern can both influence behavior. An answer can be plausible yet wrong if it adds a change that the passage never states. Keep your explanation tied to the sentence that supports it.",
       [("最初は値段で選んだが、最近は品質も大切にしている。","At first I chose by price, but recently I also value quality."),("そこで、店は新しい方法を試すことにした。","The store therefore decided to try a new method.")],
       ["jlpt-n3-008","jlpt-n3-009"])
lesson("n2-contrast","A reason is not the whole story","jlpt","N2","Grammar","からといって and を問わず",8,
       "からといって followed by a negative conclusion challenges an assumption: 安いからといって、質が悪いわけではない means something being cheap does not mean it is poor quality. The phrase does not deny that it is cheap; it denies the presumed implication.\n\nNoun + を問わず means 'regardless of' that condition: 年齢を問わず. It includes people across that dimension. Contrast this with に限って or に限り, which restrict scope in suitable contexts. Read both clauses before choosing a connector.",
       [("便利だからといって、いつも使うわけではない。","Just because it is convenient does not mean I always use it."),("経験を問わず参加できます。","You can participate regardless of experience.")],
       ["jlpt-n2-003","jlpt-n2-004"])
lesson("n2-procedures","After checking, reply","jlpt","N2","Grammar","Distinguish 上で, 上に, and に応じて",7,
       "Past verb + 上で introduces an action after a prerequisite: 確認した上で返事をする. 上に adds a further point: 安い上に便利だ means cheap and also convenient.\n\nNoun + に応じて indicates adjustment to a condition: 状況に応じて方法を変える. A common mistake is treating connectors as interchangeable because their English translations are short. Ask whether the relationship is sequence, addition, or adaptation.",
       [("内容を読んだ上で、署名してください。","Please sign after reading the content."),("人数に応じて部屋を選びます。","We choose the room according to the number of people.")],
       ["jlpt-n2-005","jlpt-n2-012"])
lesson("n2-read","Capacity or opportunity?","jlpt","N2","Reading","Identify a problem, evidence, and a trial solution",9,
       "A policy passage often follows this structure: an initial change, its measured result, evidence about the problem, and a new response. Do not assume the initial change solved the problem.\n\nIn the library passage, a larger loan allowance does not address the opening-hours barrier. まず and だけ show that the next response is a limited trial. The conclusion connects the trial to the underlying need: creating an opportunity to use the service.",
       [("利用者数はほとんど変わらなかった。","The number of users barely changed."),("まず二日だけ試し、結果を調べる。","First try it on only two days and examine the result.")],
       ["jlpt-n2-008","jlpt-n2-009"])
lesson("n1-commitment","Commitment and concession","jlpt","N1","Grammar","からには · といえども · ざるを得ない",9,
       "からには establishes a fact and the commitment or consequence that follows. 引き受けたからには責任を果たす expresses resolve after accepting a role. といえども introduces a concession, often in formal writing: an expected result need not follow even for this case.\n\nざるを得ない means there is no choice but to act. Use the negative stem without ない; する is irregular: せざるを得ない. Compare this external necessity with ずにはいられない, an impulse one cannot resist. Choose by the reason for the action.",
       [("約束したからには、守るべきだ。","Now that you have promised, you should keep it."),("経験者といえども、確認は必要だ。","Even experienced people need to check."),("計画を変更せざるを得ない。","We have no choice but to change the plan.")],
       ["jlpt-n1-003","jlpt-n1-004","jlpt-n1-012"])
lesson("n1-read","What does a number measure?","jlpt","N1","Reading","Distinguish a useful indicator from its underlying purpose",10,
       "An argument may concede an advantage before describing its limitation. 一方で introduces another aspect; しかし challenges the apparent result; にすぎない reduces a claim to 'nothing more than'.\n\nWhen asked about the author's view, read the conclusion and check it against the whole passage. In this text, indicators are useful but need scrutiny. Reject answers with 必ず or 全面的に when the author makes a qualified claim. For an example-function question, explain what the repeated visits demonstrate, rather than merely restating the example.",
       [("数値は比較に役立つ一方で、目的を隠すこともある。","Numbers help comparison, but can also conceal the purpose."),("指標を捨てる必要はない。","There is no need to discard the indicator.")],
       ["jlpt-n1-008","jlpt-n1-009"])
lesson("jpt-business","Polite workplace Japanese","jpt","","Grammar","Requests, inquiries, and error correction",8,
       "Polite expressions help you explain a request without making it abrupt. お問い合わせください directs someone to ask a question; お願いできますか asks whether a favor is possible. Identify who receives the action and which particle the verb needs.\n\nFor correction practice, first check time expressions against the tense, then check the verb's particle pattern. 働く takes で for its workplace. These are original communication drills. Their raw accuracy is practice feedback and cannot reproduce the official JPT scaled score.",
       [("担当者にお問い合わせください。","Please contact the person in charge."),("伝言をお願いできますか。","Could I leave a message?")],
       ["jpt-003","jpt-004","jpt-005"])
lesson("jpt-email","Read the change, keep the details","jpt","","Reading","Separate venue changes from unchanged times",8,
       "Business emails often announce one changed detail while keeping the rest. Words such as ではなく identify the replacement; のまま identifies what stays as it was.\n\nRead a deadline separately from the event's starting time. 正午 means noon, and 午後一時 means 1 p.m. For visual notices, convert 24-hour time carefully: 18:00 is 6 p.m., not 8 p.m. These illustrations are original practice notices, not official business or clinic announcements.",
       [("会場は二階に変更します。開始時刻は同じです。","The venue changes to the second floor. The start time is unchanged."),("欠席の連絡は前日の正午までです。","Notify us of an absence by noon the day before.")],
       ["jpt-007","jpt-008","jpt-011","jpt-012"])
lesson("jft-forms","A form you can understand","jft","","Vocabulary","氏名 · 住所 · 生年月日 · 電話番号",6,
       "Forms repeat a small set of labels. 氏名 (しめい) is full name; 住所 (じゅうしょ) address; 生年月日 (せいねんがっぴ) date of birth; 電話番号 (でんわばんごう) telephone number. Confirm what is requested before writing.\n\nWhen you need clarification, もう一度説明していただけますか asks for another explanation. もう少しゆっくり話してもらえますか asks for slower speech. Learn these phrases so a lack of vocabulary does not stop communication.",
       [("この欄に住所を書いてください。","Please write your address in this field."),("もう一度説明していただけますか。","Could you explain it once more?")],
       ["jft-005","jft-006"])
lesson("jft-daily","Everyday requests and notices","jft","","Reading","Shop politely and read a local instruction",7,
       "このパンを一つください is a simple polite order: this bread + object particle + quantity + please. For a booking, 予約をお願いしたいのですが politely introduces what you would like.\n\nA local notice may name a day, a deadline, or a prohibition. ないでください asks someone not to act. The waste-collection dates in this lesson's question are fictional; real local instructions differ. Read the exact notice rather than generalizing from one practice scenario.",
       [("このパンを一つください。","One of this bread, please."),("前日の夜には出さないでください。","Please do not put it out the night before.")],
       ["jft-007","jft-008","jft-010"])
lesson("ssw-food-orders","Listen, check, confirm","ssw","","Workplace","Food service: quantities and ingredients",8,
       "注文 (ちゅうもん) is an order. 持ち帰り means takeaway; 店内 means in the shop. Repeat the item and quantity to confirm an order: サンドイッチ二つでよろしいですか.\n\nWhen asked about ingredients you have not confirmed, say 材料を確認してまいります. Guessing does not answer the customer's actual need. Workplace procedures and ingredient records should be checked with the responsible person. This starter lesson practices communication and is not a complete food-service skill course.",
       [("ご注文はスープ一つでよろしいですか。","Is your order one soup?"),("材料を確認してまいります。","I will check the ingredients.")],
       ["ssw-food-001","ssw-food-002","ssw-food-005"],field="food-service")
lesson("ssw-care-communication","Care starts with understanding","ssw","","Workplace","Nursing care: respectful language and clarification",8,
       "利用者 (りようしゃ) is a service user, 車いす (くるまいす) a wheelchair, and 手すり (てすり) a handrail. Use respectful offers that allow a person to express a preference: 毛布をお持ちしましょうか.\n\nIf a task or instruction is unclear, ask the responsible staff member for an explanation. Do not pretend you understood. Read the provided workplace scenario's procedure carefully. These are language-learning examples; professional training and the individual's actual care plan govern real care.",
       [("毛布をお持ちしましょうか。","Shall I bring you a blanket?"),("手順をもう一度説明していただけますか。","Could you explain the procedure again?")],
       ["ssw-care-002","ssw-care-004"],field="nursing-care")
lesson("ssw-agri-notices","Read today's work note","ssw","","Vocabulary","Agriculture: seeds, seedlings, and rows",7,
       "種 (たね) means seed; 苗 (なえ) seedling; 収穫 (しゅうかく) harvest. Distinguish what is planted from what is collected. 水やり means watering, and 列 (れつ) is a row.\n\nA work note may assign a different task to each row. Check the row number and action rather than assuming all rows have the same task. Ask 操作方法を教えてください when unfamiliar with equipment. Language practice supports understanding; it does not replace equipment training or a farm's actual work instructions.",
       [("三番の列だけ収穫してください。","Please harvest only row three."),("操作方法を教えてください。","Please teach me how to operate it.")],
       ["ssw-agri-001","ssw-agri-005"],field="agriculture")

# Original vocabulary example sentences. Level assignments are editorial estimates.
WORD_ROWS = [
 ("水","みず","water","水を一杯飲みます。","I drink a glass of water.","N5","noun"),
 ("猫","ねこ","cat","猫が窓のそばにいます。","A cat is beside the window.","N5","noun"),
 ("朝","あさ","morning","朝、パンを食べます。","I eat bread in the morning.","N5","noun"),
 ("夜","よる","night","夜は家で勉強します。","I study at home at night.","N5","noun"),
 ("学校","がっこう","school","学校は駅の近くです。","The school is near the station.","N5","noun"),
 ("先生","せんせい","teacher","先生に質問します。","I ask the teacher a question.","N5","noun"),
 ("食べる","たべる","to eat","友達と昼ご飯を食べます。","I eat lunch with a friend.","N5","verb"),
 ("冷たい","つめたい","cold to the touch","この水は冷たいです。","This water is cold.","N5","い-adjective"),
 ("傘","かさ","umbrella","雨なので傘を持ちます。","I take an umbrella because it is raining.","N4","noun"),
 ("急ぐ","いそぐ","to hurry","電車に間に合うように急ぎます。","I hurry to catch the train.","N4","verb"),
 ("病院","びょういん","hospital","病院で受付を済ませました。","I checked in at the hospital.","N4","noun"),
 ("予約","よやく","reservation; appointment","電話で予約をしました。","I made a reservation by phone.","N4","noun; する-verb"),
 ("受付","うけつけ","reception; check-in","受付は一階にあります。","Reception is on the first floor.","N4","noun"),
 ("会計","かいけい","payment; checkout","食事の後、会計をしました。","I paid after the meal.","N4","noun; する-verb"),
 ("間に合う","まにあう","to be in time","九時の会議に間に合いました。","I was in time for the nine o'clock meeting.","N4","verb"),
 ("経験","けいけん","experience","旅行で新しい経験をしました。","I had a new experience on the trip.","N4","noun; する-verb"),
 ("相談","そうだん","consultation","予定について先輩に相談します。","I consult a senior colleague about the plan.","N3","noun; する-verb"),
 ("約束","やくそく","promise; arrangement","友達との約束を守ります。","I keep my promise to my friend.","N3","noun; する-verb"),
 ("中止","ちゅうし","cancellation","雨で試合が中止になりました。","The match was cancelled due to rain.","N3","noun; する-verb"),
 ("延期","えんき","postponement","行事を来週に延期します。","We postpone the event until next week.","N3","noun; する-verb"),
 ("変更","へんこう","change","予約の時間を変更しました。","I changed the reservation time.","N3","noun; する-verb"),
 ("確認","かくにん","confirmation; checking","出発前に時刻を確認します。","I check the time before departure.","N3","noun; する-verb"),
 ("遅れる","おくれる","to be late; be delayed","道路が混んで到着が遅れました。","Traffic delayed our arrival.","N3","verb"),
 ("持参","じさん","bringing something with you","会場には筆記用具を持参します。","I bring writing materials to the venue.","N3","noun; する-verb"),
 ("分析","ぶんせき","analysis","調査結果を分析します。","We analyze the survey results.","N2","noun; する-verb"),
 ("柔軟","じゅうなん","flexible","状況に合わせて柔軟に対応します。","We respond flexibly to the situation.","N2","な-adjective"),
 ("貢献","こうけん","contribution","地域の活動に貢献したいです。","I want to contribute to local activities.","N2","noun; する-verb"),
 ("妥当","だとう","reasonable; appropriate","その判断は妥当だと思います。","I think that judgment is reasonable.","N2","な-adjective"),
 ("慎重","しんちょう","careful; cautious","資料を慎重に確認します。","I check the materials carefully.","N2","な-adjective"),
 ("具体的","ぐたいてき","specific; concrete","具体的な例を示してください。","Please give a specific example.","N2","な-adjective"),
 ("見直す","みなおす","to reconsider; review","時間の使い方を見直します。","I review how I use my time.","N2","verb"),
 ("配分","はいぶん","allocation","予算の配分を考えます。","We consider the budget allocation.","N2","noun; する-verb"),
 ("緻密","ちみつ","meticulous; detailed","緻密な計画を立てました。","We made a meticulous plan.","N1","な-adjective"),
 ("妥協","だきょう","compromise","話し合いで妥協点を探ります。","We seek a compromise through discussion.","N1","noun; する-verb"),
 ("示唆","しさ","suggestion; implication","結果は新しい可能性を示唆しています。","The results suggest a new possibility.","N1","noun; する-verb"),
 ("懸念","けねん","concern","担当者は費用への懸念を示しました。","The person in charge expressed concern about costs.","N1","noun; する-verb"),
 ("是正","ぜせい","correction of an improper state","不公平な制度の是正を求めます。","We call for correction of the unfair system.","N1","noun; する-verb"),
 ("早計","そうけい","hasty judgment","結論を出すのは早計です。","It is premature to draw a conclusion.","N1","noun; な-adjective"),
 ("曖昧","あいまい","vague; ambiguous","曖昧な説明を避けます。","We avoid vague explanations.","N1","な-adjective"),
 ("余地","よち","room; scope","改善の余地があります。","There is room for improvement.","N1","noun"),
 ("注文","ちゅうもん","order","ご注文を確認します。","I will confirm your order.","","noun; する-verb"),
 ("利用者","りようしゃ","service user","利用者の希望を確認します。","We confirm the service user's preference.","","noun"),
 ("手すり","てすり","handrail","廊下に手すりがあります。","There is a handrail in the corridor.","","noun"),
 ("収穫","しゅうかく","harvest","今日は三番の列を収穫します。","Today we harvest row three.","","noun; する-verb"),
 ("苗","なえ","seedling","苗を丁寧に植えます。","We plant the seedlings carefully.","","noun"),
 ("種","たね","seed","袋に種が入っています。","The bag contains seeds.","","noun"),
 ("氏名","しめい","full name","ここに氏名を書いてください。","Please write your full name here.","","noun"),
 ("住所","じゅうしょ","address","住所を確認しました。","I confirmed the address.","","noun"),
]
VOCABULARY = [{"id":f"word-{i+1:03d}","word":w,"kanji":w,"kana":k,"furigana":k,
               "meaning":m,"example":e,"translation":t,"level":l,"partOfSpeech":p,
               "difficulty":{"N5":1,"N4":2,"N3":3,"N2":4,"N1":5}.get(l,2),
               "copyrightStatus":"original","searchTerms":[w,k,m.casefold(),l.casefold()]}
              for i,(w,k,m,e,t,l,p) in enumerate(WORD_ROWS)]

KANJI_ROWS = [
 ("水","スイ","みず","water","水曜日（すいようび）Wednesday; 水（みず）water","水を飲みます。","I drink water.","N5"),
 ("日","ニチ・ジツ","ひ・か","day; sun","日曜日（にちようび）Sunday; 毎日（まいにち）every day","日曜日に休みます。","I rest on Sunday.","N5"),
 ("学","ガク","まなぶ","learn; study","学校（がっこう）school; 学生（がくせい）student","学校で日本語を学びます。","I learn Japanese at school.","N5"),
 ("時","ジ","とき","time; hour","八時（はちじ）eight o'clock; 時間（じかん）time","八時に出発します。","We leave at eight.","N5"),
 ("急","キュウ","いそぐ","hurry; urgent","急ぐ（いそぐ）hurry; 急行（きゅうこう）express train","駅へ急ぎます。","I hurry to the station.","N4"),
 ("病","ビョウ","やむ・やまい","illness","病院（びょういん）hospital; 病気（びょうき）illness","病院は駅の近くです。","The hospital is near the station.","N4"),
 ("予","ヨ","—","beforehand","予約（よやく）reservation; 予定（よてい）plan","予定を確認します。","I check the plan.","N4"),
 ("院","イン","—","institution","病院（びょういん）hospital; 大学院（だいがくいん）graduate school","病院で予約をしました。","I made an appointment at the hospital.","N4"),
 ("相","ソウ・ショウ","あい","mutual; appearance","相談（そうだん）consultation; 相手（あいて）other person","先生に相談しました。","I consulted the teacher.","N3"),
 ("談","ダン","—","talk; discussion","相談（そうだん）consultation; 面談（めんだん）interview","午後に面談があります。","There is an interview in the afternoon.","N3"),
 ("約","ヤク","—","promise; approximate","約束（やくそく）promise; 予約（よやく）reservation","約束を守ります。","I keep my promise.","N3"),
 ("変","ヘン","かわる・かえる","change","変更（へんこう）change; 変化（へんか）change in state","時刻が変更されました。","The time has been changed.","N3"),
 ("柔","ジュウ・ニュウ","やわらかい","soft; flexible","柔軟（じゅうなん）flexible; 柔道（じゅうどう）judo","柔軟な考え方が必要です。","Flexible thinking is necessary.","N2"),
 ("軟","ナン","やわらかい","soft","柔軟（じゅうなん）flexibility; 軟化（なんか）softening","態度が軟化しました。","The attitude softened.","N2"),
 ("貢","コウ・ク","みつぐ","contribute","貢献（こうけん）contribution","地域に貢献します。","I contribute to the community.","N2"),
 ("慎","シン","つつしむ","careful; restrained","慎重（しんちょう）careful; 慎む（つつしむ）refrain","慎重に判断します。","We judge carefully.","N2"),
 ("緻","チ","—","fine; detailed","緻密（ちみつ）meticulous; 精緻（せいち）elaborate","緻密な計画です。","It is a meticulous plan.","N1"),
 ("妥","ダ","—","appropriate","妥当（だとう）reasonable; 妥協（だきょう）compromise","妥当な結論だと思います。","I think the conclusion is reasonable.","N1"),
 ("懸","ケン・ケ","かける・かかる","suspend; concern","懸念（けねん）concern; 懸命（けんめい）earnest","懸念を伝えました。","I communicated my concern.","N1"),
 ("是","ゼ","—","right; this","是正（ぜせい）correction; 是非（ぜひ）by all means; right and wrong","問題の是正を求めます。","We request correction of the problem.","N1"),
]
KANJI=[{"id":f"kanji-{i+1:03d}","character":c,"onyomi":o,"kunyomi":k,"meaning":m,
        "compounds":comp,"example":e,"translation":t,"level":l,"copyrightStatus":"original",
        "searchTerms":[c,m.casefold(),o,k]} for i,(c,o,k,m,comp,e,t,l) in enumerate(KANJI_ROWS)]

SOURCES = [
 {"id":"jlpt-structure","organization":"The Japan Foundation / Japan Educational Exchanges and Services",
  "title":"JLPT test sections and items","officialDomain":"jlpt.jp","url":"https://www.jlpt.jp/e/guideline/testsections.html",
  "exam":"jlpt","examType":"jlpt","lastChecked":"2026-10-06","lastVerified":"2026-10-06","active":True,
  "notes":"Organizer information about sections and timing. Check local hosts separately for registration and schedules. No question text was copied."},
 {"id":"jpt-structure","organization":"JPT examination organizer",
  "title":"JPT test question composition","officialDomain":"jptest.jp","url":"https://www.jptest.jp/en/test/composition.php",
  "exam":"jpt","examType":"jpt","lastChecked":"2026-10-06","lastVerified":"2026-10-06","active":True,
  "notes":"Organizer reference for section composition and timing. Practice accuracy does not reproduce the official scaled score."},
 {"id":"jft-about","organization":"The Japan Foundation",
  "title":"About the JFT-Basic","officialDomain":"jpf.go.jp","url":"https://www.jpf.go.jp/jft-basic/e/about/index.html",
  "exam":"jft","examType":"jft","lastChecked":"2026-10-06","lastVerified":"2026-10-06","active":True,
  "notes":"Official test overview. Check the organizer and test provider for current procedures and schedules."},
 {"id":"ssw-support","organization":"Immigration Services Agency of Japan",
  "title":"Support website for the Specified Skilled Worker program","officialDomain":"ssw.go.jp","url":"https://www.ssw.go.jp/en/",
  "exam":"ssw","examType":"ssw","lastChecked":"2026-10-06","lastVerified":"2026-10-06","active":True,
  "notes":"Government entry point for current system and test information. The starter study fields are a content selection, not a complete current legal field list."},
]

SSW_FIELDS = [
 {"id":"food-service","title":"Food Service","subtitle":"Orders, ingredients, and clear workplace communication",
  "overview":"Practice the Japanese used to confirm orders, read a kitchen notice, and ask about ingredients. These original scenarios introduce language and terminology; they do not constitute a full industry skill course or eligibility advice.",
  "topics":["Orders and quantities","Ingredients and confirmation","Workplace notices","Procedure reading"],"sourceIds":["ssw-support"],"enabled":True,"order":1},
 {"id":"nursing-care","title":"Nursing Care","subtitle":"Respectful requests, equipment words, and clarification",
  "overview":"Build language for respectful offers, understanding a service user's preference, and confirming an unfamiliar instruction. Real care follows professional training and each person's care plan.",
  "topics":["Care equipment vocabulary","Respectful communication","Clarifying instructions","Record terminology"],"sourceIds":["ssw-support"],"enabled":True,"order":2},
 {"id":"agriculture","title":"Agriculture","subtitle":"Seeds, seedlings, harvests, and daily work notes",
  "overview":"Learn agricultural terms and read simple task assignments. Practice asking for equipment instructions and understanding a supervisor's message. Real procedures depend on the equipment and farm.",
  "topics":["Crop vocabulary","Daily work notes","Instruction requests","Break announcements"],"sourceIds":["ssw-support"],"enabled":True,"order":3},
]

EXAM_CONFIGS=[]
for level, sections in {
 "N5":[("Vocabulary",20),("Grammar + Reading",40),("Listening",30)],
 "N4":[("Vocabulary",25),("Grammar + Reading",55),("Listening",35)],
 "N3":[("Vocabulary",30),("Grammar + Reading",70),("Listening",40)],
 "N2":[("Language Knowledge + Reading",105),("Listening",50)],
 "N1":[("Language Knowledge + Reading",110),("Listening",55)],
}.items():
    EXAM_CONFIGS.append({"id":f"jlpt-{level.lower()}","exam":"jlpt","level":level,"enabled":True,
                        "title":f"JLPT {level}","sections":[{"name":n,"minutes":m} for n,m in sections],
                        "sourceId":"jlpt-structure","lastVerified":"2026-10-06",
                        "notes":"Organizer reference timing. The starter bank cannot provide a full official-length mock. Listening requires recorded audio."})
EXAM_CONFIGS.extend([
 {"id":"jpt","exam":"jpt","level":"","title":"JPT","enabled":True,
  "sections":[{"name":"Listening","minutes":45,"questionCount":100},{"name":"Reading","minutes":50,"questionCount":100}],
  "sourceId":"jpt-structure","lastVerified":"2026-10-06","notes":"Practice Estimate — Not an Official JPT Score. Listening length may vary. No complete listening pack is bundled."},
 {"id":"jft","exam":"jft","level":"","title":"JFT-Basic","enabled":True,
  "sections":[{"name":"Script and Vocabulary"},{"name":"Conversation and Expression"},{"name":"Listening Comprehension"},{"name":"Reading Comprehension"}],
  "sourceId":"jft-about","lastVerified":"2026-10-06","notes":"Learning-section labels; verify current organizer test details. No complete listening pack is bundled."},
 {"id":"ssw","exam":"ssw","level":"","title":"SSW","enabled":True,"sourceId":"ssw-support","lastVerified":"2026-10-06",
  "notes":"Field metadata is editable. No single timing or legal field-count assumption applies across all field exams."},
])


def make_images():
    dest=ROOT / "assets" / "images"
    dest.mkdir(parents=True,exist_ok=True)
    jp_path=Path("C:/Windows/Fonts/YuGothB.ttc")
    if not jp_path.exists():
        jp_path=Path("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")
    if not jp_path.exists():
        raise RuntimeError("A Japanese font is required to author the original notice images.")
    font=lambda s:ImageFont.truetype(str(jp_path),s)
    specs=[
     ("shop_hours.png","営業時間",["平日  9:00 ～ 20:00","土曜  10:00 ～ 18:00","日曜  お休み"],"架空の店舗・読解練習",(28,83,68)),
     ("clinic_notice.png","受付時間",["午前  9:00 ～ 12:00","午後  14:00 ～ 17:00","日曜・祝日  お休み"],"架空の施設・読解練習",(41,74,101)),
     ("wet_floor.png","足元注意",["床がぬれています","清掃中"],"オリジナルの練習用掲示",(119,75,12)),
    ]
    for name,title,lines,footer,color in specs:
        img=Image.new("RGB",(900,600),(247,244,236))
        d=ImageDraw.Draw(img)
        d.rounded_rectangle((30,30,870,570),radius=24,fill=(255,255,255),outline=color,width=5)
        d.rounded_rectangle((30,30,870,157),radius=24,fill=color)
        d.rectangle((30,100,870,157),fill=color)
        def center(txt,y,sz,fill):
            f=font(sz); box=d.textbbox((0,0),txt,font=f)
            d.text(((900-(box[2]-box[0]))/2,y),txt,font=f,fill=fill)
        center(title,56,52,(255,255,255))
        for i,line in enumerate(lines):
            center(line,190+i*95,43,color)
        center(footer,505,21,(105,111,108))
        img.save(dest/name,optimize=True)


def build():
    OUT.mkdir(parents=True,exist_ok=True)
    if len(QUESTIONS)!=100:
        raise ValueError(f"Expected 100 authored questions, found {len(QUESTIONS)}")
    # Stable gzip timestamp makes repeated builds reproducible.
    payload=json.dumps({"questions":QUESTIONS},ensure_ascii=False,separators=(",",":")).encode("utf-8")
    compressed=gzip.compress(payload,compresslevel=9,mtime=0)
    manifest={"id":"michi-starter","title":"Michi · Starter collection","exam":"all","level":"all",
              "category":"Mixed","version":1,"filePath":"content/michi-starter-v1.json.gz",
              "fileSize":len(compressed),"checksum":hashlib.sha256(compressed).hexdigest(),
              "questionCount":len(QUESTIONS),"published":True,"isPublished":True,
              "minimumAppVersion":"1.0.0","createdAt":"2026-10-06T00:00:00Z",
              "releaseNotes":"100 original starter practice questions; four explanation languages; human/ licensed listening audio pending.",
              "reviewStatus":"starter-reviewed","academicReviewRequired":True}
    (OUT/"michi-starter-v1.json.gz").write_bytes(compressed)
    (OUT/"starter.json").write_text(json.dumps({"manifest":manifest,"questions":QUESTIONS},ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    (OUT/"manifest.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    catalog={"schemaVersion":1,"contentLanguage":"en","lessons":LESSONS,"vocabulary":VOCABULARY,"kanji":KANJI,
             "sswFields":SSW_FIELDS,"sources":SOURCES,"examConfigs":EXAM_CONFIGS,
             "contentNotice":"Original starter collection. Levels are editorial estimates. Independent educator and native-speaker review required before public release. Listening material is transcript study; recorded audio is not bundled."}
    (OUT/"catalog.json").write_text(json.dumps(catalog,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    make_images()
    print(json.dumps({"questions":len(QUESTIONS),"lessons":len(LESSONS),"vocabulary":len(VOCABULARY),"kanji":len(KANJI),"compressedBytes":len(compressed),"sha256":manifest["checksum"]},indent=2))


if __name__=="__main__":
    build()


