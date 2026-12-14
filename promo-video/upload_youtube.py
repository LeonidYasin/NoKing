#!/usr/bin/env python3
"""Upload Charter v1.0 1080p presentation or 9:16 Shorts to YouTube with thumbnail and rich description."""

from __future__ import annotations

import argparse
import json
import os
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
import requests

PROMO_DIR = Path(__file__).resolve().parent
OUT_DIR = PROMO_DIR / "out"
TOKEN_FILE = Path("/storage/emulated/0/AntigravityWorkspace/showtime-video-ci/token.json")

CA_BUNDLE = os.path.expandvars("$PREFIX/etc/tls/cert.pem")
if not os.path.exists(CA_BUNDLE):
    CA_BUNDLE = True


def get_access_token() -> str:
    data = json.loads(TOKEN_FILE.read_text(encoding="utf-8"))
    token = data.get("token")
    expiry_raw = data.get("expiry")
    expired = True
    if token and expiry_raw:
        try:
            exp_dt = datetime.fromisoformat(expiry_raw.replace("Z", "+00:00"))
            expired = exp_dt <= datetime.now(timezone.utc) + timedelta(seconds=60)
        except ValueError:
            expired = True

    if expired:
        refresh_token = data.get("refresh_token")
        if not refresh_token:
            raise RuntimeError("Token expired and no refresh_token found")
        resp = requests.post(
            data.get("token_uri", "https://oauth2.googleapis.com/token"),
            data={
                "client_id": data["client_id"],
                "client_secret": data["client_secret"],
                "refresh_token": refresh_token,
                "grant_type": "refresh_token",
            },
            timeout=30,
            verify=CA_BUNDLE,
        )
        resp.raise_for_status()
        refreshed = resp.json()
        token = refreshed["access_token"]
        expires_in = int(refreshed.get("expires_in", 3600))
        data["token"] = token
        data["expiry"] = (datetime.now(timezone.utc) + timedelta(seconds=expires_in)).isoformat().replace("+00:00", "Z")
        TOKEN_FILE.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    return token


CONFIGS = {
    "long": {
        "video": OUT_DIR / "charter_v1_0_presentation.mp4",
        "thumb": OUT_DIR / "thumbnail_charter_v1_0.jpg",
        "result": OUT_DIR / "upload_result_long.json",
        "title": "Общество без «царя»: Хартия v1.0 на математическом каркасе (Lean 4, Three.js, NoKing)",
        "description": (
            "Можно ли проверить правила сообщества до запуска так же строго, как инженеры рассчитывают прочность моста?\n\n"
            "В этом ролике разбираем финальную Хартию сообщества v1.0, проверенную в системе доказательств Lean 4.36.0 "
            "(без Mathlib и без sorry — с зелёной облачной сборкой на чистом клоне: 0 критических тупиков P0 и 0 противоречий P1).\n\n"
            "Встроенные защиты от 8 сбоев человеческого поведения:\n"
            "• Усталость от голосований → единые пакеты раз в 14 дней (≤ 5 вопросов) и кнопка «Воздерживаюсь», тормозящая непонятный закон\n"
            "• Вежливые поручительства и боты → анонимный отказ, квота ≤ 2 за 90 дней и переключение на 2 поручителей (Фаза III)\n"
            "• Мёртвые души в кворуме → кнопка «Пауза» и переход в спящие после 3 пропусков состоявшихся голосований\n"
            "• Ошибки жюри в серых зонах (p ≤ 1/2) → слепое раздельное голосование, запрет наказаний без проверяемых улик (Фаза II)\n"
            "• Сговор даже всех 3 администраторов чата → открытое Git-зеркало канона/журнала и перенос площадки за 1 клик\n"
            "• Безденежный старт, жёсткий таймер ЧП (28 из 88 дней) и безусловное право свободного выхода без штрафа\n\n"
            "Эпизоды:\n"
            "00:00 Почему сообщества ломаются\n"
            "00:18 Неотменяемое ядро и безденежный старт\n"
            "00:41 Защита от усталости, ботов и мёртвых душ\n"
            "01:07 Суд только по уликам (Фаза II), Git-зеркало и таймер ЧП\n"
            "01:31 Верификация на чистом ядре Lean 4 и протокол NoKing\n"
            "01:49 Приглашение для первых 12 сооснователей\n\n"
            "Ищем первых 12 сооснователей из разных стран — утвердить редакцию v1.0, откалибровать сроки и запустить первые дела без бюджетов и начальников.\n\n"
            "• Текст Хартии v1.0: https://github.com/LeonidYasin/NoKing/blob/main/docs/constitution/CHARTER_1_0.md\n"
            "• Формальный аудит Lean 4: https://github.com/LeonidYasin/NoKing/blob/main/verification/07_lean/CHARTER_1_0_AUDIT.md\n"
            "• Зелёная сборка CI: https://github.com/LeonidYasin/NoKing/actions/runs/49399868875\n"
            "• Репозиторий NoKing: https://github.com/LeonidYasin/NoKing\n"
        ),
        "tags": [
            "Хартия", "Lean 4", "NoKing", "Three.js", "Теория игр",
            "Самоуправление", "Децентрализация", "Формальная верификация", "Open Source",
        ],
    },
    "shorts": {
        "video": PROMO_DIR / "shorts" / "out" / "charter_v1_0_shorts.mp4",
        "thumb": None,
        "result": OUT_DIR / "upload_result_shorts.json",
        "title": "Как починить устав сообщества математикой до запуска (Хартия v1.0 + Lean 4) #Shorts",
        "description": (
            "Почти любое сообщество умирает либо от незаменимого админа-царя, либо от усталости и ссор. "
            "Мы проверили Хартию v1.0 в Lean 4 (0 тупиков, зелёный CI) и вшили 8 защит от сбоев поведения людей.\n\n"
            "Ищем первых 12 сооснователей!\n"
            "• Хартия v1.0: https://github.com/LeonidYasin/NoKing/blob/main/docs/constitution/CHARTER_1_0.md\n"
            "• Аудит Lean 4: https://github.com/LeonidYasin/NoKing/blob/main/verification/07_lean/CHARTER_1_0_AUDIT.md\n"
            "• Репозиторий NoKing: https://github.com/LeonidYasin/NoKing\n"
            "#Shorts #Lean4 #NoKing #Самоуправление #ТеорияИгр"
        ),
        "tags": ["Shorts", "Lean4", "NoKing", "Хартия", "ТеорияИгр", "ThreeJS"],
    },
}


def upload_video(mode: str, privacy: str) -> None:
    cfg = CONFIGS[mode]
    video_path: Path = cfg["video"]
    thumb_path: Path | None = cfg["thumb"]
    result_path: Path = cfg["result"]
    if not video_path.exists():
        raise FileNotFoundError(f"Missing video: {video_path}")

    access_token = get_access_token()
    auth_headers = {"Authorization": f"Bearer {access_token}"}

    body = {
        "snippet": {
            "title": cfg["title"][:100],
            "description": cfg["description"],
            "tags": cfg["tags"],
            "categoryId": "28",
            "defaultLanguage": "ru",
            "defaultAudioLanguage": "ru",
        },
        "status": {
            "privacyStatus": privacy,
            "selfDeclaredMadeForKids": False,
        },
    }

    total_size = video_path.stat().st_size
    init_resp = requests.post(
        "https://www.googleapis.com/upload/youtube/v3/videos",
        params={"uploadType": "resumable", "part": "snippet,status"},
        headers={
            **auth_headers,
            "Content-Type": "application/json; charset=UTF-8",
            "X-Upload-Content-Length": str(total_size),
            "X-Upload-Content-Type": "video/mp4",
        },
        json=body,
        timeout=60,
        verify=CA_BUNDLE,
    )
    if not init_resp.ok:
        raise RuntimeError(f"YouTube init {init_resp.status_code}: {init_resp.text}")
    upload_url = init_resp.headers["Location"]

    print(f"[{mode}] Uploading {video_path.name} ({total_size / 1024 / 1024:.2f} MB)...", flush=True)
    chunk_size = 8 * 1024 * 1024
    offset = 0
    retries = 0
    resp_json = None

    with video_path.open("rb") as f:
        while offset < total_size:
            f.seek(offset)
            chunk = f.read(chunk_size)
            end = offset + len(chunk) - 1
            try:
                put_resp = requests.put(
                    upload_url,
                    headers={
                        "Content-Length": str(len(chunk)),
                        "Content-Range": f"bytes {offset}-{end}/{total_size}",
                        "Content-Type": "video/mp4",
                    },
                    data=chunk,
                    timeout=180,
                    verify=CA_BUNDLE,
                )
                if put_resp.status_code in (200, 201):
                    resp_json = put_resp.json()
                    print(f"[{mode}] Upload progress: 100%", flush=True)
                    break
                if put_resp.status_code == 308:
                    range_hdr = put_resp.headers.get("Range")
                    offset = int(range_hdr.split("-")[-1]) + 1 if (range_hdr and "-" in range_hdr) else (end + 1)
                    print(f"[{mode}] Upload progress: {int(offset * 100 / total_size)}%", flush=True)
                    retries = 0
                    continue
                put_resp.raise_for_status()
            except Exception:
                retries += 1
                if retries > 6:
                    raise
                time.sleep(min(20, retries * 4))

    if not resp_json or "id" not in resp_json:
        raise RuntimeError(f"YouTube upload did not return video id: {resp_json}")

    video_id = resp_json["id"]
    thumb_ok = False
    thumb_err = None
    if thumb_path and thumb_path.exists():
        try:
            thumb_resp = requests.post(
                "https://www.googleapis.com/upload/youtube/v3/thumbnails/set",
                params={"videoId": video_id, "uploadType": "media"},
                headers={**auth_headers, "Content-Type": "image/jpeg"},
                data=thumb_path.read_bytes(),
                timeout=60,
                verify=CA_BUNDLE,
            )
            thumb_resp.raise_for_status()
            thumb_ok = True
        except Exception as exc:
            thumb_err = str(exc)

    result = {
        "mode": mode,
        "video_id": video_id,
        "url": f"https://youtu.be/{video_id}" if mode == "long" else f"https://youtube.com/shorts/{video_id}",
        "studio_url": f"https://studio.youtube.com/video/{video_id}/edit",
        "privacy": resp_json.get("status", {}).get("privacyStatus"),
        "upload_status": resp_json.get("status", {}).get("uploadStatus"),
        "thumbnail_set": thumb_ok,
        "thumbnail_error": thumb_err,
        "title": resp_json.get("snippet", {}).get("title"),
    }
    result_path.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False, indent=2), flush=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=["long", "shorts"], required=True)
    ap.add_argument("--privacy", choices=["unlisted", "private", "public"], default="unlisted")
    args = ap.parse_args()
    upload_video(args.mode, args.privacy)
