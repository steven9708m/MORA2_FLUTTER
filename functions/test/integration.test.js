const {before,after,test}=require('node:test');
const assert=require('node:assert/strict');
const {initializeApp:adminApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
let db,users,client,call;const apps=[];
before(async()=>{
  if(!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error('Local emulators required.');
  adminApp({projectId:'demo-jv'});db=getFirestore('mora2');users=adminAuth();
  try{await users.createUser({uid:'admin',email:'admin@example.com',password:'test-password-123'});}catch(e){if(e.code!=='auth/uid-already-exists' && e.code!=='auth/email-already-exists')throw e;}
  await db.doc('leaders/admin').set({name:'Admin',email:'admin@example.com',zone:'Zona 1',role:'admin',status:'activo'});
  client=initializeApp({projectId:'demo-jv',apiKey:'demo-key',appId:'demo-app'},'integration');apps.push(client);
  const auth=getAuth(client);connectAuthEmulator(auth,`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`,{disableWarnings:true});
  await signInWithEmailAndPassword(auth,'admin@example.com','test-password-123');
  const functions=getFunctions(client,'us-central1');connectFunctionsEmulator(functions,'127.0.0.1',5001);
  call=(name,data)=>httpsCallable(functions,name)(data);
});
after(async()=>{await Promise.all(apps.map(deleteApp));});
test('callable provisioning is retryable and preserves the Auth UID',async()=>{
  const profile={name:'Líder nuevo',email:'new@example.com',zone:'Zona 1',role:'leader',status:'activo'};
  const first=await call('saveLeader',profile);const second=await call('saveLeader',profile);
  assert.equal(first.data.uid,second.data.uid);
  assert.equal((await users.getUserByEmail(profile.email)).uid,first.data.uid);
  assert.equal((await db.doc(`leaders/${first.data.uid}`).get()).data().role,'leader');
  const access=await call('prepareLeaderAccess',{id:first.data.uid});assert.equal(access.data.email,profile.email);
});
test('callable cannot demote the only active administrator',async()=>{
  await assert.rejects(call('saveLeader',{id:'admin',name:'Admin',email:'admin@example.com',zone:'Zona 1',role:'leader',status:'activo'}),
    error=>error.code==='functions/failed-precondition');
  assert.equal((await db.doc('leaders/admin').get()).data().role,'admin');
});
test('editing a profile cannot create an account for another email',async()=>{
  await assert.rejects(call('saveLeader',{id:'admin',name:'Admin',email:'unexpected@example.com',zone:'Zona 1',role:'admin',status:'activo'}),
    error=>error.code==='functions/invalid-argument');
  await assert.rejects(users.getUserByEmail('unexpected@example.com'),error=>error.code==='auth/user-not-found');
});
test('archive preserves the record and writes an administrative audit',async()=>{
  await db.doc('actividades/event').set({nombre:'Encuentro',estado:'activa'});
  await call('archiveRecord',{collection:'actividades',id:'event'});
  const doc=await db.doc('actividades/event').get();assert.equal(doc.exists,true);assert.equal(doc.data().archived,true);
  const audit=await db.collection('auditLog').where('action','==','record.archived').get();assert.equal(audit.empty,false);
});

test('leaders can restore their archived youth and retain attendance', async () => {
  const uid = 'restore-leader';
  const email = `${uid}@example.com`;
  const password = 'test-password-123';
  await users.createUser({uid, email, password});
  await db.doc(`leaders/${uid}`).set({name: 'Líder de prueba', email, role: 'leader', status: 'activo'});
  const leaderApp = initializeApp({projectId: 'demo-jv', apiKey: 'demo-key', appId: 'demo-app'}, uid);
  apps.push(leaderApp);
  const auth = getAuth(leaderApp);
  connectAuthEmulator(auth, `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}`, {disableWarnings: true});
  await signInWithEmailAndPassword(auth, email, password);
  const functions = getFunctions(leaderApp, 'us-central1');
  connectFunctionsEmulator(functions, '127.0.0.1', 5001);
  const restore = httpsCallable(functions, 'restoreYouth');

  const young = db.doc('jovenes/restore-owned');
  const otherYoung = db.doc('jovenes/restore-other');
  const history = db.doc('asistencias/event:restore-owned');
  await young.set({nombre: 'Joven de prueba', leaderId: uid, archived: false});
  await otherYoung.set({nombre: 'Otra ficha', leaderId: 'admin', archived: true});
  await history.set({jovenId: young.id, leaderId: uid, attended: true});
  await httpsCallable(functions, 'archiveRecord')({collection: 'jovenes', id: young.id});

  await assert.rejects(restore({id: otherYoung.id}), {code: 'functions/permission-denied'});
  await assert.rejects(restore({id: young.id, leaderId: 'admin'}), {code: 'functions/permission-denied'});
  await restore({id: young.id});
  await restore({id: young.id});

  const restored = (await young.get()).data();
  assert.equal(restored.archived, false);
  assert.equal(restored.archivedAt, undefined);
  assert.equal(restored.archivedBy, undefined);
  assert.equal(restored.leaderId, uid);
  assert.equal((await otherYoung.get()).data().archived, true);
  assert.equal((await history.get()).data().attended, true);
  const audit = await db.collection('auditLog').where('targetId', '==', young.id).get();
  const restorations = audit.docs.filter(doc => doc.data().action === 'record.restored');
  assert.equal(restorations.length, 1);
  assert.equal(restorations[0].data().actorId, uid);
});

test('admins select an active leader to restore youth from an inactive leader', async () => {
  await db.doc('leaders/former').set({name: 'Líder anterior', role: 'leader', status: 'inactivo'});
  const young = db.doc('jovenes/restore-former');
  await young.set({nombre: 'Joven de prueba', leaderId: 'former', archived: true});
  await assert.rejects(call('restoreYouth', {id: young.id}), {code: 'functions/failed-precondition'});
  assert.equal((await young.get()).data().archived, true);
  await call('restoreYouth', {id: young.id, leaderId: 'admin'});
  const restored = (await young.get()).data();
  assert.equal(restored.archived, false);
  assert.equal(restored.leaderId, 'admin');
  assert.equal(restored.leaderName, 'Admin');
});
