import firebase_admin
from firebase_admin import credentials, firestore as fs

cred = credentials.Certificate('firebase_service_account.json')
firebase_admin.initialize_app(cred)
db = fs.client()

users = list(db.collection('users').limit(3).stream())
for u in users:
    uid = u.id
    deceased = list(db.collection('users').document(uid).collection('deceased').stream())
    for d in deceased:
        data = d.to_dict()
        name = data.get('name', '?')
        did = str(data.get('didImageUrl', '없음'))[:60]
        idle = str(data.get('idleVideoUrl', '없음'))[:60]
        print(f"person: {name}")
        print(f"  didImageUrl:  {did}")
        print(f"  idleVideoUrl: {idle}")
        print()
