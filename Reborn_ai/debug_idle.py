import firebase_admin
from firebase_admin import credentials, firestore as fs
import sys
sys.path.insert(0, '.')

cred = credentials.Certificate('firebase_service_account.json')
firebase_admin.initialize_app(cred)
db = fs.client()

found = False
for u in db.collection('users').limit(5).stream():
    for d in db.collection('users').document(u.id).collection('deceased').stream():
        data = d.to_dict()
        did = data.get('didImageUrl', '')
        if did and did.startswith('s3://'):
            print(f"name: {data.get('name')}")
            print(f"didImageUrl: {did[:70]}")
            print(f"idleVideoUrl: {data.get('idleVideoUrl', 'EMPTY')}")

            # 아이들 영상 생성 직접 실행
            from server import _create_idle_video_for_person, SERVER_URL
            print(f"SERVER_URL: {SERVER_URL}")
            print("아이들 영상 생성 중...")
            _create_idle_video_for_person(u.id, d.id, did)

            # 결과 확인
            d2 = db.collection('users').document(u.id).collection('deceased').document(d.id).get()
            idle = d2.to_dict().get('idleVideoUrl', 'EMPTY')
            print(f"저장된 idleVideoUrl: {str(idle)[:80]}")
            found = True
            break
    if found:
        break
