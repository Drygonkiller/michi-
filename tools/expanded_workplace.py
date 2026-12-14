"""Author 100 original Japanese language practice items for the online pilot.

Run: python tools/expanded_workplace.py
No external exam content, audio, networking, or independent educator approval.
"""
from collections import Counter
import json
from pathlib import Path
import random
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
QUESTIONS = []
INSTRUCTION = {
    "en": "Read the Japanese question and choose the best answer.",
    "ja": "日本語の問題を読んで、最も適切な答えを選んでください。",
    "ne": "जापानी प्रश्न पढेर सबैभन्दा उपयुक्त उत्तर छान्नुहोस्।",
    "hi": "जापानी प्रश्न पढ़कर सबसे उपयुक्त उत्तर चुनें।",
}


def q(id, exam, category, kind, prompt, options, en, ja, ne, hi,
      *, passage="", field="", tags=(), answer=0, difficulty=2):
    assert len(options) == 4 and len(set(options)) == 4, id
    opts = [{"id": chr(97 + i), "text": value} for i, value in enumerate(options)]
    correct = opts[answer]["id"]
    random.Random(id).shuffle(opts)
    translations = dict(INSTRUCTION)
    translations["ja"] = prompt
    QUESTIONS.append({
        "id": id, "exam": exam, "level": "", "fieldId": field,
        "section": category, "category": category,
        "subcategory": tags[0] if tags else category,
        "difficulty": difficulty, "type": kind, "prompt": prompt,
        "furigana": "", "passage": passage, "translations": translations,
        "explanations": {"en": en, "ja": ja, "ne": ne, "hi": hi},
        "options": opts, "correctAnswers": [correct], "audioAsset": None,
        "imageAsset": None, "tags": list(tags),
        "estimatedTime": 90 if passage else 45, "relatedLessonId": "",
        "sourceType": "original", "sourceReference": None,
        "copyrightStatus": "original", "reviewStatus": "starter-reviewed",
        "isPublished": True, "createdAt": "2026-10-13T00:00:00Z",
        "updatedAt": "2026-10-15T00:00:00Z", "version": 1,
        "searchTerms": [unicodedata.normalize("NFKC", s).casefold()
                        for s in [prompt, passage, en, ja, ne, hi,
                                  exam, category, field, *tags] if s],
    })


def kanji(id, exam, word, reading, distractors, en, ja, ne, hi, field=""):
    q(id, exam, "Kanji", "kanji", f"「{word}」の読み方はどれですか。",
      [reading, *distractors],
      f"{word} is read {reading} and means {en}.",
      f"{word}は「{reading}」と読みます。{ja}",
      f"{word} लाई {reading} पढिन्छ। यसको अर्थ {ne} हो।",
      f"{word} को {reading} पढ़ते हैं। इसका अर्थ {hi} है।",
      field=field, tags=["word-reading", word, reading])


# JPT: workplace correspondence, ordinary grammar, and text comprehension.
kanji("jpt-extra-001", "jpt", "営業", "えいぎょう", ["えいごう", "けいぎょう", "えいきょう"], "business operations or sales", "商売や販売の活動を表す言葉です。", "व्यापार वा बिक्रीको काम", "व्यापार या बिक्री का काम")
kanji("jpt-extra-002", "jpt", "請求", "せいきゅう", ["せいきょう", "しょうきゅう", "せんきゅう"], "a request for payment or another claim", "代金などの支払いを求めることです。", "भुक्तानी वा अन्य माग", "भुगतान या अन्य दावा")
kanji("jpt-extra-003", "jpt", "納品", "のうひん", ["のうびん", "ないひん", "のうしな"], "delivery of ordered goods", "注文された品物を相手に届けることです。", "अर्डर गरिएका सामानको डेलिभरी", "ऑर्डर किए सामान की डिलीवरी")
kanji("jpt-extra-004", "jpt", "経費", "けいひ", ["きょうひ", "けいび", "けんひ"], "expenses", "仕事などに必要なお金を表します。", "काममा लाग्ने खर्च", "काम पर होने वाला खर्च")
kanji("jpt-extra-005", "jpt", "面接", "めんせつ", ["めんせき", "めんぜつ", "まんせつ"], "an interview", "直接会って話を聞くことです。", "अन्तर्वार्ता", "साक्षात्कार")
kanji("jpt-extra-006", "jpt", "担当", "たんとう", ["だんとう", "たんどう", "たんと"], "being responsible for an assigned task", "ある仕事を受け持つことです。", "तोकिएको कामको जिम्मेवारी", "सौंपे हुए काम की ज़िम्मेदारी")
kanji("jpt-extra-007", "jpt", "到着", "とうちゃく", ["とうちょく", "どうちゃく", "とうじゃく"], "arrival", "目的の場所に着くことです。", "गन्तव्यमा आइपुग्नु", "गंतव्य पर पहुँचना")
kanji("jpt-extra-008", "jpt", "見積書", "みつもりしょ", ["みつもりじょ", "みせきしょ", "みつもりしゅ"], "a written price estimate", "予定の金額などを書いた書類です。", "अनुमानित मूल्य लेखिएको कागजात", "अनुमानित कीमत का दस्तावेज़")

q("jpt-extra-009", "jpt", "Grammar", "grammar", "資料はメールで送る（　）、印刷して受付に置いてください。", ["だけでなく", "ためだけ", "ところだけ", "わけだけ"],
  "だけでなく adds a second action: send the material by email and also leave printed copies at reception.",
  "「だけでなく」は、メールで送ることに加えて、印刷物も置くことを表します。",
  "だけでなく ले थप काम जोड्छ: सामग्री इमेलमा पठाउनुका साथै छापेर स्वागत कक्षमा राख्नुहोस्।",
  "だけでなく दूसरा काम जोड़ता है: सामग्री ईमेल से भेजने के साथ छपी प्रतियाँ रिसेप्शन पर रखें।", tags=["addition"])
q("jpt-extra-010", "jpt", "Grammar", "grammar", "会議が終わり（　）、議事録を送ります。", ["次第", "ほど", "ばかり", "さえ"],
  "Verb stem + 次第 means as soon as the action is completed. The minutes will be sent as soon as the meeting ends.",
  "動詞のます形の語幹＋次第で、終わったらすぐに次の行動をすることを表します。",
  "क्रियाको ます रूपको आधार + 次第 ले काम सकिएलगत्तै अर्को काम हुने जनाउँछ। बैठकपछि तुरुन्त विवरण पठाइनेछ।",
  "क्रिया के ます रूप के आधार + 次第 से काम होते ही अगला काम करना बताते हैं। बैठक समाप्त होते ही विवरण भेजेंगे।", tags=["as-soon-as"], difficulty=3)
q("jpt-extra-011", "jpt", "Grammar", "grammar", "明日までに返事をいただける（　）、大変助かります。", ["と", "を", "で", "へ"],
  "と introduces the condition that would help: receiving a reply by tomorrow. The other particles do not join these clauses this way.",
  "「返事をいただけると、助かります」は、返事があれば助かるという条件を表します。",
  "と ले सर्त जोड्छ। भोलिसम्म जवाफ पाएमा धेरै सहयोग हुन्छ भन्ने अर्थ हो।",
  "と शर्त जोड़ता है। कल तक उत्तर मिल जाए तो बहुत सहायता होगी।", tags=["conditional"])
q("jpt-extra-012", "jpt", "Grammar", "grammar", "担当者がいないことを理由として述べる文を完成させてください。\n担当者が不在の（　）、私が対応いたします。", ["ため", "ながら", "ほど", "まま"],
  "Noun + のため gives a reason. The speaker will handle the matter because the person responsible is absent.",
  "名詞＋のためで理由を表します。担当者がいないので、話し手が対応します。",
  "नाम + のため ले कारण बताउँछ। जिम्मेवार व्यक्ति नभएकाले वक्ताले काम सम्हाल्छन्।",
  "संज्ञा + のため कारण बताता है। ज़िम्मेदार व्यक्ति अनुपस्थित है इसलिए वक्ता काम संभालेगा।", tags=["reason"])
q("jpt-extra-013", "jpt", "Grammar", "grammar", "先方が希望した日に訪問することになりました。先方の都合に（　）、訪問日を変更しました。", ["合わせて", "比べて", "反して", "わたって"],
  "都合に合わせて means adjusting to the other party's availability. 比べて compares, 反して contrasts, and わたって describes a span.",
  "「都合に合わせて」は、相手の予定に合うようにすることです。",
  "都合に合わせて ले अर्को पक्षको अनुकूल समयअनुसार मिलाउनु भन्ने अर्थ दिन्छ।",
  "都合に合わせて का अर्थ दूसरे पक्ष की सुविधा के अनुसार समय मिलाना है।", tags=["availability"])
q("jpt-extra-014", "jpt", "Grammar", "grammar", "確認の後で提出するという順序を表す文を完成させてください。\nこの報告書は、部長に確認して（　）から提出します。", ["いただいて", "いただく", "いただいた", "いただきます"],
  "確認していただいてから uses the te-form before から to mean after receiving the manager's check.",
  "「て形＋から」は順序を表します。「確認していただいてから提出します」が自然です。",
  "て रूप + から ले क्रम बताउँछ। प्रमुखबाट जाँच गराएपछि प्रतिवेदन बुझाइन्छ।",
  "て रूप + から क्रम बताता है। प्रमुख से जाँच करवाने के बाद रिपोर्ट जमा करेंगे।", tags=["sequence", "polite-request"])
q("jpt-extra-015", "jpt", "Grammar", "grammar", "準備はすでに終わっています。今から会場に向かう（　）です。", ["ところ", "たびに", "まま", "はずだった"],
  "Dictionary form + ところです describes being about to act. 今から indicates the speaker is about to head to the venue.",
  "「動詞の辞書形＋ところです」は、これから行動する直前を表します。",
  "क्रियाको शब्दकोश रूप + ところです ले अब काम सुरु गर्न लागेको अवस्था जनाउँछ।",
  "क्रिया के मूल रूप + ところです से अभी काम शुरू करने वाले होने की स्थिति बताते हैं।", tags=["about-to"])
q("jpt-extra-016", "jpt", "Vocabulary", "vocabulary", "会議の内容を忘れないように、要点を（　）しました。", ["メモ", "予約", "出勤", "配達"],
  "メモする means to make a note. Writing down the main points helps retain the meeting's content.",
  "「要点をメモする」は、大事な点を書き留めることです。",
  "要点をメモする भनेको मुख्य बुँदाहरू टिपोट गर्नु हो। यसले बैठकको कुरा सम्झन मद्दत गर्छ।",
  "要点をメモする का अर्थ मुख्य बातें नोट करना है। इससे बैठक की बात याद रहती है।", tags=["meeting-notes"])

q("jpt-extra-017", "jpt", "Reading", "reading", "このメールで変更されたのは、説明会の何ですか。", ["開始時刻", "開催日", "参加費", "会場"],
  "The start is moved from 14:00 to 15:00. The date and room are unchanged; no participation fee is mentioned.",
  "午後二時から三時に変更するので、変わったのは開始時刻です。日付と会場は同じです。",
  "सुरु हुने समय दिउँसो दुईबाट तीन बजे भएको छ। मिति र कोठा उही छन्।",
  "शुरू होने का समय दो बजे से तीन बजे हुआ है। तारीख और कमरा वही हैं।",
  passage="説明会について\n十月二十日の説明会は、午後二時から午後三時開始に変更します。開催日と会場（二階会議室）は変わりません。", tags=["schedule-change"])
q("jpt-extra-018", "jpt", "Reading", "reading", "この連絡によると、資料を送る期限はいつですか。", ["火曜日の午前十時", "月曜日の午前十時", "火曜日の午後十時", "水曜日の正午"],
  "The message explicitly requests sending the material by 10:00 on Tuesday; the meeting itself is on Wednesday.",
  "資料は「火曜日の午前十時まで」です。水曜日は会議の日です。",
  "सामग्री मङ्गलबार बिहान दस बजेसम्म पठाउनुपर्छ। बुधबार बैठक हुन्छ।",
  "सामग्री मंगलवार सुबह दस बजे तक भेजनी है। बुधवार बैठक है।",
  passage="水曜日の会議で使う資料を、火曜日の午前十時までにメールで送ってください。こちらで人数分を印刷します。", tags=["deadline"])
q("jpt-extra-019", "jpt", "Reading", "reading", "注文した品物の発送は、いつになる予定ですか。", ["金曜日", "木曜日", "土曜日", "月曜日"],
  "The shop plans to dispatch on Friday. Saturday is the expected arrival date, not the dispatch date.",
  "発送予定は金曜日です。土曜日は到着予定の日です。",
  "पठाउने दिन शुक्रबार हो। शनिबार आइपुग्ने अनुमानित दिन हो।",
  "भेजने का दिन शुक्रवार है। शनिवार पहुँचने की अनुमानित तारीख है।",
  passage="ご注文の商品は金曜日に発送する予定です。到着は土曜日を予定しておりますが、交通状況によって遅れる場合があります。", tags=["dispatch-arrival"])
q("jpt-extra-020", "jpt", "Reading", "reading", "訪問者は、この案内に従って最初に何をしますか。", ["一階の受付で名前を伝える", "三階の会議室へ直接行く", "二階で料金を払う", "屋上で担当者を待つ"],
  "Visitors first give their names at the first-floor reception. The receptionist then contacts the responsible person.",
  "最初に一階の受付で名前を伝えます。その後、受付が担当者に連絡します。",
  "पहिले पहिलो तलाको स्वागत कक्षमा नाम भन्नुपर्छ। त्यसपछि कर्मचारीले जिम्मेवार व्यक्तिलाई खबर गर्छन्।",
  "पहले पहली मंज़िल के रिसेप्शन पर नाम बताना है। उसके बाद रिसेप्शन कर्मचारी ज़िम्मेदार व्यक्ति को बुलाता है।",
  passage="ご来社の皆様へ\nまず一階の受付でお名前をお伝えください。受付から担当者に連絡いたします。担当者が来るまで受付前の椅子でお待ちください。", tags=["visitor-instructions"])
q("jpt-extra-021", "jpt", "Reading", "reading", "この社内連絡では、忘れ物をどこへ取りに行きますか。", ["総務の窓口", "食堂の入口", "三階の倉庫", "駅の案内所"],
  "An umbrella found at the cafeteria entrance is held by the general affairs counter. The entrance is where it was found.",
  "傘を預かっているのは総務の窓口です。食堂の入口は見つかった場所です。",
  "छाता प्रशासनको काउन्टरमा राखिएको छ। भोजनालयको प्रवेशद्वार भेटिएको ठाउँ हो।",
  "छाता सामान्य प्रशासन के काउंटर पर रखा है। भोजनालय का प्रवेशद्वार मिलने की जगह है।",
  passage="忘れ物のお知らせ\n食堂の入口で青い傘が見つかりました。総務の窓口で預かっています。心当たりのある方は、午後五時までにお越しください。", tags=["lost-property"])
q("jpt-extra-022", "jpt", "Reading", "reading", "この案内で、会議室の予約をする方法はどれですか。", ["社内の予約ページを使う", "受付に電話する", "紙の表に名前を書く", "部長に郵便を送る"],
  "From next month, bookings use the internal reservation page. The paper sheet will no longer be used.",
  "来月から社内の予約ページを使います。紙の予約表は使わなくなります。",
  "अर्को महिनादेखि कम्पनीको आरक्षण पृष्ठ प्रयोग गरिन्छ। कागजी तालिका प्रयोग हुँदैन।",
  "अगले महीने से कंपनी के आरक्षण पेज का उपयोग होगा। कागज़ की सूची का उपयोग बंद होगा।",
  passage="来月から、会議室は社内の予約ページで予約してください。これまでの紙の予約表は使用しません。予約方法の説明はページの右上にあります。", tags=["reservation-system"])
q("jpt-extra-023", "jpt", "Reading", "reading", "この連絡によると、研修に参加できない人は何をしますか。", ["水曜日までに担当者へメールする", "木曜日に会場へ電話する", "参加費を支払う", "同僚に代わりに出席してもらう"],
  "Those unable to attend must email the organizer by Wednesday. The notice does not ask for a substitute or payment.",
  "参加できない人は、水曜日までに担当者へメールします。",
  "सहभागी हुन नसक्नेले बुधबारसम्म जिम्मेवार व्यक्तिलाई इमेल पठाउनुपर्छ।",
  "भाग न ले सकने वाले बुधवार तक ज़िम्मेदार व्यक्ति को ईमेल भेजेंगे।",
  passage="金曜日の研修について\n全員の席を用意しています。参加できない場合は、水曜日までに担当者へメールで連絡してください。", tags=["absence-notice"])
q("jpt-extra-024", "jpt", "Reading", "reading", "コピー機は、点検の日の何時から使えますか。", ["午前十一時", "午前九時", "午前十時", "午後二時"],
  "The copier cannot be used during inspection from 09:00 to 11:00; it can be used from 11:00 afterward.",
  "点検は午前九時から十一時までです。点検後の十一時から使えます。",
  "जाँच बिहान नौदेखि एघार बजेसम्म हुन्छ। त्यसपछि एघार बजेदेखि प्रयोग गर्न सकिन्छ।",
  "जाँच सुबह नौ से ग्यारह बजे तक है। उसके बाद ग्यारह बजे से मशीन उपयोग कर सकते हैं।",
  passage="コピー機の点検\n明日は午前九時から十一時まで点検を行います。この時間は使えません。点検が終わったら、通常どおり利用できます。", tags=["equipment-notice"])
q("jpt-extra-025", "jpt", "Reading", "reading", "このメールで依頼しているのは何ですか。", ["見積書の数量を直すこと", "発送先を変えること", "注文を取り消すこと", "支払日を遅らせること"],
  "The writer requests correcting the estimate's quantity from ten to twelve. Nothing is changed about shipping or payment.",
  "見積書の数量を十個から十二個に直す依頼です。注文の取り消しではありません。",
  "मूल्यपत्रको परिमाण दसबाट बाह्र बनाउने अनुरोध हो। अर्डर रद्द गर्न भनेको होइन।",
  "कीमत के दस्तावेज़ में संख्या दस से बारह करने का अनुरोध है। ऑर्डर रद्द नहीं किया जा रहा।",
  passage="見積書をお送りいただき、ありがとうございます。数量が十個となっていますが、希望は十二個です。数量を修正した見積書をもう一度送っていただけますか。", tags=["business-email"])
q("jpt-extra-026", "jpt", "Reading", "reading", "この社内メモによると、昼の打ち合わせをする場所はどこですか。", ["第二会議室", "第一会議室", "食堂", "受付前"],
  "The first room is used by another group, so the lunchtime meeting moves to the second meeting room.",
  "第一会議室は別のグループが使うので、第二会議室で行います。",
  "पहिलो बैठक कोठा अर्को समूहले प्रयोग गर्छ, त्यसैले दोस्रो कोठामा बैठक हुन्छ।",
  "पहला बैठक कक्ष दूसरा समूह उपयोग करेगा, इसलिए बैठक दूसरे कक्ष में होगी।",
  passage="今日の昼の打ち合わせは、第二会議室で行います。第一会議室は別のグループが使います。開始時刻は予定どおり十二時半です。", tags=["meeting-room"])
q("jpt-extra-027", "jpt", "Vocabulary", "vocabulary", "「予定を前倒しする」に最も近い意味はどれですか。", ["予定より早い時期にする", "予定より遅い時期にする", "予定をすべて取り消す", "予定の場所だけを変える"],
  "前倒し means bringing a planned date or time forward, so it happens earlier than initially planned.",
  "前倒しは、予定していた時期より早くすることです。遅くするのは延期です。",
  "前倒し भनेको तय गरिएको समयभन्दा अघि सार्नु हो। पछि सार्नु 延期 हो।",
  "前倒し का अर्थ तय समय से पहले करना है। बाद के लिए टालना 延期 है।", tags=["schedule-vocabulary"], difficulty=3)
q("jpt-extra-028", "jpt", "Workplace", "conversation", "会話を読んで答えてください。\nA：資料のコピーはもうできましたか。\nB：あと五部印刷すれば終わります。\nBの作業はどのような状態ですか。", ["まだ終わっていない", "全部終わっている", "一部も印刷していない", "コピーを取り消した"],
  "あと五部 means five copies remain. The printing is not finished, and the dialogue does not say that none have been printed.",
  "「あと五部」で、まだ五部残っていると分かります。全部は終わっていません。",
  "あと五部 ले अझै पाँच प्रति बाँकी छन् भन्छ। सबै छपाइ सकिएको छैन।",
  "あと五部 से पता चलता है कि पाँच प्रतियाँ बाकी हैं। सारी छपाई समाप्त नहीं हुई।", tags=["remaining-work"])
q("jpt-extra-029", "jpt", "Workplace", "conversation", "会話を読んで、Aの依頼を選んでください。\nA：田中さんへの伝言をお願いできますか。明日の訪問は午後一時に変更になりました。\nB：承知しました。", ["訪問時刻の変更を田中さんに伝える", "訪問を取り消す", "今日の会議を予約する", "田中さんの住所を調べる"],
  "A asks B to pass on the message that tomorrow's visit is now at 13:00. The visit is changed, not cancelled.",
  "Aは、明日の訪問時刻が午後一時に変わったことを田中さんに伝えてほしいと言っています。",
  "A ले भोलिको भेट दिउँसो एक बजे भएको खबर तनाकालाई दिन अनुरोध गर्छन्।",
  "A कल की मुलाकात का समय दोपहर एक बजे होने की बात तनाका तक पहुँचाने को कहता है।", tags=["phone-message"])
q("jpt-extra-030", "jpt", "Reading", "reading", "説明資料を受け取るために、社員はどちらへ進みますか。", ["受付の右側", "受付の左側", "階段の上", "建物の外"],
  "The materials are on a table to the right of reception. The left-hand table is for returning name badges.",
  "資料は受付の右側の机にあります。左側は名札を返す机です。",
  "सामग्री स्वागत कक्षको दायाँतिरको टेबलमा छ। बायाँतिर नामपाटी फर्काउने ठाउँ हो।",
  "सामग्री रिसेप्शन के दाईं ओर की मेज़ पर है। बाईं ओर नाम के बैज लौटाने की जगह है।",
  passage="会場案内\n説明資料は受付の右側の机で受け取ってください。受付の左側の机は、使用済みの名札を返す場所です。", tags=["direction-notice"])


# JFT-Basic: ordinary life, shopping, services, and explicit daily notices.
kanji("jft-extra-001", "jft", "電池", "でんち", ["でんじ", "てんち", "でんし"], "a battery", "電気を供給する物です。", "ब्याट्री", "बैटरी")
kanji("jft-extra-002", "jft", "出口", "でぐち", ["いりぐち", "まどぐち", "でくち"], "an exit", "外へ出るための場所です。", "बाहिर निस्कने ढोका", "बाहर निकलने का रास्ता")
kanji("jft-extra-003", "jft", "荷物", "にもつ", ["にもの", "かぶつ", "にもち"], "luggage or a package", "運んだり送ったりする物です。", "झोला वा सामान", "सामान या पार्सल")
kanji("jft-extra-004", "jft", "窓口", "まどぐち", ["まとぐち", "まどくち", "まどこう"], "a service counter", "受付などの用事をする場所です。", "सेवा काउन्टर", "सेवा काउंटर")
kanji("jft-extra-005", "jft", "駐車場", "ちゅうしゃじょう", ["ちゅうしゃしょう", "ちゅしゃじょう", "ちゅうしゃば"], "a parking lot", "車を止める場所です。", "गाडी पार्क गर्ने ठाउँ", "गाड़ी खड़ी करने की जगह")
kanji("jft-extra-006", "jft", "洗濯", "せんたく", ["せんだく", "せんたつ", "ぜんたく"], "washing clothes", "衣服などを洗うことです。", "लुगा धुनु", "कपड़े धोना")
kanji("jft-extra-007", "jft", "無料", "むりょう", ["むりょ", "ぶりょう", "むりゅう"], "free of charge", "料金がかからないことです。", "निःशुल्क", "मुफ़्त")
kanji("jft-extra-008", "jft", "両替", "りょうがえ", ["りょうかえ", "りゅうがえ", "りょうたい"], "exchanging money into other denominations or currency", "お金を別の種類のお金に換えることです。", "पैसा अर्को नोट वा मुद्रामा साट्नु", "पैसे दूसरे नोट या मुद्रा में बदलना")

q("jft-extra-009", "jft", "Grammar", "grammar", "駅（　）スーパーまで歩いて五分です。", ["から", "を", "で", "と"],
  "から marks the starting point. The supermarket is five minutes' walk from the station.",
  "「から」は出発する場所を表します。駅からスーパーまで五分です。",
  "から ले सुरु हुने ठाउँ बताउँछ। स्टेशनबाट सुपरमार्केटसम्म पैदल पाँच मिनेट लाग्छ।",
  "から शुरू होने की जगह बताता है। स्टेशन से सुपरमार्केट तक पैदल पाँच मिनट लगते हैं।", tags=["starting-point"])
q("jft-extra-010", "jft", "Grammar", "grammar", "今は電話中ですから、少し（　）ください。", ["待って", "待ちて", "待つて", "待った"],
  "The te-form of 待つ is 待って. 待ってください politely asks someone to wait.",
  "待つのて形は「待って」です。「待ってください」で待つように頼みます。",
  "待つ को て रूप 待って हो। 待ってください ले पर्खन विनम्र अनुरोध गर्छ।",
  "待つ का て रूप 待って है। 待ってください प्रतीक्षा करने का विनम्र अनुरोध है।", tags=["te-form-request"])
q("jft-extra-011", "jft", "Grammar", "grammar", "この店は、駅より（　）です。", ["近い", "近く", "近くて", "近かったり"],
  "Before です, the adjective takes its plain non-past form 近い. The speaker says the shop is nearer than the station.",
  "形容詞の現在形＋ですなので「近いです」が正しい形です。",
  "です अघि विशेषणको साधारण वर्तमान रूप 近い आउँछ। पसल स्टेशनभन्दा नजिक छ।",
  "です से पहले विशेषण का सामान्य वर्तमान रूप 近い आता है। दुकान स्टेशन से अधिक पास है।", tags=["adjective-form"])
q("jft-extra-012", "jft", "Grammar", "grammar", "昨日は日曜日でしたが、私は仕事（　）行きました。", ["に", "を", "で", "が"],
  "仕事に行く means to go to work. に marks the purpose or destination of going.",
  "「仕事に行く」が自然です。「に」は行く目的などを表します。",
  "仕事に行く भनेको काममा जानु हो। に ले जाने उद्देश्य वा गन्तव्य बताउँछ।",
  "仕事に行く का अर्थ काम पर जाना है। に जाने का उद्देश्य या गंतव्य बताता है।", tags=["go-to-work"])
q("jft-extra-013", "jft", "Grammar", "grammar", "まだ昼ご飯を食べて（　）。これから食べます。", ["いません", "いました", "います", "いましたか"],
  "まだ～ていません says an action has not happened yet. The next sentence says the speaker will eat now.",
  "「まだ食べていません」は、食事をまだしていないことを表します。これから食べます。",
  "まだ～ていません ले अझै काम नगरेको जनाउँछ। वक्ताले अब खाना खानेछन्।",
  "まだ～ていません से अभी काम नहीं करने का अर्थ निकलता है। वक्ता अब भोजन करेगा।", tags=["not-yet"])
q("jft-extra-014", "jft", "Grammar", "grammar", "休みの日は、公園へ行ったり、本を読んだり（　）。", ["します", "です", "なります", "あります"],
  "～たり～たりします lists example activities. Here they include going to the park and reading.",
  "「たり、たりします」で、いくつかの行動を例として挙げます。",
  "～たり～たりします ले केही गतिविधिलाई उदाहरणका रूपमा सूची बनाउँछ। यहाँ पार्क जाने र पढ्ने छन्।",
  "～たり～たりします कुछ गतिविधियाँ उदाहरण के रूप में बताता है। यहाँ पार्क जाना और पढ़ना हैं।", tags=["example-activities"])
q("jft-extra-015", "jft", "Vocabulary", "vocabulary", "のどがかわきました。何を飲みたいですか。", ["水", "紙", "石", "靴"],
  "のどがかわく means to be thirsty. 水, water, is the only drink among these choices.",
  "「のどがかわく」は、飲み物が欲しくなることです。この中で飲める物は水です。",
  "のどがかわく भनेको तिर्खा लाग्नु हो। विकल्पमध्ये पिउने वस्तु पानी अर्थात् 水 हो।",
  "のどがかわく का अर्थ प्यास लगना है। विकल्पों में पीने की चीज़ पानी अर्थात 水 है।", tags=["daily-needs"], difficulty=1)
q("jft-extra-016", "jft", "Vocabulary", "vocabulary", "朝、家を出る前に、玄関で（　）をはきます。", ["靴", "帽子", "眼鏡", "手袋"],
  "靴をはく means to put on shoes. A hat takes かぶる, glasses かける, and gloves はめる or する.",
  "玄関では靴をはきます。帽子はかぶり、眼鏡はかけます。",
  "प्रवेशद्वारमा जुत्ता लगाउन 靴をはく भनिन्छ। टोपीसँग かぶる र चस्मासँग かける प्रयोग हुन्छ।",
  "प्रवेशद्वार पर जूते पहनने को 靴をはく कहते हैं। टोपी के साथ かぶる और चश्मे के साथ かける आता है।", tags=["clothing-verbs"])
q("jft-extra-017", "jft", "Workplace", "conversation", "会話を読んで、適切な返事を選んでください。\n店員：袋は必要ですか。\n客：自分の袋を持っています。（　）", ["袋はいりません", "袋を二つください", "袋を買いたいです", "袋はいくらですか"],
  "The customer has their own bag, so 袋はいりません declines another bag.",
  "自分の袋があるので、店の袋は不要だと「袋はいりません」と答えます。",
  "आफ्नो झोला भएकाले अर्को झोला चाहिँदैन भनेर 袋はいりません भन्न उपयुक्त छ।",
  "अपना थैला होने से दूसरा थैला नहीं चाहिए, इसलिए 袋はいりません सही है।", tags=["shopping-response"])
q("jft-extra-018", "jft", "Workplace", "conversation", "会話を読んで、返事を選んでください。\nA：この席、空いていますか。\nB：（　）", ["はい、どうぞ座ってください", "はい、明日は休みです", "いいえ、三百円です", "いいえ、北口です"],
  "A asks whether the seat is available. Inviting A to sit answers this question; a day, price, or exit does not.",
  "席が空いているか聞かれたので、座ってよいと答える文が適切です。",
  "सिट खाली छ कि भनेर सोधिएकाले बस्न निम्तो दिने जवाफ सही हो।",
  "सीट खाली होने के प्रश्न का सही उत्तर बैठने का निमंत्रण है।", tags=["public-space-response"])

q("jft-extra-019", "jft", "Reading", "reading", "この案内によると、図書館が休みなのは何曜日ですか。", ["月曜日", "火曜日", "土曜日", "日曜日"],
  "The library is closed on Mondays. It is open on Saturdays and Sundays until 17:00.",
  "「月曜日は休館」とあります。土曜日と日曜日は午後五時まで開いています。",
  "सूचनामा सोमबार पुस्तकालय बन्द हुने भनिएको छ। शनिबार र आइतबार पाँच बजेसम्म खुल्छ।",
  "सूचना में सोमवार को पुस्तकालय बंद है। शनिवार और रविवार पाँच बजे तक खुला है।",
  passage="図書館の利用時間\n火曜日から金曜日：午前九時〜午後七時\n土曜日・日曜日：午前九時〜午後五時\n月曜日は休館です。", tags=["opening-days"])
q("jft-extra-020", "jft", "Reading", "reading", "荷物を受け取るために、何を使って連絡しますか。", ["不在票の電話番号", "荷物の重さ", "建物の階数", "駅の時刻表"],
  "The delivery notice says to call the phone number on the missed-delivery slip to choose another delivery time.",
  "再配達の希望時刻を、不在票の電話番号に電話して伝えます。",
  "पुनः डेलिभरीको समय मिलाउन अनुपस्थितिको पर्चामा भएको फोन नम्बरमा सम्पर्क गर्नुपर्छ।",
  "दोबारा डिलीवरी का समय तय करने के लिए अनुपस्थिति की पर्ची के फोन नंबर पर कॉल करना है।",
  passage="お留守だったため、荷物を持ち帰りました。もう一度配達する時間を決めるため、この不在票の電話番号へお電話ください。", tags=["delivery-notice"])
q("jft-extra-021", "jft", "Reading", "reading", "この店でパンが安くなるのは何時からですか。", ["午後六時", "午前六時", "午後五時", "午後八時"],
  "Bread is discounted from 18:00. The shop closes at 20:00; this is not the discount's start.",
  "パンが安くなるのは午後六時からです。午後八時は閉店時刻です。",
  "रोटीमा छुट साँझ छ बजेदेखि लाग्छ। आठ बजे पसल बन्द हुन्छ।",
  "ब्रेड पर छूट शाम छह बजे से है। आठ बजे दुकान बंद होती है।",
  passage="今日のお知らせ\n午後六時から、パンは表示価格より二十円安くなります。店は午後八時に閉まります。", tags=["discount-time"])
q("jft-extra-022", "jft", "Reading", "reading", "このアパートで、回収日に箱を置く場所はどこですか。", ["入口の横", "屋上", "自分の部屋", "駐車場の奥"],
  "This apartment's notice says to put empty boxes beside the entrance. It explicitly says to keep them out of the passageway.",
  "箱は入口の横に置きます。通路には置かないでくださいと書いてあります。",
  "यो अपार्टमेन्टको सूचनाअनुसार खाली बक्स प्रवेशद्वारको छेउमा राख्नुपर्छ। बाटोमा राख्नु हुँदैन।",
  "इस अपार्टमेंट की सूचना के अनुसार खाली डिब्बे प्रवेशद्वार के पास रखने हैं। रास्ते में नहीं रखने हैं।",
  passage="箱の回収日のお知らせ\n金曜日の朝、空の箱を入口の横に置いてください。通路には置かないでください。", tags=["local-notice"])
q("jft-extra-023", "jft", "Reading", "reading", "料理教室に参加する人は、何を持っていきますか。", ["エプロン", "鍋", "米", "包丁"],
  "Participants bring an apron. The ingredients and utensils are provided by the class.",
  "持ち物はエプロンです。材料と道具は教室が用意します。",
  "सहभागीले एप्रोन ल्याउनुपर्छ। सामग्री र उपकरण कक्षाले दिन्छ।",
  "भाग लेने वाले एप्रन लाएँगे। सामग्री और उपकरण कक्षा उपलब्ध कराती है।",
  passage="料理教室\n日曜日の午前十時から十二時まで、市民センターで開きます。エプロンを持ってきてください。材料と道具はこちらで用意します。", tags=["class-notice"])
q("jft-extra-024", "jft", "Reading", "reading", "この案内によると、バスは今日どこに止まりますか。", ["郵便局の前", "駅の前", "スーパーの裏", "公園の入口"],
  "Today the bus uses the stop in front of the post office because the road at the station is under construction.",
  "今日は駅前の道路が工事中なので、郵便局の前に止まります。",
  "स्टेशनअगाडिको सडकमा काम भएकाले आज बस हुलाक कार्यालयअगाडि रोकिन्छ।",
  "स्टेशन के सामने सड़क पर काम है, इसलिए आज बस डाकघर के सामने रुकेगी।",
  passage="バス停の変更\n今日は駅前の道路が工事中です。バスは郵便局の前に止まります。明日からは、いつもの駅前のバス停を使います。", tags=["bus-stop-change"])
q("jft-extra-025", "jft", "Reading", "reading", "この掲示では、洗濯機を使えないのはいつですか。", ["水曜日の午前中", "水曜日の午後二時", "木曜日の午前中", "毎日一日中"],
  "Inspection is on Wednesday morning, so the washers cannot be used then. They are available from 13:00.",
  "水曜日の午前中は点検中です。午後一時から使えます。",
  "बुधबार बिहान जाँच भएकाले मेसिन चलाउन मिल्दैन। दिउँसो एक बजेदेखि चलाउन मिल्छ।",
  "बुधवार सुबह जाँच के दौरान मशीन उपयोग नहीं कर सकते। दोपहर एक बजे से कर सकते हैं।",
  passage="洗濯室のお知らせ\n水曜日の午前中は、洗濯機の点検をします。この時間は使用できません。午後一時から使えます。", tags=["laundry-notice"])
q("jft-extra-026", "jft", "Reading", "reading", "このメモによると、山田さんは何を買ってきますか。", ["牛乳とパン", "卵と牛乳", "パンと米", "卵と米"],
  "The message asks for milk and bread, and says there are already eggs in the refrigerator.",
  "買う物は牛乳とパンです。卵は冷蔵庫にあるので買わなくてよいです。",
  "किन्ने सामान दूध र रोटी हुन्। अन्डा फ्रिजमा भएकाले किन्नुपर्दैन।",
  "दूध और ब्रेड खरीदने हैं। अंडे फ़्रिज में हैं, इसलिए खरीदने की ज़रूरत नहीं है।",
  passage="山田さんへ\n帰りに牛乳とパンを買ってきてください。卵は冷蔵庫にありますから、買わなくていいです。", tags=["shopping-memo"])
q("jft-extra-027", "jft", "Reading", "reading", "この案内の集まりは、何時に始まりますか。", ["午後二時", "午後一時半", "午後三時", "午前二時"],
  "The gathering starts at 14:00. 13:30 is the time when doors open, not the starting time.",
  "集まりの開始は午後二時です。午後一時半は開場時刻です。",
  "भेला दिउँसो दुई बजे सुरु हुन्छ। डेढ बजे ढोका खुल्ने समय हो।",
  "बैठक दोपहर दो बजे शुरू होगी। डेढ़ बजे दरवाज़े खुलने का समय है।",
  passage="地域の集まり\n土曜日、市民センターで行います。開場は午後一時半、開始は午後二時です。参加費はかかりません。", tags=["doors-and-start"])
q("jft-extra-028", "jft", "Reading", "reading", "この売り場で、青いかごを使うのはどんなときですか。", ["買いたい物を入れるとき", "買わない物を返すとき", "借りた傘を返すとき", "忘れ物を預けるとき"],
  "The store uses blue baskets for items to buy and white baskets for returning items the customer decides not to buy.",
  "青いかごは買う物を入れるためです。買わない物は白いかごに戻します。",
  "किन्ने सामान नीलो टोकरीमा राखिन्छ। नकिन्ने सामान सेतो टोकरीमा फर्काइन्छ।",
  "खरीदने वाली चीज़ें नीली टोकरी में रखें। न खरीदने वाली चीज़ें सफ़ेद टोकरी में लौटाएँ।",
  passage="お客様へ\n買いたい商品は青いかごに入れてください。買わないことにした商品は、入口の白いかごに戻してください。", tags=["basket-notice"])
q("jft-extra-029", "jft", "Workplace", "conversation", "会話を読んで答えてください。\nA：荷物を明日の朝に受け取りたいのですが。\nB：午前九時から十一時の間に配達します。\n配達する時間はどれですか。", ["午前九時から十一時", "午後九時から十一時", "午前十一時から午後一時", "午後一時から三時"],
  "B says the package will be delivered between nine and eleven in the morning, matching A's request for tomorrow morning.",
  "Bは「午前九時から十一時の間」と答えています。午前の配達です。",
  "B ले बिहान नौदेखि एघार बजेबीच डेलिभरी हुन्छ भनेका छन्।",
  "B ने सुबह नौ से ग्यारह बजे के बीच डिलीवरी बताई है।", tags=["delivery-conversation"])
q("jft-extra-030", "jft", "Workplace", "conversation", "会話を読んで答えてください。\nA：このシャツは少し大きいです。もう一つ小さいサイズはありますか。\nB：はい、こちらです。\nAは何を希望していますか。", ["小さいサイズのシャツ", "大きいサイズのシャツ", "別の色の靴", "長い傘"],
  "The shirt is a little big, so A asks for one size smaller. No color change is requested.",
  "Aはシャツが大きいと言って、もう一つ小さいサイズを希望しています。",
  "सर्ट अलि ठूलो भएकाले A ले एक साइज सानो सर्ट मागेका छन्।",
  "शर्ट कुछ बड़ी होने से A ने एक साइज़ छोटी शर्ट माँगी है।", tags=["clothing-size"])


# SSW food service: language only, using fictional shop-specific notices.
kanji("ssw-food-extra-001", "ssw", "配膳", "はいぜん", ["はいせん", "ばいぜん", "はいさん"], "serving or arranging food", "料理を運んだり、並べたりすることです。", "खाना पुर्‍याउनु वा मिलाएर राख्नु", "भोजन पहुँचाना या सजाना", "food-service")
kanji("ssw-food-extra-002", "ssw", "食器", "しょっき", ["しょくき", "しょっぎ", "しょくぎ"], "tableware", "食事に使う皿や茶碗などです。", "खाने भाँडाकुँडा", "खाने के बर्तन", "food-service")
kanji("ssw-food-extra-003", "ssw", "会計", "かいけい", ["がいけい", "かいげい", "かいきょう"], "payment or the bill in a restaurant context", "店では、代金を計算して支払うことを表します。", "रेस्टुरेन्टमा बिलको हिसाब वा भुक्तानी", "रेस्टोरेंट में बिल का हिसाब या भुगतान", "food-service")
kanji("ssw-food-extra-004", "ssw", "予約", "よやく", ["よよく", "よえき", "ようやく"], "a reservation", "利用する席や時間などを前もって決めることです。", "अग्रिम आरक्षण", "अग्रिम आरक्षण", "food-service")
kanji("ssw-food-extra-005", "ssw", "献立", "こんだて", ["けんりつ", "こんたて", "こんだつ"], "a menu or meal plan", "食事に出す料理の組み合わせです。", "खानाका परिकारको सूची वा योजना", "भोजन के व्यंजनों की सूची या योजना", "food-service")

q("ssw-food-extra-006", "ssw", "Vocabulary", "vocabulary", "客が「ご飯のおかわりをお願いします」と言いました。客は何を希望していますか。", ["ご飯をもう一杯もらうこと", "ご飯の注文を取り消すこと", "席を別の場所に変えること", "先に店を出ること"],
  "おかわり is another serving. The customer asks for another bowl of rice.",
  "「おかわり」は、同じ食べ物や飲み物をもう一度もらうことです。ここではご飯をもう一杯頼んでいます。",
  "おかわり भनेको अर्को पटक थप खाना वा पेय लिनु हो। यहाँ ग्राहकले थप एक कचौरा भात मागेका छन्।",
  "おかわり का अर्थ उसी भोजन या पेय की एक और मात्रा लेना है। यहाँ ग्राहक एक और कटोरा चावल माँग रहा है।", field="food-service", tags=["customer-request"])
q("ssw-food-extra-007", "ssw", "Vocabulary", "vocabulary", "店の「定休日」とは、どんな日ですか。", ["毎週など、決まって休む日", "一番早く開店する日", "新商品だけを売る日", "全部の商品を無料にする日"],
  "定休日 is the regularly scheduled closing day. It does not mean a sale or free-service day.",
  "定休日は、店が定期的に休むと決めている日です。",
  "定休日 भनेको पसलले नियमित रूपमा बन्द हुने तय गरेको दिन हो।",
  "定休日 दुकान के नियमित रूप से बंद रहने का तय दिन है।", field="food-service", tags=["shop-vocabulary"])
q("ssw-food-extra-008", "ssw", "Workplace", "conversation", "会話を読んで、注文を受けた店員の返事を選んでください。\n客：コーヒーを一つお願いします。\n店員：（　）", ["かしこまりました", "お先に失礼します", "ごちそうさまでした", "お久しぶりです"],
  "かしこまりました politely acknowledges a customer's request. The other phrases are for leaving, finishing a meal, or greeting after a long time.",
  "「かしこまりました」は、客の依頼を丁寧に受ける返事です。",
  "かしこまりました ग्राहकको अनुरोध स्वीकार गर्ने विनम्र जवाफ हो।",
  "かしこまりました ग्राहक का अनुरोध स्वीकार करने का विनम्र उत्तर है।", field="food-service", tags=["polite-acknowledgment"])
q("ssw-food-extra-009", "ssw", "Grammar", "grammar", "客にメニューを渡します。「こちらのメニューを（　）ください。」", ["ご覧", "ご覧に", "ご覧する", "ご覧した"],
  "ご覧ください is the polite expression meaning please look. It can be used when handing a customer a menu.",
  "「ご覧ください」は「見てください」の丁寧な言い方です。",
  "ご覧ください भनेको हेर्नुहोस् भन्ने विनम्र अभिव्यक्ति हो। ग्राहकलाई मेनु दिँदा प्रयोग गर्न सकिन्छ।",
  "ご覧ください कृपया देखिए की विनम्र अभिव्यक्ति है। ग्राहक को मेन्यू देते समय उपयोग कर सकते हैं।", field="food-service", tags=["polite-service-language"])
q("ssw-food-extra-010", "ssw", "Grammar", "grammar", "この店では、昼の営業は十一時（　）始まります。", ["に", "を", "へ", "と"],
  "に marks a specific starting time: lunch service starts at eleven.",
  "決まった時刻には「に」を使います。「十一時に始まります」が自然です。",
  "निश्चित समयसँग に प्रयोग हुन्छ। दिउँसोको सेवा एघार बजे सुरु हुन्छ।",
  "निश्चित समय के साथ に आता है। दोपहर की सेवा ग्यारह बजे शुरू होती है।", field="food-service", tags=["specific-time"])

q("ssw-food-extra-011", "ssw", "Reading", "reading", "この注文票で、店内で食べる物はどれですか。", ["カレー二つ", "紅茶一つ", "サンドイッチ一つ", "コーヒー二つ"],
  "The order lists two curries for eating in the shop and one tea for takeaway. No sandwich or coffee is ordered.",
  "カレー二つに「店内」とあります。紅茶一つは持ち帰りです。",
  "दुई करी पसलभित्र खाने भनिएको छ। एक कप चिया बाहिर लैजाने हो।",
  "दो करी दुकान में खाने के लिए हैं। एक चाय साथ ले जाने के लिए है।",
  field="food-service", passage="注文票\nカレー：二つ（店内）\n紅茶：一つ（持ち帰り）\nその他の注文：なし", tags=["restaurant-order"])
q("ssw-food-extra-012", "ssw", "Reading", "reading", "この連絡では、スタッフの打ち合わせはどこで行いますか。", ["休憩室", "入口の外", "客席の中央", "二階の倉庫"],
  "The staff meeting is at 15:00 in the break room. No meeting in the customer seating area is mentioned.",
  "打ち合わせの場所は休憩室です。午後三時は開始時刻です。",
  "कर्मचारीको बैठक विश्राम कोठामा हुन्छ। दिउँसो तीन बजे सुरु हुने समय हो।",
  "कर्मचारियों की बैठक विश्राम कक्ष में है। दोपहर तीन बजे शुरू होने का समय है।",
  field="food-service", passage="スタッフへの連絡\n今日の打ち合わせは、午後三時から休憩室で行います。新しいメニューの説明をします。", tags=["staff-notice"])
q("ssw-food-extra-013", "ssw", "Reading", "reading", "この予約メモでは、予約した人数は何人ですか。", ["四人", "二人", "六人", "八人"],
  "The memo gives four people. 18:00 is the reservation time, not the number of guests.",
  "人数は四人です。午後六時は来店時刻です。",
  "आरक्षण चार जनाको हो। साँझ छ बजे आउने समय हो।",
  "आरक्षण चार लोगों के लिए है। शाम छह बजे आने का समय है।",
  field="food-service", passage="予約メモ\n山本様：金曜日、午後六時\n人数：四人\n席：窓側を希望", tags=["reservation-note"])
q("ssw-food-extra-014", "ssw", "Reading", "reading", "この担当表では、リーさんが担当するテーブルはどれですか。", ["四番から六番", "一番から三番", "七番から九番", "全部のテーブル"],
  "Lee is assigned tables four through six; Tanaka has one through three and Mori seven through nine.",
  "リーさんの担当は四番から六番です。担当者ごとに番号が分かれています。",
  "लीको जिम्मा चारदेखि छ नम्बर टेबल हो। अरू नम्बर फरक कर्मचारीलाई तोकिएका छन्।",
  "ली की ज़िम्मेदारी चार से छह नंबर की मेज़ें हैं। बाकी नंबर दूसरे कर्मचारियों के हैं।",
  field="food-service", passage="今日のテーブル担当\n田中：一番〜三番\nリー：四番〜六番\n森：七番〜九番", tags=["table-assignment"])
q("ssw-food-extra-015", "ssw", "Reading", "reading", "このメニューで、今日のランチの飲み物は何ですか。", ["お茶", "コーヒー", "牛乳", "ジュース"],
  "Today's lunch includes tea. Coffee, milk, and juice are not listed in this menu.",
  "今日のランチの飲み物は、お茶と書いてあります。",
  "आजको दिउँसोको खानासँग चिया दिइने भनिएको छ। अरू पेय सूचीमा छैनन्।",
  "आज के दोपहर के भोजन में चाय दी गई है। बाकी पेय सूची में नहीं हैं।",
  field="food-service", passage="今日のランチ\n鶏肉の料理・ご飯・サラダ\n飲み物：お茶\n価格：七百円", tags=["menu-reading"])
q("ssw-food-extra-016", "ssw", "Reading", "reading", "このメモでは、パンは何時に届く予定ですか。", ["午前十一時", "午前九時", "正午", "午後十一時"],
  "The usual 09:00 delivery is changed to 11:00 today. The message concerns delivery time, not shop opening time.",
  "今日はパンが午前十一時に届きます。いつもの九時から変更になっています。",
  "आज रोटी बिहान एघार बजे आइपुग्नेछ। सामान्य नौ बजेको समय बदलिएको छ।",
  "आज ब्रेड सुबह ग्यारह बजे पहुँचेगी। सामान्य नौ बजे का समय बदल गया है।",
  field="food-service", passage="仕入れのメモ\nいつも午前九時に届くパンは、今日は午前十一時に届く予定です。店の開店時刻は変わりません。", tags=["supply-delivery"])
q("ssw-food-extra-017", "ssw", "Reading", "reading", "この案内では、持ち帰りの商品をどこで受け取りますか。", ["入口の右側のカウンター", "窓側の席", "奥の階段", "入口の左側の棚"],
  "Takeaway orders are collected at the counter to the right of the entrance. Customers give their order number there.",
  "持ち帰りの商品は入口の右側のカウンターで受け取ります。",
  "बाहिर लैजाने अर्डर प्रवेशद्वारको दायाँपट्टिको काउन्टरबाट लिनुपर्छ।",
  "साथ ले जाने वाला ऑर्डर प्रवेशद्वार की दाईं ओर के काउंटर से लेना है।",
  field="food-service", passage="持ち帰りのお客様へ\n商品は入口の右側のカウンターでお渡しします。受け取るときに、注文番号をお伝えください。", tags=["takeaway-counter"])
q("ssw-food-extra-018", "ssw", "Reading", "reading", "この店で、料理を注文できるのは何時までですか。", ["午後八時", "午後八時半", "午後七時半", "午後九時"],
  "The last order is at 20:00. The shop closes at 20:30, so the closing time is later than the order deadline.",
  "料理の注文は午後八時までです。閉店は午後八時半です。",
  "खाना साँझ आठ बजेसम्म अर्डर गर्न सकिन्छ। पसल साढे आठ बजे बन्द हुन्छ।",
  "भोजन रात आठ बजे तक ऑर्डर कर सकते हैं। दुकान साढ़े आठ बजे बंद होती है।",
  field="food-service", passage="営業時間のお知らせ\n閉店は午後八時半です。料理のラストオーダーは午後八時です。", tags=["last-order"])
q("ssw-food-extra-019", "ssw", "Reading", "reading", "この勤務表では、森さんは何時から仕事をしますか。", ["午前九時", "午前十時", "午後一時", "午後三時"],
  "Mori's shift begins at 09:00 and finishes at 13:00. Lee's shift begins at 10:00.",
  "森さんの勤務は午前九時から午後一時までです。開始は午前九時です。",
  "मोरीको काम बिहान नौदेखि दिउँसो एक बजेसम्म हो। सुरु हुने समय नौ बजे हो।",
  "मोरी की ड्यूटी सुबह नौ से दोपहर एक बजे तक है। शुरू होने का समय नौ बजे है।",
  field="food-service", passage="明日の勤務\n森：午前九時〜午後一時\nリー：午前十時〜午後三時\n田中：午後一時〜午後五時", tags=["shift-start"])
q("ssw-food-extra-020", "ssw", "Reading", "reading", "この掲示では、スタッフのロッカーはどこにありますか。", ["二階の更衣室", "一階の客席", "厨房の入口", "店の外の倉庫"],
  "The notice places staff lockers in the second-floor changing room. The first floor contains customer seating.",
  "スタッフのロッカーは二階の更衣室です。一階には客席があります。",
  "कर्मचारीको लकर दोस्रो तलाको लुगा फेर्ने कोठामा छ। पहिलो तलामा ग्राहकका सिट छन्।",
  "कर्मचारियों के लॉकर दूसरी मंज़िल के कपड़े बदलने के कक्ष में हैं। पहली मंज़िल पर ग्राहकों की सीटें हैं।",
  field="food-service", passage="スタッフ用設備\n一階：客席と厨房\n二階：更衣室と休憩室\nスタッフのロッカーは更衣室にあります。", tags=["staff-facilities"])


# SSW agriculture: terms, task labels, and explicitly stated farm messages.
kanji("ssw-agri-extra-001", "ssw", "枝", "えだ", ["はな", "ね", "み"], "a branch", "木や植物の幹などから分かれて伸びる部分です。", "हाँगा", "शाखा", "agriculture")
kanji("ssw-agri-extra-002", "ssw", "種まき", "たねまき", ["なえまき", "たなまき", "たねむき"], "sowing seeds", "種をまくことです。", "बीउ छर्ने काम", "बीज बोना", "agriculture")
kanji("ssw-agri-extra-003", "ssw", "畑", "はたけ", ["はだけ", "たけ", "はっけ"], "a field for growing crops", "野菜などを育てる土地です。", "बाली उमार्ने खेतबारी", "फसल उगाने का खेत", "agriculture")
kanji("ssw-agri-extra-004", "ssw", "草", "くさ", ["はな", "たね", "くき"], "grass or a herbaceous plant", "地面に生える草を表します。", "घाँस वा झार", "घास या जड़ी वाला पौधा", "agriculture")
kanji("ssw-agri-extra-005", "ssw", "出荷", "しゅっか", ["しゅつか", "しゅっが", "しゅっけ"], "shipping goods out", "商品などを送り出すことです。", "सामान पठाउने काम", "सामान भेजना", "agriculture")

q("ssw-agri-extra-006", "ssw", "Vocabulary", "vocabulary", "「日陰」は、どんな場所を表しますか。", ["日光が直接当たらない場所", "水の中にある場所", "建物の一番高い場所", "道路の真ん中"],
  "日陰 means a shaded place where direct sunlight does not reach. It is a location word, not a crop-specific instruction.",
  "日陰は、日光が直接当たらない場所です。",
  "日陰 भनेको सीधै घाम नलाग्ने छायाँ भएको ठाउँ हो।",
  "日陰 सीधे धूप न पड़ने वाली छाया की जगह है।", field="agriculture", tags=["location-vocabulary"])
q("ssw-agri-extra-007", "ssw", "Vocabulary", "vocabulary", "「水やり」という言葉の意味はどれですか。", ["植物に水を与えること", "植物の名前を書くこと", "空の箱を数えること", "作業着をたたむこと"],
  "水やり means watering plants. This question asks the word's meaning, not when or how much to water.",
  "水やりは、植物に水を与えることを表す言葉です。",
  "水やり भनेको बिरुवालाई पानी दिने काम हो। प्रश्न शब्दको अर्थबारे हो।",
  "水やり पौधों को पानी देने का काम है। प्रश्न शब्द के अर्थ के बारे में है।", field="agriculture", tags=["task-vocabulary"])
q("ssw-agri-extra-008", "ssw", "Vocabulary", "vocabulary", "「長靴」は、どんな物ですか。", ["足首より上まで覆う靴", "首に巻く布", "手につける袋", "頭にかぶる帽子"],
  "長靴 means boots extending above the ankle. The other choices describe a scarf, gloves, and a hat.",
  "長靴は、足首より上まで覆う靴です。",
  "長靴 भनेको खुट्टाको गोलीगाँठोभन्दा माथिसम्म आउने बुट हो।",
  "長靴 टखने से ऊपर तक ढकने वाले बूट हैं।", field="agriculture", tags=["equipment-vocabulary"])
q("ssw-agri-extra-009", "ssw", "Grammar", "grammar", "この農園の今日の作業は、午前九時（　）午後三時までです。", ["から", "へ", "を", "と"],
  "から marks the beginning of a time interval; まで marks its end. Today's work is from 09:00 to 15:00.",
  "「から」は開始時刻、「まで」は終了時刻を表します。",
  "から सुरु हुने समय र まで सकिने समय हो। आज काम नौदेखि तीन बजेसम्म छ।",
  "から आरंभ और まで समाप्ति का समय बताता है। आज काम नौ से तीन बजे तक है।", field="agriculture", tags=["time-interval"])
q("ssw-agri-extra-010", "ssw", "Workplace", "conversation", "会話を読んで答えてください。\nA：作業用の箱はどこですか。\nB：倉庫の隣にあります。\n箱はどこにありますか。", ["倉庫のすぐ横", "倉庫から遠い場所", "倉庫の屋根の上", "駅の前"],
  "隣 means next to, so the boxes are immediately beside the storehouse. It does not mean on top of it.",
  "「隣」は、すぐ横にあることです。箱は倉庫のすぐ横にあります。",
  "隣 भनेको छेउमा हो। बक्स गोदामको ठीक छेउमा छन्।",
  "隣 का अर्थ बगल में है। डिब्बे गोदाम के ठीक बगल में हैं।", field="agriculture", tags=["adjacent-location"])

q("ssw-agri-extra-011", "ssw", "Reading", "reading", "この農園のメモでは、空の大きい箱はどこに置きますか。", ["倉庫の入口", "事務所の前", "休憩室の中", "畑の中央"],
  "The farm's memo assigns large empty boxes to the storehouse entrance and small ones to the front of the office.",
  "大きい箱は倉庫の入口です。事務所の前は小さい箱の置き場所です。",
  "ठूला खाली बक्स गोदामको प्रवेशद्वारमा राखिन्छ। साना बक्स कार्यालयअगाडि राखिन्छन्।",
  "बड़े खाली डिब्बे गोदाम के प्रवेशद्वार पर रखें। छोटे डिब्बे कार्यालय के सामने रखें।",
  field="agriculture", passage="空の箱の置き場所\n大きい箱：倉庫の入口\n小さい箱：事務所の前\n今日はこの場所に分けて置いてください。", tags=["box-location"])
q("ssw-agri-extra-012", "ssw", "Reading", "reading", "この出荷メモで、明日送る箱は何箱ですか。", ["二十箱", "十箱", "十五箱", "三十箱"],
  "Twenty boxes will be shipped tomorrow. Ten boxes are to remain in the storehouse.",
  "明日送るのは二十箱です。十箱は倉庫に残します。",
  "भोलि बीस बक्स पठाइन्छन्। दस बक्स गोदाममा राखिन्छन्।",
  "कल बीस डिब्बे भेजने हैं। दस डिब्बे गोदाम में रखने हैं।",
  field="agriculture", passage="出荷メモ\n明日は二十箱を送ります。残りの十箱は倉庫に置いておきます。出荷の担当は田中さんです。", tags=["shipment-quantity"])
q("ssw-agri-extra-013", "ssw", "Reading", "reading", "この連絡では、朝の打ち合わせは何時からですか。", ["午前八時四十五分", "午前八時半", "午前九時", "午後八時四十五分"],
  "The morning meeting begins at 08:45. Field work begins at 09:00 after the meeting.",
  "打ち合わせは午前八時四十五分からです。九時は畑の作業の開始時刻です。",
  "बिहानको बैठक आठ बजेर पैंतालीस मिनेटमा सुरु हुन्छ। नौ बजे खेतको काम सुरु हुन्छ।",
  "सुबह की बैठक आठ बजकर पैंतालीस मिनट पर शुरू है। नौ बजे खेत का काम शुरू है।",
  field="agriculture", passage="明日の予定\n午前八時四十五分から事務所で打ち合わせをします。畑の作業は午前九時から始めます。", tags=["morning-schedule"])
q("ssw-agri-extra-014", "ssw", "Reading", "reading", "この在庫表によると、トマトの種は何袋ありますか。", ["六袋", "四袋", "八袋", "十袋"],
  "The inventory lists six bags of tomato seeds, four of carrot seeds, and eight of bean seeds.",
  "トマトの種は六袋です。ニンジンは四袋、豆は八袋です。",
  "टमाटरको बीउ छ थैली छ। गाजर चार र सिमी आठ थैली छ।",
  "टमाटर के बीज छह थैलियाँ हैं। गाजर की चार और सेम की आठ हैं।",
  field="agriculture", passage="種の在庫表\nトマト：六袋\nニンジン：四袋\n豆：八袋", tags=["seed-inventory"])
q("ssw-agri-extra-015", "ssw", "Reading", "reading", "この作業表では、リーさんはどの場所で仕事をしますか。", ["北の畑", "南の畑", "倉庫", "事務所"],
  "Lee is assigned to the northern field. Mori works in the southern field, and Tanaka in the storehouse.",
  "リーさんの担当場所は北の畑です。南の畑は森さんの担当です。",
  "लीको काम उत्तरपट्टिको खेतमा हो। दक्षिणपट्टिको खेत मोरीको जिम्मा हो।",
  "ली का काम उत्तर के खेत में है। दक्षिण का खेत मोरी के ज़िम्मे है।",
  field="agriculture", passage="今日の担当場所\nリー：北の畑\n森：南の畑\n田中：倉庫", tags=["work-location"])
q("ssw-agri-extra-016", "ssw", "Reading", "reading", "この農園のメモで、豆を入れるかごは何色ですか。", ["緑", "黄色", "赤", "青"],
  "In this farm's fictional sorting memo, beans go into green baskets and carrots into yellow ones.",
  "この農園のメモでは、豆は緑のかごに入れます。ニンジンは黄色です。",
  "यस फार्मको मेमोअनुसार सिमी हरियो टोकरीमा र गाजर पहेँलो टोकरीमा राखिन्छ।",
  "इस खेत के नोट में सेम हरी टोकरी और गाजर पीली टोकरी में रखनी है।",
  field="agriculture", passage="今日のかごの使い分け\n豆は緑のかごに入れてください。ニンジンは黄色のかごに入れてください。", tags=["color-labels"])
q("ssw-agri-extra-017", "ssw", "Reading", "reading", "この連絡では、道具の数を確認するのはいつですか。", ["午後の作業が終わった後", "朝の作業が始まる前", "昼食を食べている間", "翌週の月曜日"],
  "The notice asks workers to count tools after the afternoon work ends. It does not specify a count before starting work.",
  "午後の作業が終わった後に、道具の数を確認します。",
  "दिउँसोको काम सकिएपछि उपकरणको सङ्ख्या जाँच गर्नुपर्छ।",
  "दोपहर का काम समाप्त होने के बाद उपकरणों की संख्या देखनी है।",
  field="agriculture", passage="担当者からの連絡\n午後の作業が終わった後で、道具の数を確認してください。数を書いた紙は、事務所の机に置いてください。", tags=["task-sequence"])
q("ssw-agri-extra-018", "ssw", "Reading", "reading", "この農園の表示では、小さい野菜はどの箱に入れますか。", ["赤い箱", "白い箱", "青い箱", "黒い箱"],
  "This farm's label assigns small vegetables to the red box and large vegetables to the white box.",
  "この表示では、小さい野菜は赤い箱です。大きい野菜は白い箱です。",
  "यस लेबलमा साना तरकारी रातो बक्स र ठूला तरकारी सेतो बक्समा राख्ने भनिएको छ।",
  "इस लेबल में छोटी सब्जियाँ लाल डिब्बे और बड़ी सब्जियाँ सफ़ेद डिब्बे में रखनी हैं।",
  field="agriculture", passage="今日の仕分け用ラベル\n大きい野菜：白い箱\n小さい野菜：赤い箱\n箱の色を確認してください。", tags=["size-labels"])
q("ssw-agri-extra-019", "ssw", "Reading", "reading", "この予定表で、作業着が配られるのは何曜日ですか。", ["木曜日", "月曜日", "火曜日", "金曜日"],
  "Work clothes are distributed on Thursday. Monday is orientation and Friday is the team meeting.",
  "作業着の配布は木曜日です。月曜日は説明会、金曜日は打ち合わせです。",
  "कामका कपडा बिहीबार दिइन्छन्। सोमबार परिचय कार्यक्रम र शुक्रबार बैठक हुन्छ।",
  "काम के कपड़े गुरुवार को बाँटे जाएँगे। सोमवार परिचय सत्र और शुक्रवार बैठक है।",
  field="agriculture", passage="今週の予定\n月曜日：新しいスタッフへの説明会\n木曜日：作業着の配布\n金曜日：全員の打ち合わせ", tags=["weekly-schedule"])
q("ssw-agri-extra-020", "ssw", "Reading", "reading", "このメモで、数を書いた紙は誰に渡しますか。", ["田中さん", "森さん", "リーさん", "山本さん"],
  "The memo asks for the count sheet to be given to Tanaka. Mori handles the empty boxes, a separate task.",
  "数を書いた紙は田中さんに渡します。空の箱の担当は森さんです。",
  "सङ्ख्या लेखिएको कागज तनाकालाई दिनुपर्छ। खाली बक्स मोरीको जिम्मा हो।",
  "गिनती का कागज़ तनाका को देना है। खाली डिब्बे मोरी के ज़िम्मे हैं।",
  field="agriculture", passage="午後のメモ\n箱の数を書いた紙は田中さんに渡してください。空の箱は森さんが集めます。", tags=["handover-note"])


def write_questions():
    assert len(QUESTIONS) == 100
    assert Counter(x["exam"] for x in QUESTIONS) == {"jpt": 30, "jft": 30, "ssw": 40}
    assert Counter(x["fieldId"] for x in QUESTIONS if x["exam"] == "ssw") == {
        "food-service": 20, "agriculture": 20}
    assert len({x["id"] for x in QUESTIONS}) == 100
    assert len({(x["prompt"], x["passage"]) for x in QUESTIONS}) == 100
    starter = json.loads((ROOT / "assets/content/starter.json").read_text(encoding="utf-8"))["questions"]
    original_ids = {x["id"] for x in starter}
    original_prompts = {(x["prompt"], x["passage"]) for x in starter}
    for item in QUESTIONS:
        assert item["id"] not in original_ids, item["id"]
        assert (item["prompt"], item["passage"]) not in original_prompts, item["id"]
        assert item["correctAnswers"][0] in {o["id"] for o in item["options"]}
        for key in ("translations", "explanations"):
            assert set(item[key]) == {"en", "ja", "ne", "hi"}, item["id"]
            assert all(item[key].values()), item["id"]
    target = ROOT / "assets/content/expanded-workplace.json"
    target.write_text(json.dumps({
        "authoring": {
            "title": "Michi · 100 additional original daily-life and workplace questions",
            "questionCount": len(QUESTIONS), "createdAt": "2026-10-13T00:00:00Z",
            "reviewStatus": "starter-reviewed", "academicReviewRequired": True,
            "reviewNote": "Self-reviewed original pilot practice; independent educator review is still required. Not official examination questions or occupational skills certification material.",
        },
        "questions": QUESTIONS,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("Wrote 100 original items: JPT 30, JFT 30, food-service 20, agriculture 20.")


if __name__ == "__main__":
    write_questions()
