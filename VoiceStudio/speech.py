"""Offline narration. Only the three fixed, locally generated guide voices are used."""
import io
import os
from pathlib import Path
import wave

os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1", TOKENIZERS_PARALLELISM="false",
                  HF_HUB_DISABLE_TELEMETRY="1")
import mlx.core as mx
from mlx_audio.tts.utils import load_model
import numpy as np

ROOT = Path(__file__).resolve().parent
PREVIEW = "先让肩膀慢慢地放松，双手自然地放在腿上。接下来，我们一起感受呼吸的节奏。"
DIRECTION = "温暖柔和，叙述平实自然，语速正常，音调起伏很小。"
# cadence.npz holds the first sentence from each of the three actual previews.
LEAD = PREVIEW.split("。", 1)[0] + "。"
VOICES = (("serena", LEAD), ("vivian", LEAD), ("aiden", LEAD))
MODEL = None


def model():
    global MODEL
    if MODEL is not None:
        return MODEL
    m = load_model(str(ROOT / "model"))
    # The pinned mlx-audio CustomVoice interface has no public option for an
    # acoustic prefix. Extend only this model instance, leaving the package alone.
    guides = {}
    with np.load(ROOT / "cadence.npz", allow_pickle=False) as data:
        for name, line in VOICES:
            codes = mx.array(data[name].astype(np.int32))
            embeds = m._codec_embeds_for_tokens([codes[:, i, :] for i in range(codes.shape[1])])
            mx.eval(embeds)
            guides[name] = (line, embeds)
    original_inputs = m._prepare_generation_inputs
    original_decode = m._decode_generated_codes

    def guided_inputs(text, language, speaker, instruct, **kwargs):
        line, guide = guides[speaker]
        x, trailing, pad = original_inputs(line + text, language=language, speaker=speaker, instruct=instruct)
        # Continue in the same voice. Only the new codes reach the decoder.
        return mx.concatenate([x, guide + pad], axis=1), trailing, pad

    def decode_turn(codes):
        # Resetting the decoder every 15 codes caused audible changes every 1.2s.
        # Inputs are limited to one short turn, so keep all its acoustic context.
        return original_decode(codes, decode_chunk=max(1, len(codes)))

    m._prepare_generation_inputs = guided_inputs
    m._decode_generated_codes = decode_turn
    MODEL = m
    return MODEL


def batch(lines, seed=42):
    m = model()
    mx.random.seed(seed)
    limit = min(440, round(32 + max(len(text) for _, text in lines) * 5.85))
    results = m.batch_generate(
        texts=[text for _, text in lines],
        voices=[VOICES[slot][0] for slot, _ in lines],
        instructs=[DIRECTION] * len(lines),
        lang_code="chinese", temperature=.73, top_p=.94, top_k=35,
        repetition_penalty=1.07, max_tokens=limit,
    )
    for item in results:
        if item.token_count >= limit or item.sample_rate != 24000:
            continue  # A turn stopped at its token budget can end mid-word.
        a = prepare(item.audio)
        if a is not None:
            yield item.sequence_idx, a


def prepare(audio):
    a = np.array(audio, dtype=np.float32).reshape(-1)
    voice = np.flatnonzero(np.abs(a) > .007)
    if not np.isfinite(a).all() or not len(voice) or voice[-1] - voice[0] < 3000:
        return None
    a = a[max(0, voice[0]-2200):voice[-1]+4900].copy()
    # One gain per turn, referenced to speech instead of the length of its pauses.
    frames = a[:len(a)//480*480].reshape(-1,480)
    level = np.sqrt((frames**2).mean(axis=1))
    gain = min(.82 / np.max(np.abs(a)), .15 / max(.001, np.percentile(level, 92)))
    a *= gain
    # Remove a quiet prefix click followed by silence. Bound only long silent
    # gaps within the line, never time-stretch speech or change pitch.
    rms = level * gain
    gaps = np.flatnonzero(np.diff(np.r_[0, (rms < .008).astype(int), 0])).reshape(-1, 2)
    for start, stop in reversed(gaps):
        if start <= 3 and stop - start > 12 and np.max(np.abs(a[:stop*480])) < .055:
            a = a[(stop-5)*480:]
        elif stop - start > 45:
            left, right = (start+19)*480, (stop-19)*480
            a[left-240:left] *= np.linspace(1,0,240)
            a[right:right+240] *= np.linspace(0,1,240)
            a = np.concatenate((a[:left], a[right:]))
    a[:300] *= np.linspace(0,1,300)
    a[-400:] *= np.linspace(1,0,400)
    return a


def usable(slot, text, a):
    seconds = len(a) / 24000
    count = sum(c.isalnum() for c in text)
    if not min(1., count*.10) <= seconds < max(4.5, len(text)*.55+1):
        return False
    if count >= 10 and seconds < count * .16:
        return False
    # Detect prolonged pitch excursions on voiced frames. Leave short tonal
    # inflections, breaths and unvoiced consonants untouched. Never shift pitch.
    x = np.lib.stride_tricks.sliding_window_view(a, 1200)[::480].reshape(-1,400,3).mean(2)
    x = x[np.mean(x*x, axis=1) > .045**2]
    if len(x) < 5:
        return count <= 2
    x -= x.mean(axis=1, keepdims=True)
    ac = np.fft.irfft(np.abs(np.fft.rfft(x, n=1024))**2)[:, :124]
    energy = np.cumsum(x*x, axis=1)
    left = energy[:, ::-1][:, :124]
    right = energy[:, -1:] - np.pad(energy[:, :123], ((0,0),(1,0)))
    ac /= np.sqrt(1e-9 + left * right)
    peaks = (ac[:, 17:-1] > ac[:, 16:-2]) & (ac[:, 17:-1] > ac[:, 18:])
    lag = (peaks * ac[:, 17:-1] * (1 - np.arange(17,123)/650)).argmax(1) + 17
    strength = ac[np.arange(len(lag)), lag]
    hz = 8000 / lag[strength > .62]
    if len(hz) < len(x)*.55 or (len(x) >= 24 and np.median(strength) < .86):
        return False
    lo, hi, ceiling = (98, 155, 205) if slot == 2 else (155, 245, 315)
    return lo <= np.median(hz) <= hi and np.percentile(hz, 90) < ceiling


def encode(samples):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setparams((1, 2, 24000, 0, "NONE", ""))
        w.writeframes((np.clip(samples, -1, 1)*32766).astype("<i2").tobytes())
    return buf.getvalue()

