"""Convert UTF-8 authoring CSV to canonical JSON without publishing it.

Usage: python tools/content_csv.py INPUT.csv OUTPUT.json
Complex items (ordering/matching/media) should generally be authored in JSON.
Python's CSV reader handles quoted commas, escaped quotes, and multiline passages.
"""
import csv
import json
import sys
from pathlib import Path


def convert(input_path, output_path):
    questions=[]
    with Path(input_path).open(encoding="utf-8-sig",newline="") as source:
        rows=csv.DictReader(source,strict=True)
        needed={"id","exam","category","type","prompt","correctAnswers","explanation_en","copyrightStatus","reviewStatus","isPublished"}
        missing=needed-set(rows.fieldnames or [])
        if missing:
            raise ValueError("Missing columns: "+", ".join(sorted(missing)))
        for number,row in enumerate(rows,start=2):
            if None in row:
                raise ValueError(f"Row {number}: extra CSV fields")
            text=lambda key,default="": row.get(key,default) or default
            options=[{"id":letter,"text":text("option_"+letter)} for letter in "abcdefghijkl" if text("option_"+letter)]
            boolean=text("isPublished").casefold()
            if boolean not in {"true","false"}:
                raise ValueError(f"Row {number}: isPublished must be true or false")
            questions.append({
                "id":text("id"),"exam":text("exam"),"level":text("level"),"fieldId":text("fieldId"),
                "category":text("category"),"type":text("type"),"prompt":text("prompt"),
                "furigana":text("furigana"),"passage":text("passage"),
                "options":options,"correctAnswers":[x.strip() for x in text("correctAnswers").split(";") if x.strip()],
                "translations":{lang:text("translation_"+lang) for lang in ["en","ja","ne","hi"] if text("translation_"+lang)},
                "explanations":{lang:text("explanation_"+lang) for lang in ["en","ja","ne","hi"] if text("explanation_"+lang)},
                "audioAsset":text("audioAsset") or None,"imageAsset":text("imageAsset") or None,
                "tags":[x.strip() for x in text("tags").split(";") if x.strip()],
                "sourceType":text("sourceType","original"),"sourceReference":text("sourceReference"),
                "copyrightStatus":text("copyrightStatus"),"reviewStatus":text("reviewStatus"),
                "isPublished":boolean=="true","version":int(text("version","1")),
                "difficulty":int(text("difficulty","1")),"estimatedTime":int(text("estimatedTime","45")),
                "searchTerms":[text("prompt"),text("explanation_en"),*text("tags").split(";")],
            })
    Path(output_path).parent.mkdir(parents=True,exist_ok=True)
    Path(output_path).write_text(json.dumps({"questions":questions},ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    print(f"Converted {len(questions)} rows. Review state is preserved; run the content validator before packaging.")


if __name__=="__main__":
    if len(sys.argv)!=3:
        raise SystemExit("Usage: python tools/content_csv.py INPUT.csv OUTPUT.json")
    try:
        convert(*sys.argv[1:])
    except (ValueError,csv.Error,OSError) as error:
        raise SystemExit(str(error))
