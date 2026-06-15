import firebase_admin
from firebase_admin import credentials, firestore

firebase_admin.initialize_app(credentials.Certificate('/workspace/firebase_service_account.json'))
db = firestore.client()
d = db.collection('users').document('520sq7ez09URBDbdx9p8YNgjmxg2').collection('deceased').document('6bdxZyLyGetwvEAExJKy').get()
data = d.to_dict()
print('idleVideoUrl:', data.get('idleVideoUrl', 'NONE'))
print('didImageUrl:', data.get('didImageUrl', 'NONE')[:80])
