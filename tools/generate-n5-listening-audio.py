"""Synthesize and decode-check the local Michi N5 listening bank.

Usage: python tools/generate-n5-listening-audio.py --packages PATH --report PATH
The external packages folder needs pyopenjtalk-plus, numpy, lameenc and miniaudio.
No account, network TTS, exam recordings, or app assets are involved.
"""

from __future__ import annotations

import argparse
import hashlib
from importlib.metadata import version
import json
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content" / "jlpt" / "n5"
RATE = 24_000
BITRATE_KBPS = 48
SPEED = 0.88
MIN_DURATION = 0.5


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def write_json(path: Path, value: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--packages", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    sys.path.insert(0, str(args.packages.resolve()))

    import miniaudio
    import numpy as np

    if not args.verify_only:
        import lameenc
        import pyopenjtalk

    listening_path = CONTENT / "listening.json"
    items = json.loads(listening_path.read_text(encoding="utf-8-sig"))
    paths = set()
    script_hashes = set()
    for index, item in enumerate(items, 1):
        ident = f"jlpt-n5-listening-{index:03d}"
        if item["id"] != ident or item["level"] != "N5" or item["source"] != "original":
            raise ValueError(f"Unexpected listening entry at index {index}")
        relative = f"audio/{ident}.mp3"
        if item["audioPath"] != relative:
            raise ValueError(f"Unexpected output path for {ident}: {item['audioPath']}")
        script = item.get("ttsText") or item["japaneseText"]
        if not isinstance(script, str) or not script.strip() or not re.search(r"[。！？]$", script):
            raise ValueError(f"Missing or incomplete Japanese script for {ident}")
        script_hash = sha256(script.encode("utf-8"))
        if script_hash in script_hashes:
            raise ValueError(f"Duplicate listening script: {ident}")
        paths.add(relative)
        script_hashes.add(script_hash)

    audio_dir = CONTENT / "audio"
    audio_dir.mkdir(parents=True, exist_ok=True)
    extras = sorted(file.name for file in audio_dir.glob("*.mp3") if f"audio/{file.name}" not in paths)
    if extras:
        raise ValueError(f"Audio directory contains unexpected MP3 files: {extras}")

    receipts = []
    failures = []
    audio_hashes = set()
    for item in items:
        ident = item["id"]
        script = item.get("ttsText") or item["japaneseText"]
        destination = CONTENT / item["audioPath"]
        try:
            source_pcm_bytes = item.get("uncompressedPcmBytes")
            source_rate = item.get("uncompressedPcmSampleRateHz")
            if not args.verify_only:
                waveform, source_rate = pyopenjtalk.tts(script, speed=SPEED)
                waveform = waveform.astype(np.float64)
                peak = float(np.max(np.abs(waveform)))
                if not np.isfinite(peak) or peak == 0 or len(waveform) < source_rate * MIN_DURATION:
                    raise ValueError("TTS generated silence, invalid samples, or an incomplete waveform")
                pcm = np.clip(waveform * (28_000 / peak), -32_768, 32_767).astype("<i2")
                source_pcm_bytes = pcm.nbytes
                encoder = lameenc.Encoder()
                encoder.set_bit_rate(BITRATE_KBPS)
                encoder.set_in_sample_rate(source_rate)
                encoder.set_out_sample_rate(RATE)
                encoder.set_channels(1)
                encoder.set_quality(2)
                encoder.silence()
                mp3 = encoder.encode(pcm.tobytes()) + encoder.flush()
                temporary = destination.with_suffix(".mp3.tmp")
                temporary.write_bytes(mp3)
                temporary.replace(destination)

            info = miniaudio.mp3_get_file_info(str(destination))
            decoded = miniaudio.decode_file(
                str(destination), output_format=miniaudio.SampleFormat.SIGNED16,
                nchannels=1, sample_rate=RATE,
            )
            duration = len(decoded.samples) / RATE
            samples = np.asarray(decoded.samples, dtype=np.float64)
            rms = float(np.sqrt(np.mean(np.square(samples)))) if samples.size else 0
            if info.nchannels != 1 or info.sample_rate != RATE:
                raise ValueError(f"Unexpected MP3 encoding: {info.nchannels} channels, {info.sample_rate} Hz")
            if not np.isfinite(rms) or duration < MIN_DURATION or rms < 250:
                raise ValueError(f"Undecodable, short, or silent MP3: {duration:.3f} seconds")
            if not isinstance(source_pcm_bytes, int) or source_pcm_bytes <= 0 or not source_rate:
                raise ValueError("Missing source PCM metrics")
            if abs(duration - source_pcm_bytes / (2 * source_rate)) > 0.18:
                raise ValueError("Decoded duration differs from the synthesized PCM duration")
            encoded = destination.read_bytes()
            audio_hash = sha256(encoded)
            if audio_hash in audio_hashes:
                raise ValueError("MP3 duplicates another question's rendered audio")
            audio_hashes.add(audio_hash)
            script_hash = sha256(script.encode("utf-8"))
            metrics = {
                "audioStatus": "ready",
                "audioDurationSeconds": round(duration, 3),
                "audioBytes": len(encoded),
                "audioSha256": audio_hash,
                "audioScriptSha256": script_hash,
                "uncompressedPcmBytes": int(source_pcm_bytes),
                "uncompressedPcmSampleRateHz": int(source_rate),
            }
            if args.verify_only:
                for key, expected in metrics.items():
                    if item.get(key) != expected:
                        raise ValueError(f"Stored {key} differs from verification")
            else:
                item.update(metrics)
            receipts.append({
                "id": ident, "audioPath": item["audioPath"], **metrics,
                "channels": info.nchannels, "sampleRateHz": info.sample_rate,
                "decodedRms": round(rms, 1),
            })
        except (OSError, ValueError, miniaudio.DecodeError) as error:
            failures.append({"id": ident, "error": str(error)})
            if not args.verify_only:
                item["audioStatus"] = "pending"

    if not args.verify_only:
        write_json(listening_path, items)

    report = {
        "mode": "verify" if args.verify_only else "synthesize-and-verify",
        "synthesizer": f"pyopenjtalk-plus {version('pyopenjtalk-plus')}, Open JTalk Mei (normal)",
        "encoder": f"lameenc {version('lameenc')}",
        "decoder": f"miniaudio {version('miniaudio')}",
        "sampleRateHz": RATE,
        "channels": 1,
        "bitrateKbps": BITRATE_KBPS,
        "speechSpeed": SPEED,
        "uncompressedPcmBytes": sum(row["uncompressedPcmBytes"] for row in receipts),
        "uncompressedPcmRatesHz": sorted({row["uncompressedPcmSampleRateHz"] for row in receipts}),
        "compressedMp3Bytes": sum(row["audioBytes"] for row in receipts),
        "totalDecodedDurationSeconds": round(sum(row["audioDurationSeconds"] for row in receipts), 3),
        "generatedQuestions": len(items),
        "audioFilesVerified": len(receipts),
        "failures": failures,
        "files": receipts,
    }
    write_json(args.report, report)
    print(json.dumps({key: value for key, value in report.items() if key != "files"}))
    if failures:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
