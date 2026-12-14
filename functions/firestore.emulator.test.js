'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');

function emulatorHost(variable) {
  const value = process.env[variable];
  assert.match(value || '', /^(localhost|127\.0\.0\.1|\[::1\]):\d+$/, `Start the local ${variable} emulator.`);
  return value;
}

const project = 'demo-academy';

test('Firestore enforces the catalogue, roles and private content boundary', async () => {
  const firestore = emulatorHost('FIRESTORE_EMULATOR_HOST');
  const auth = emulatorHost('FIREBASE_AUTH_EMULATOR_HOST');
  const root = `http://${firestore}/v1/projects/${project}/databases/(default)/documents`;
  const stamp = Date.now();

  async function signUp(name) {
    const response = await fetch(`http://${auth}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: `${name}-${stamp}@example.test`, password: randomUUID(), returnSecureToken: true }),
    });
    assert.equal(response.status, 200);
    return response.json();
  }

  function request(path, token, method = 'GET', body) {
    const url = path.startsWith(':') ? `${root}${path}` : `${root}/${path}`;
    return fetch(url, {
      method,
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  }

  async function expectStatus(path, token, status, method, body) {
    const response = await request(path, token, method, body);
    const payload = await response.text();
    assert.equal(response.status, status, `${method || 'GET'} ${path}: ${payload}`);
    return JSON.parse(payload);
  }

  function fields(values) {
    return { fields: Object.fromEntries(Object.entries(values).map(([name, value]) => [
      name, typeof value === 'boolean' ? { booleanValue: value } : { stringValue: value },
    ])) };
  }

  const [student, admin] = await Promise.all([signUp('student'), signUp('admin')]);
  const publicId = `public-${stamp}`;
  const draftId = `draft-${stamp}`;
  await expectStatus(`users/${student.localId}`, 'owner', 200, 'PATCH', fields({ role: 'student', active: true }));
  await expectStatus(`users/${admin.localId}`, 'owner', 200, 'PATCH', fields({ role: ' ADMIN ', active: true }));
  await expectStatus(`courses/${publicId}`, 'owner', 200, 'PATCH', fields({ title: 'Public', published: true, active: true }));
  await expectStatus(`courses/${draftId}`, 'owner', 200, 'PATCH', fields({ title: 'Draft', published: false, active: true }));
  await expectStatus(`courses/${publicId}/lessons/private`, 'owner', 200, 'PATCH', fields({ mediaKey: 'videos/private.mp4' }));
  await expectStatus(`users/${student.localId}`, student.idToken, 200);
  await expectStatus(`users/${admin.localId}`, student.idToken, 403);
  await expectStatus(`users/${student.localId}`, student.idToken, 403, 'PATCH', fields({ role: 'admin' }));
  await expectStatus(`courses/${publicId}`, student.idToken, 200);
  await expectStatus(`courses/${draftId}`, student.idToken, 403);
  await expectStatus(`courses/${publicId}/lessons/private`, student.idToken, 403);
  await expectStatus(`courses/${publicId}`, student.idToken, 403, 'PATCH', fields({ title: 'Tampered' }));
  await expectStatus(`courses/${publicId}`, admin.idToken, 200, 'PATCH', fields({ title: 'Updated', published: true, active: true }));

  const count = { structuredAggregationQuery: {
    structuredQuery: { from: [{ collectionId: 'lessons' }] },
    aggregations: [{ alias: 'total', count: {} }],
  } };
  for (const [course, expected] of [[publicId, '1'], [draftId, '0']]) {
    const path = 'courses/' + course + ':runAggregationQuery';
    const rows = await expectStatus(path, admin.idToken, 200, 'POST', count);
    assert.equal(rows[0].result.aggregateFields.total.integerValue, expected);
    await expectStatus(path, student.idToken, 403, 'POST', count);
  }
  for (const path of ['courses/' + publicId + '/notes/file', 'announcements/news-' + stamp]) {
    await expectStatus(path, admin.idToken, 200, 'PATCH', fields({published:false}));
    await expectStatus(path, student.idToken, 403);
    await expectStatus(path, student.idToken, 403, 'PATCH', fields({published:true}));
  }
  const created = 'courses/created-' + stamp;
  for (const [published, active, deleted, status] of [
    [false,true,false,403], [true,true,false,200], [true,false,false,403], [false,false,true,403],
  ]) {
    await expectStatus(created, admin.idToken, 200, 'PATCH', fields({title:'Edited', published, active, deleted}));
    await expectStatus(created, student.idToken, status);
  }
  await expectStatus('announcements/news-' + stamp, admin.idToken, 200, 'PATCH', fields({published:true}));
  await expectStatus('announcements/news-' + stamp, student.idToken, 200);
  await expectStatus('courses/' + publicId + '/lessons/private', admin.idToken, 200, 'PATCH',
    fields({title:'Private', published:true, mediaKey:'videos/test.mp4'}));
  await expectStatus('courses/' + publicId + '/notes/file', admin.idToken, 200, 'PATCH',
    fields({lessonId:'private', mediaKey:'notes/file.pdf'}));

  const newcomer = await signUp('new');
  const profile = 'users/' + newcomer.localId;
  await expectStatus(profile, newcomer.idToken, 403, 'PATCH', fields({role:'admin',email:newcomer.email}));
  await expectStatus(profile, newcomer.idToken, 403, 'PATCH', fields({role:'student',email:newcomer.email,active:true}));
  await expectStatus(profile, newcomer.idToken, 200, 'PATCH', fields({role:'student',email:newcomer.email}));
  await expectStatus(profile, newcomer.idToken, 403, 'PATCH', fields({role:'admin'}));
  await expectStatus('users', student.idToken, 403);
  await expectStatus('users', admin.idToken, 200);
  const enrollment = profile + '/enrollments/' + publicId;
  const assign = {writes:[{update:{name:'projects/' + project + '/databases/(default)/documents/' + enrollment,
    fields:{expiresAt:{nullValue:null}}},updateTransforms:[{fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}]}]};
  await expectStatus(':commit', newcomer.idToken, 403, 'POST', assign);
  await expectStatus(':commit', admin.idToken, 200, 'POST', assign);
  await expectStatus(enrollment, student.idToken, 403);
  await expectStatus(enrollment, newcomer.idToken, 200);
  const parent = 'courses/' + publicId;
  const lesson = parent + '/lessons/private';
  const note = parent + '/notes/file';
  await expectStatus(lesson, newcomer.idToken, 200);
  await expectStatus(note, newcomer.idToken, 200);
  await expectStatus(note, student.idToken, 403);
  await expectStatus(lesson, student.idToken, 403);
  await expectStatus(parent + ':runAggregationQuery', newcomer.idToken, 200, 'POST', {
    structuredAggregationQuery: {
      structuredQuery: {
        from: [{collectionId: 'lessons'}],
        where: {fieldFilter: {field: {fieldPath: 'published'}, op: 'EQUAL', value: {booleanValue: true}}},
      },
      aggregations: [{alias: 'total', count: {}}],
    },
  });
  await expectStatus(note, newcomer.idToken, 403, 'PATCH', fields({lessonId:''}));
  const notesQuery = {structuredQuery:{from:[{collectionId:'notes'}],where:{fieldFilter:{
    field:{fieldPath:'lessonId'},op:'IN',value:{arrayValue:{values:[{stringValue:''},{stringValue:'private'}]}}
  }}}};
  await expectStatus(parent + ':runQuery', newcomer.idToken, 200, 'POST', notesQuery);
  await expectStatus(lesson, admin.idToken, 200, 'PATCH', fields({published:false}));
  await expectStatus(note, newcomer.idToken, 403);
  await expectStatus(lesson, newcomer.idToken, 403);
  await expectStatus(lesson, admin.idToken, 200, 'PATCH', fields({published:true,mediaKey:'videos/test.mp4'}));
  await expectStatus(profile, admin.idToken, 200, 'PATCH', fields({role:'student',email:newcomer.email,active:false}));
  await expectStatus(note, newcomer.idToken, 403);
  await expectStatus(profile, newcomer.idToken, 403, 'PATCH', fields({role:'student',email:newcomer.email,active:true}));
  await expectStatus(profile, admin.idToken, 200, 'PATCH', fields({role:'student',email:newcomer.email,active:true}));
  await expectStatus(enrollment, newcomer.idToken, 403, 'DELETE');
  await expectStatus(enrollment, 'owner', 200, 'PATCH', fields({active:false, legacyComment:'retain'}));
  await expectStatus(lesson, newcomer.idToken, 403);
  await expectStatus(note, newcomer.idToken, 403);
  const reassign = structuredClone(assign);
  reassign.writes[0].update.fields.active = {booleanValue:true};
  reassign.writes[0].updateMask = {fieldPaths:['expiresAt','active']};
  await expectStatus(':commit', admin.idToken, 200, 'POST', reassign);
  const restored = await expectStatus(enrollment, newcomer.idToken, 200);
  assert.equal(restored.fields.legacyComment.stringValue, 'retain');
  await expectStatus(note, newcomer.idToken, 200);
  await expectStatus(enrollment, 'owner', 200, 'PATCH', {fields:{expiresAt:{timestampValue:'2000-01-01T00:00:00Z'}}});
  await expectStatus(lesson, newcomer.idToken, 403);
  await expectStatus(note, newcomer.idToken, 403);
  await expectStatus(':commit', admin.idToken, 200, 'POST', assign);
  await expectStatus(parent, admin.idToken, 200, 'PATCH', fields({published:true, active:false}));
  await expectStatus(lesson, newcomer.idToken, 403);
  await expectStatus(parent, admin.idToken, 200, 'PATCH', fields({published:true, active:true}));
  await expectStatus(enrollment, admin.idToken, 200, 'DELETE');
  await expectStatus(lesson, newcomer.idToken, 403);

  // Both emulator hosts were validated as loopback before loading Admin SDK.
  process.env.GCLOUD_PROJECT = project;
  process.env.FIREBASE_CONFIG = JSON.stringify({ projectId: project });
  const { academy } = require('./index');
  const express = require('express');
  const app = express();
  app.use(express.json());
  app.post('/', academy);
  const server = app.listen(0, '127.0.0.1');
  await require('node:events').once(server, 'listening');
  async function api(user, action, data = {}, status = 200) {
    const res = await fetch('http://127.0.0.1:' + server.address().port, {
      method: 'POST', headers: { Authorization: 'Bearer ' + user.idToken, 'Content-Type': 'application/json' },
      body: JSON.stringify({ action, ...data }),
    });
    const payload = await res.json();
    assert.equal(res.status, status, action + ' ' + (payload.error || ''));
    return payload;
  }
  try {
    const uid = student.localId;
    await api(student, 'students', {}, 403);
    await api(student, 'setEnrollment', {uid, courseId:publicId}, 403);
    await api(student, 'setStudentActive', {uid, active:true}, 403);
    assert.deepEqual((await api(student, 'library')).courses, []);
    assert.ok((await api(admin, 'library')).courses.some(c => c.id === draftId));
    const roster = (await api(admin, 'students')).students;
    assert.ok(roster.some(s => s.uid === uid && s.active));
    assert.ok(!roster.some(s => s.uid === admin.localId));
    await api(admin, 'setEnrollment', {uid, courseId:publicId});
    assert.equal((await api(student, 'library')).courses[0].id, publicId);
    assert.equal((await api(admin, 'studentDetails', {uid})).enrollments.length, 1);
    const content = await api(student, 'courseContent', {courseId:publicId});
    assert.equal(content.lessons[0].id, 'private');
    assert.equal(content.notes[0].id, 'file');
    assert.ok(!('mediaKey' in content.notes[0]));
    assert.ok(!('mediaKey' in content.lessons[0]));
    await api(admin, 'setEnrollment', {uid, courseId:publicId, remove:true});
    assert.deepEqual((await api(student, 'library')).courses, []);
    await api(student, 'pdf', {courseId:publicId, itemId:'file'}, 403);
    await api(student, 'video', {courseId:publicId, itemId:'private'}, 404);
    await api(admin, 'setStudentActive', {uid, active:false});
    assert.equal((await api(admin, 'studentDetails', {uid})).student.active, false);
    await api(admin, 'setStudentActive', {uid, active:true});
    assert.equal((await api(admin, 'studentDetails', {uid})).student.active, true);
  } finally {
    server.close();
  }
  await expectStatus(lesson, student.idToken, 403, 'DELETE');
  await expectStatus(note, student.idToken, 403, 'DELETE');
  await expectStatus(note, admin.idToken, 200, 'DELETE');
  await expectStatus(lesson, admin.idToken, 200, 'DELETE');
  await expectStatus(note, admin.idToken, 404);
  await expectStatus(lesson, admin.idToken, 404);
  await expectStatus('users/' + admin.localId, 'owner', 200, 'PATCH', fields({role:'admin', active:false}));
  await expectStatus('courses/' + draftId, admin.idToken, 403);

  const catalogue = await expectStatus(':runQuery', student.idToken, 200, 'POST', {
    structuredQuery: {
      from: [{ collectionId: 'courses' }],
      where: { compositeFilter: { op: 'AND', filters: ['published', 'active'].map((fieldPath) => ({
        fieldFilter: { field: { fieldPath }, op: 'EQUAL', value: { booleanValue: true } },
      })) } },
    },
  });
  assert.ok(catalogue.some((entry) => entry.document?.name.endsWith(`/${publicId}`)));
  assert.ok(catalogue.every((entry) => !entry.document?.name.endsWith(`/${draftId}`)));
  await expectStatus(`users/${student.localId}`, 'owner', 200, 'PATCH', fields({ role: 'student', active: false }));
  await expectStatus(`courses/${publicId}`, student.idToken, 403);
});
