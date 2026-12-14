#!/usr/bin/env python3
"""Generate verified Russian baritone voiceover (RUAccent + TeraTTS ru_m5) + ducked ambient bed + manifest.json."""

from __future__ import annotations

import json
import re
import subprocess
import sys
import wave
from pathlib import Path
from typing import List

import numpy as np

PROMO_DIR = Path(__file__).resolve().parent
AUDIO_DIR = PROMO_DIR / "audio"
AUDIO_DIR.mkdir(parents=True, exist_ok=True)

WORKSPACE = Path("/storage/emulated/0/AntigravityWorkspace")
AUDIOBOOK_ROOT = WORKSPACE / "ideal-society-audiobook"
TERATTS_DIR = WORKSPACE / "models/teratts"
RUACCENT_WORKDIR = WORKSPACE / "models/ruaccent_cache"

sys.path.insert(0, str(AUDIOBOOK_ROOT))
try:
    import transformers  # noqa: F401
    from huggingface_hub import snapshot_download as _sd  # noqa: F401
except Exception:
    from pure_transformers_shim import install_shim

    install_shim()

sys.path.insert(0, str(TERATTS_DIR))
import teratts  # noqa: E402
from ruaccent import RUAccent  # noqa: E402

SAMPLE_RATE = teratts.SAMPLE_RATE  # 44100 Hz
TARGET_SR = 48000
VOICE_NAME = "ru_m5"
DURATION_SCALE = 1.04

TEXT_REPLACEMENTS = [
    (r"\bNoKing\b", "НоуКинг"),
    (r"\bLean 4\b", "Лин четыре"),
    (r"\bTLA\+", "Ти-Эл-Эй Плюс"),
    (r"\bGitHub\b", "ГитХаб"),
    (r"\bGit\b", "гит"),
    (r"\bAndroid\b", "Андроид"),
]

STRESS_OVERRIDES = {
    "хартия": "х+артия",
    "хартии": "х+артии",
    "хартию": "х+артию",
    "ноукинг": "ноук+инг",
    "лин": "л+ин",
    "гитхабе": "гитх+абе",
    "гитхаб": "гитх+аб",
    "гит": "г+ит",
    "андроид": "андр+оид",
    "воздерживаюсь": "возд+ерживаюсь",
    "поручительство": "поруч+ительство",
    "поручительства": "поруч+ительства",
    "поручительств": "поруч+ительств",
    "поручителя": "поруч+ителя",
    "поручителей": "поруч+ителей",
    "возобновления": "возобновл+ения",
    "кворум": "кв+орум",
    "кворумов": "кв+орумов",
    "кондорсе": "кондорс+е",
    "сооснователей": "сооснов+ателей",
    "медиация": "меди+ация",
}

SCENES = [
    {
        "id": "scene1_crossroads",
        "title": "Почему сообщества ломаются",
        "lead_pad": 0.65,
        "tail_pad": 0.90,
        "tempo": 1.05,
        "text": (
            "Почти каждое живое сообщество ломается двумя путями: "
            "либо появляется незаменимый админ, который со временем становится царём, "
            "либо всё тонет в спорах, мёртвых душах и усталости. "
            "Можно ли проверить устав так же строго, как инженеры рассчитывают мост до начала стройки?"
        ),
    },
    {
        "id": "scene2_core",
        "title": "Неотменяемое ядро и безденежный старт",
        "lead_pad": 0.45,
        "tail_pad": 0.90,
        "tempo": 1.05,
        "text": (
            "Мы собрали Хартию сообщества версии один ноль как модульный дом без скрытых подпорок. "
            "Её фундамент — неотменяемое ядро, которое не меняет даже сто процентов голосов: "
            "свободный выход в любой момент без штрафа, запрет власти над психикой и частной жизнью, "
            "один человек — один голос и полный отказ от общих денег на старте."
        ),
    },
    {
        "id": "scene3_safeguards",
        "title": "Защита от усталости, ботов и мёртвых душ",
        "lead_pad": 0.45,
        "tail_pad": 0.90,
        "tempo": 1.05,
        "text": (
            "Вместо веры в идеальных людей внутрь вшита защита от реальных человеческих сбоев. "
            "Голосования выходят единым пакетом раз в четырнадцать дней, а кнопка «воздерживаюсь» останавливает закон, если больше половины не поняли вопрос. "
            "Отказ в поручительстве анонимный, действует квота на ввод новичков, а три пропуска состоявшихся голосований переводят участника в спящий режим без потери статуса."
        ),
    },
    {
        "id": "scene4_mirror",
        "title": "Улики в суде, гит-зеркало и таймер",
        "lead_pad": 0.45,
        "tail_pad": 0.95,
        "tempo": 1.05,
        "text": (
            "Присяжные голосуют по отдельности и вслепую, а без проверяемых фактов любые наказания запрещены вообще — только медиация и раздельное участие. "
            "Даже если сговорятся все три администратора чата, канон правил и журналы живут в открытом гит-зеркале, и группа переезжает за один клик. "
            "А чрезвычайные меры ограничены жёстким таймером и никогда не трогают вход и право выхода."
        ),
    },
    {
        "id": "scene5_verification",
        "title": "Верификация Lean 4 и протокол NoKing",
        "lead_pad": 0.45,
        "tail_pad": 0.90,
        "tempo": 1.05,
        "text": (
            "Каждый узел хартии проверен на чистом ядре языка доказательств Лин четыре и прошёл зелёную облачную сборку на чистом клоне: "
            "ноль тупиков и ноль противоречий. "
            "А рядом открыт протокол честного обмена НоуКинг со спецификациями Ти-Эл-Эй Плюс, сервером и приложением на Андроид."
        ),
    },
    {
        "id": "scene6_founders",
        "title": "Приглашение для первых 12 сооснователей",
        "lead_pad": 0.45,
        "tail_pad": 1.40,
        "tempo": 1.04,
        "text": (
            "Математикой не вычислить только два вопроса: комфортные сроки для живых людей и пользу первых дел. "
            "Ищем первых двенадцать сооснователей из разных стран — чтобы вместе утвердить версию один ноль, откалибровать пороги и запустить первые общие дела без начальников. "
            "Все исходники и текст хартии открыты в репозитории НоуКинг на ГитХаб — ссылка в описании."
        ),
    },
]


def prepare_for_tts(text: str, accentizer: RUAccent) -> str:
    t = re.sub(r"[«»\"“”]", "", text)
    for pat, repl in TEXT_REPLACEMENTS:
        t = re.sub(pat, repl, t)
    t = re.sub(r"[ \t]+[—–-][ \t]+", ", ", t)
    t = re.sub(r"[—–]", ", ", t)
    t = re.sub(r",\s*,+", ", ", t)
    t = t.replace("+", "")
    accented = accentizer.process_all(t)

    def fix_tok(m: re.Match) -> str:
        tok = m.group(0)
        plain = tok.replace("+", "")
        low = plain.lower()
        if low in STRESS_OVERRIDES:
            target = STRESS_OVERRIDES[low]
            res = []
            oi = 0
            for ch in target:
                if ch == "+":
                    res.append("+")
                else:
                    res.append(plain[oi] if oi < len(plain) else ch)
                    oi += 1
            return "".join(res)
        if "-" not in tok and tok.count("+") > 1:
            idx = tok.rfind("+")
            cleaned = tok.replace("+", "")
            c_idx = len(tok[:idx].replace("+", ""))
            return cleaned[:c_idx] + "+" + cleaned[c_idx:]
        return tok

    return re.sub(r"[а-яА-ЯёЁ+]+(?:-[а-яА-ЯёЁ+]+)*", fix_tok, accented)


def split_chunks(text: str, max_chars: int = 210) -> List[str]:
    sentences = re.split(r"(?<=[.!?])\s+", text)
    chunks: List[str] = []
    cur = ""
    for s in sentences:
        s = s.strip()
        if not s:
            continue
        if len(cur) + len(s) + 1 <= max_chars:
            cur = f"{cur} {s}".strip() if cur else s
        else:
            if cur:
                chunks.append(cur)
            if len(s) <= max_chars:
                cur = s
            else:
                parts = re.split(r"(?<=[,;:])\s+", s)
                sub = ""
                for p in parts:
                    if len(sub) + len(p) + 1 <= max_chars:
                        sub = f"{sub} {p}".strip() if sub else p
                    else:
                        if sub:
                            chunks.append(sub)
                        sub = p
                cur = sub
    if cur:
        chunks.append(cur)
    return chunks


def ffprobe_duration(path: Path) -> float:
    out = subprocess.check_output(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "default=noprint_wrappers=1:nokey=1", str(path)],
        text=True,
    ).strip()
    return float(out)


def build_music_bed(total_dur: float, voice_windows) -> str:
    n = int(total_dur * TARGET_SR) + TARGET_SR
    t = np.arange(n, dtype=np.float32) / TARGET_SR
    chords = [
        (110.00, 164.81, 196.00, 246.94, 261.63),  # Am9
        (87.31, 164.81, 220.00, 261.63, 329.63),   # Fmaj7
        (130.81, 164.81, 196.00, 246.94, 329.63),  # Cmaj7
        (98.00, 146.83, 196.00, 246.94, 293.66),   # G6
    ]
    bar_len = 2.6
    left = np.zeros(n, dtype=np.float32)
    right = np.zeros(n, dtype=np.float32)
    beat_phase = (t % 0.65) / 0.65
    pulse = np.exp(-beat_phase * 5.0)

    for b in range(int(total_dur // bar_len) + 2):
        s_idx = int(b * bar_len * TARGET_SR)
        e_idx = min(n, int((b + 1) * bar_len * TARGET_SR))
        if s_idx >= n:
            break
        tt = t[s_idx:e_idx]
        notes = chords[b % len(chords)]
        bass = 0.22 * np.sin(2 * np.pi * notes[0] * tt) * (0.65 + 0.35 * pulse[s_idx:e_idx])
        pad_l = np.zeros_like(tt)
        pad_r = np.zeros_like(tt)
        for ni, freq in enumerate(notes[1:]):
            detune = 1.0 + (0.0018 if ni % 2 == 0 else -0.0018)
            pad_l += 0.065 * np.sin(2 * np.pi * freq * tt)
            pad_r += 0.065 * np.sin(2 * np.pi * freq * detune * tt)
        arp_idx = ((tt // 0.325).astype(int)) % 4
        f_arp = np.array([notes[i + 1] * 2.0 for i in range(4)])[arp_idx]
        pluck = 0.032 * np.sin(2 * np.pi * f_arp * tt) * np.exp(-((tt % 0.325) / 0.325) * 7.5)
        left[s_idx:e_idx] += bass + pad_l + 0.8 * pluck
        right[s_idx:e_idx] += bass + pad_r + 1.15 * pluck

    duck = np.ones(n, dtype=np.float32) * 0.42
    for vs, vdur in voice_windows:
        a = max(0, int((vs - 0.24) * TARGET_SR))
        b = min(n, int((vs + vdur + 0.30) * TARGET_SR))
        duck[a:b] = 0.14
    win = int(0.18 * TARGET_SR)
    duck = np.convolve(duck, np.ones(win, dtype=np.float32) / win, mode="same")
    env = duck * np.minimum(1.0, t / 0.7) * np.clip((total_dur - t) / 1.5, 0.0, 1.0)
    stereo = np.clip(np.stack([left * env, right * env], axis=1), -0.95, 0.95)
    pcm = (stereo * 32767.0).astype("<i2")

    music_wav = AUDIO_DIR / "music_bed.wav"
    with wave.open(str(music_wav), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(TARGET_SR)
        wf.writeframes(pcm[: int(total_dur * TARGET_SR)].tobytes())
    return str(music_wav)


def main() -> None:
    print("[*] Loading RUAccent + TeraTTS Teacher...", flush=True)
    accentizer = RUAccent()
    accentizer.load(
        omograph_model_size="turbo3",
        use_dictionary=True,
        workdir=str(RUACCENT_WORKDIR) if RUACCENT_WORKDIR.exists() else None,
        device="CPU",
    )
    loaded = teratts.load_model(TERATTS_DIR, model="teacher", threads=4, russian_stress=False)

    manifest = {"fade_duration": 0.60, "voice": f"TeraTTS Teacher ({VOICE_NAME})", "scenes": []}
    cursor = 0.0
    fade = manifest["fade_duration"]
    voice_inputs = []
    voice_windows = []

    for idx, sc in enumerate(SCENES):
        prepared = prepare_for_tts(sc["text"], accentizer)
        chunks = split_chunks(prepared)
        sub_wavs = []
        for ci, chunk in enumerate(chunks):
            tag = f"<ru>{chunk}</ru>"
            _ = teratts.normalize_text(loaded, tag)
            wav_arr = teratts.generate_speech(
                loaded=loaded,
                text=tag,
                voice=VOICE_NAME,
                guidance=3.0,
                duration_scale=DURATION_SCALE,
                seed=2026 + idx * 10 + ci,
            )
            fade_len = int(0.012 * SAMPLE_RATE)
            if len(wav_arr) > 2 * fade_len:
                wav_arr[:fade_len] *= np.linspace(0.0, 1.0, fade_len, dtype=np.float32)
                wav_arr[-fade_len:] *= np.linspace(1.0, 0.0, fade_len, dtype=np.float32)
            sub_wavs.append(wav_arr)
            if ci < len(chunks) - 1:
                sub_wavs.append(np.zeros(int(0.28 * SAMPLE_RATE), dtype=np.float32))

        merged = np.concatenate(sub_wavs)
        raw_wav = AUDIO_DIR / f"{sc['id']}_raw.wav"
        clean_wav = AUDIO_DIR / f"{sc['id']}_voice.wav"
        teratts.write_wav(raw_wav, merged)

        af = (
            "silenceremove=start_periods=1:start_threshold=-45dB:detection=peak,"
            "areverse,silenceremove=start_periods=1:start_threshold=-45dB:detection=peak,areverse,"
            f"atempo={sc['tempo']},"
            "highpass=f=75,equalizer=f=160:width_type=h:width=140:g=2.2,"
            "equalizer=f=2900:t=q:w=1.2:g=1.8,equalizer=f=4500:width_type=h:width=2500:g=-3.5,"
            f"aresample={TARGET_SR}"
        )
        subprocess.run(
            ["ffmpeg", "-y", "-i", str(raw_wav), "-af", af, "-ac", "1", "-c:a", "pcm_s16le", str(clean_wav)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        speech_dur = ffprobe_duration(clean_wav)
        scene_dur = round(sc["lead_pad"] + speech_dur + sc["tail_pad"], 2)
        next_start = round(cursor + scene_dur - fade, 3) if idx < len(SCENES) - 1 else round(cursor + scene_dur, 3)
        voice_start = round(cursor + sc["lead_pad"], 3)

        manifest["scenes"].append(
            {
                "id": sc["id"],
                "title": sc["title"],
                "start_sec": round(cursor, 3),
                "duration_sec": scene_dur,
                "voice_start_sec": voice_start,
                "speech_duration_sec": round(speech_dur, 3),
            }
        )
        voice_inputs.append((voice_start, str(clean_wav)))
        voice_windows.append((voice_start, speech_dur))
        print(f"Synthesized {sc['id']}: start={cursor:.2f}s speech={speech_dur:.2f}s scene={scene_dur:.2f}s", flush=True)
        cursor = next_start

    manifest["total_duration_sec"] = round(cursor, 3)
    music_wav = build_music_bed(manifest["total_duration_sec"], voice_windows)

    raw_mix = AUDIO_DIR / "raw_mix.wav"
    master_wav = AUDIO_DIR / "master_mix.wav"
    master_m4a = AUDIO_DIR / "master_mix.m4a"

    cmd = ["ffmpeg", "-y", "-i", music_wav]
    filters = []
    amix_labels = ["[0:a]"]
    for idx, (start_sec, wav) in enumerate(voice_inputs, start=1):
        cmd.extend(["-i", wav])
        ms = int(round(start_sec * 1000))
        lbl = f"[v{idx}]"
        filters.append(f"[{idx}:a]adelay={ms}|{ms},volume=1.35,aformat=channel_layouts=stereo{lbl}")
        amix_labels.append(lbl)

    filters.append("".join(amix_labels) + f"amix=inputs={len(amix_labels)}:duration=first:dropout_transition=0:normalize=0[mixed]")
    cmd.extend(["-filter_complex", ";".join(filters), "-map", "[mixed]", "-t", f"{manifest['total_duration_sec']:.3f}", "-c:a", "pcm_s16le", str(raw_mix)])
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    subprocess.run(
        ["ffmpeg", "-y", "-i", str(raw_mix), "-af", "loudnorm=I=-14:TP=-1.0:LRA=11", "-ar", str(TARGET_SR), "-ac", "2", "-c:a", "pcm_s16le", str(master_wav)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    subprocess.run(
        ["ffmpeg", "-y", "-i", str(master_wav), "-c:a", "aac", "-b:a", "192k", str(master_m4a)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    manifest["master_m4a"] = "audio/master_mix.m4a"
    manifest_path = PROMO_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"DONE: total={manifest['total_duration_sec']:.2f}s -> {master_m4a}", flush=True)


if __name__ == "__main__":
    main()
