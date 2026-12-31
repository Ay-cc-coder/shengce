from __future__ import annotations

import logging
import threading
from pathlib import Path
from typing import Any

from .config import Settings
from .sensevoice import _decode_chunks, _download, _segments_from_tokens
from .transcribe import TranscriptSegment, Transcription

logger = logging.getLogger(__name__)

MODEL_BASE = (
    "https://huggingface.co/csukuangfj2/"
    "sherpa-onnx-qwen3-asr-0.6B-int8-2026-03-25/resolve/main"
)
MODEL_FILES = {
    "conv_frontend.onnx": 30_000_000,
    "encoder.int8.onnx": 100_000_000,
    "decoder.int8.onnx": 500_000_000,
}
TOKENIZER_FILES = {
    "merges.txt": 1_000_000,
    "vocab.json": 2_000_000,
    "tokenizer_config.json": 5_000,
}

_recognizer: Any = None
_recognizer_key: tuple[str, int] | None = None
_model_lock = threading.Lock()


def _ensure_file(url: str, target: Path, minimum_size: int) -> None:
    if target.exists() and target.stat().st_size >= minimum_size:
        return
    _download(url, target)


def _ensure_model(settings: Settings) -> Path:
    directory = settings.data_dir / "models" / "qwen3-asr-0.6b"
    for name, minimum_size in MODEL_FILES.items():
        _ensure_file(f"{MODEL_BASE}/{name}", directory / name, minimum_size)
    tokenizer = directory / "tokenizer"
    for name, minimum_size in TOKENIZER_FILES.items():
        _ensure_file(f"{MODEL_BASE}/tokenizer/{name}", tokenizer / name, minimum_size)
    return directory


def _recognizer_for(settings: Settings):
    global _recognizer, _recognizer_key
    directory = _ensure_model(settings)
    threads = max(1, settings.whisper_cpu_threads)
    key = (str(directory), threads)
    with _model_lock:
        if _recognizer is not None and _recognizer_key == key:
            return _recognizer
        import sherpa_onnx

        logger.info("loading Qwen3-ASR model %s (cpu, %s threads)", directory, threads)
        _recognizer = sherpa_onnx.OfflineRecognizer.from_qwen3_asr(
            conv_frontend=str(directory / "conv_frontend.onnx"),
            encoder=str(directory / "encoder.int8.onnx"),
            decoder=str(directory / "decoder.int8.onnx"),
            tokenizer=str(directory / "tokenizer"),
            num_threads=threads,
            debug=False,
        )
        _recognizer_key = key
        return _recognizer


def reset_model() -> None:
    global _recognizer, _recognizer_key
    with _model_lock:
        _recognizer = None
        _recognizer_key = None


def transcribe_qwen3(path: Path, settings: Settings) -> Transcription:
    recognizer = _recognizer_for(settings)
    segments: list[TranscriptSegment] = []
    texts: list[str] = []
    for samples, offset in _decode_chunks(path):
        stream = recognizer.create_stream()
        stream.accept_waveform(16000, samples)
        recognizer.decode_stream(stream)
        result = stream.result
        text = str(getattr(result, "text", "") or "").strip()
        chunk_duration = samples.size / 16000.0
        for segment in _segments_from_tokens(result, chunk_duration, text):
            segments.append(
                TranscriptSegment(
                    start=round(segment.start + offset, 2),
                    end=round(segment.end + offset, 2),
                    text=segment.text,
                )
            )
        if text:
            texts.append(text)
    full_text = " ".join(texts).strip()
    if not segments and full_text:
        segments = [TranscriptSegment(start=0.0, end=0.0, text=full_text)]
    return Transcription(
        segments=segments,
        language="zh",
        model="qwen3-asr-0.6b",
        source="qwen3",
        text=full_text or " ".join(segment.text for segment in segments),
    )
