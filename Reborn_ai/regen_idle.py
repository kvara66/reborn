import firebase_admin, os, requests, time, uuid, urllib.parse, json
from firebase_admin import credentials, firestore, storage as fb_storage
from pathlib import Path
from dotenv import load_dotenv

load_dotenv('/workspace/.env')

with open('/workspace/firebase_service_account.json') as f:
    sa = json.load(f)
bucket_name = "samsoong-db1.firebasestorage.app"

firebase_admin.initialize_app(
    credentials.Certificate('/workspace/firebase_service_account.json'),
    {'storageBucket': bucket_name}
)
db = firestore.client()

DID_API_KEY = os.getenv('DID_API_KEY')
SERVER_URL = os.getenv('SERVER_URL', 'https://antibody-abrasive-moonlight.ngrok-free.dev')
SILENT_URL = f'{SERVER_URL}/audio/silent_5s.wav'

h = {
    'Authorization': f'Basic {DID_API_KEY}',
    'Content-Type': 'application/json',
    'accept': 'application/json',
}

FACE_MAP = {
    '6bdxZyLyGetwvEAExJKy': '/workspace/faces/f8698cb0-209a-4ada-81cd-f2387667fe51.png',
    'rbA5Clxxs8oEDrh6s1br': '/workspace/faces/7d466d45-86ca-445e-8f66-94087b49e943.png',
}

def upload_to_storage(content, dest_path, content_type):
    from google.oauth2 import service_account
    from google.auth.transport.requests import Request as GReq
    creds = service_account.Credentials.from_service_account_file(
        '/workspace/firebase_service_account.json',
        scopes=['https://www.googleapis.com/auth/cloud-platform']
    )
    creds.refresh(GReq())
    token_str = creds.token
    encoded_path = urllib.parse.quote(dest_path, safe='')
    # Firebase Storage REST API 업로드
    up_url = f"https://firebasestorage.googleapis.com/v0/b/{bucket_name}/o?name={encoded_path}"
    r = requests.post(up_url, headers={'Authorization': f'Bearer {token_str}', 'Content-Type': content_type}, data=content, timeout=60)
    if not r.ok:
        print(f"Storage 업로드 실패: {r.status_code} {r.text[:100]}")
        return ""
    dl_token = str(uuid.uuid4())
    # 다운로드 토큰 설정
    meta_url = f"https://firebasestorage.googleapis.com/v0/b/{bucket_name}/o/{encoded_path}"
    requests.patch(meta_url, headers={'Authorization': f'Bearer {token_str}', 'Content-Type': 'application/json'}, json={'metadata': {'firebaseStorageDownloadTokens': dl_token}})
    return f"https://firebasestorage.googleapis.com/v0/b/{bucket_name}/o/{encoded_path}?alt=media&token={dl_token}"

def upload_face_to_did(image_path):
    with open(image_path, 'rb') as f:
        files = {'image': (Path(image_path).name, f, 'image/png')}
        r = requests.post(
            'https://api.d-id.com/images',
            headers={'Authorization': f'Basic {DID_API_KEY}', 'accept': 'application/json'},
            files=files, timeout=30
        )
    if not r.ok:
        print(f"D-ID 이미지 업로드 실패: {r.status_code} {r.text[:100]}")
        return None
    return r.json().get('url', '')

def generate_and_store_idle(image_url, uid, pid):
    # D-ID 아이들 영상 생성
    payload = {
        'source_url': image_url,
        'script': {'type': 'audio', 'audio_url': SILENT_URL},
        'config': {'stitch': True, 'pad_audio': 0.0},
    }
    r = requests.post('https://api.d-id.com/talks', headers=h, json=payload, timeout=15)
    if not r.ok:
        print(f"D-ID 요청 실패: {r.status_code} {r.text[:150]}")
        return
    talk_id = r.json()['id']
    print(f"  생성 중... ({talk_id})")
    did_url = None
    for _ in range(30):
        time.sleep(3)
        r2 = requests.get(f'https://api.d-id.com/talks/{talk_id}', headers=h)
        s = r2.json().get('status')
        print(f"  상태: {s}")
        if s == 'done':
            did_url = r2.json()['result_url']
            break
        elif s == 'error':
            print(f"D-ID 오류: {r2.json()}")
            return
    if not did_url:
        return

    # Firebase Storage 영구 저장
    print("  Firebase Storage 업로드 중...")
    video_resp = requests.get(did_url, timeout=60)
    if not video_resp.ok:
        print("D-ID 영상 다운로드 실패")
        return
    dest = f"idle_videos/{uid}/{pid}/idle.mp4"
    permanent_url = upload_to_storage(video_resp.content, dest, "video/mp4")
    print(f"  영구 URL: {permanent_url[:80]}")

    db.collection('users').document(uid)\
      .collection('deceased').document(pid)\
      .update({'idleVideoUrl': permanent_url})
    print(f"  Firestore 저장 완료!")

for u in db.collection('users').stream():
    for d in db.collection('users').document(u.id).collection('deceased').stream():
        data = d.to_dict()
        pid = d.id
        name = data.get('name', '?')
        face_path = FACE_MAP.get(pid)
        if not face_path:
            continue
        print(f"\n=== {name} ({pid[:8]}) ===")
        print("  D-ID 이미지 업로드...")
        new_img_url = upload_face_to_did(face_path)
        if not new_img_url:
            continue
        db.collection('users').document(u.id)\
          .collection('deceased').document(pid)\
          .update({'didImageUrl': new_img_url})
        generate_and_store_idle(new_img_url, u.id, pid)

print("\n완료!")
