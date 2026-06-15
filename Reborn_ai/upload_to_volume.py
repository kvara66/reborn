import boto3
import os
import zipfile
from pathlib import Path
import sys

ENDPOINT = "https://s3api-eu-ro-1.runpod.io"
ACCESS_KEY = "user_3DwWNcugfg6ahQ5PvNZoB7kajvv"
SECRET_KEY = "rps_BS02GHV1EHKF71B0C8X74GII4GQCINPPNT2IP41Hdjs3qt"
BUCKET = "q34wmygcr9"
LOCAL_DIR = Path(__file__).parent

s3 = boto3.client(
    "s3",
    endpoint_url=ENDPOINT,
    aws_access_key_id=ACCESS_KEY,
    aws_secret_access_key=SECRET_KEY,
    region_name="eu-ro-1",
)

def upload_file(local_path, s3_key):
    s3.upload_file(str(local_path), BUCKET, s3_key)
    print(f"  업로드: {s3_key}", flush=True)

def zip_and_upload(folder, zip_name, s3_key):
    print(f"\n[압축 중] {folder.name} → {zip_name}", flush=True)
    with zipfile.ZipFile(zip_name, 'w', zipfile.ZIP_DEFLATED, compresslevel=1) as zf:
        for f in folder.rglob("*"):
            if f.is_file():
                zf.write(f, f.relative_to(folder.parent))
    size_gb = Path(zip_name).stat().st_size / 1e9
    print(f"[업로드 중] {zip_name} ({size_gb:.1f}GB)", flush=True)
    s3.upload_file(zip_name, BUCKET, s3_key,
                   ExtraArgs={'ContentType': 'application/zip'},
                   Callback=lambda b: print(".", end="", flush=True))
    print(f"\n[완료] {s3_key}", flush=True)
    Path(zip_name).unlink()

# 1. venv311 zip 업로드
venv_dir = LOCAL_DIR / "venv311"
if venv_dir.exists():
    zip_and_upload(venv_dir, str(LOCAL_DIR / "venv311.zip"), "Reborn_ai/venv311.zip")

# 2. GPT_SoVITS zip 업로드
gpt_dir = LOCAL_DIR / "GPT_SoVITS"
if gpt_dir.exists():
    zip_and_upload(gpt_dir, str(LOCAL_DIR / "GPT_SoVITS.zip"), "Reborn_ai/GPT_SoVITS.zip")

# 3. 나머지 파일 개별 업로드
SKIP_DIRS = {"venv311", "GPT_SoVITS", "__pycache__", "output", "faces", ".git", ".claude"}
SKIP_EXTS = {".pyc", ".pyo"}
SKIP_FILES = {"venv311.zip", "GPT_SoVITS.zip", "upload_to_volume.py"}

files = []
for root, dirs, filenames in os.walk(LOCAL_DIR):
    dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
    for f in filenames:
        if f not in SKIP_FILES and Path(f).suffix not in SKIP_EXTS:
            files.append(Path(root) / f)

print(f"\n[코드 파일] 총 {len(files)}개 업로드 중...", flush=True)
for i, fpath in enumerate(files, 1):
    key = "Reborn_ai/" + str(fpath.relative_to(LOCAL_DIR)).replace("\\", "/")
    try:
        upload_file(fpath, key)
    except Exception as e:
        print(f"  실패: {key} - {e}", flush=True)

print("\n\n전체 완료!", flush=True)
