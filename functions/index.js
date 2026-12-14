'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getAppCheck } = require('firebase-admin/app-check');
const { getAuth } = require('firebase-admin/auth');
const { FieldValue, Timestamp, getFirestore } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { onRequest } = require('firebase-functions/v2/https');
const { activeProfile, administratorRole, visible, current, canPlay, linkExpiry, validMediaKey } = require('./access');

initializeApp();
const db = getFirestore();
const auth = getAuth();

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function id(value) {
  if (typeof value !== 'string' || !value || value.length > 128 || /[/\x00-\x1f]/.test(value) || value === '.' || value === '..') {
    throw new RequestError(400, 'Invalid identifier.');
  }
  return value;
}

function courseData(doc) {
  const { title, subtitle, duration, lessons, thumbnailUrl, order } = doc.data();
  return { id: doc.id, title, subtitle, duration, lessons, thumbnailUrl, order };
}

function contentData(doc) {
  const { title, description, duration, order, preview, lessonId } = doc.data();
  return { id: doc.id, title, description, duration, order, preview, lessonId };
}

async function student(uid) {
  const [user, profile] = await Promise.all([auth.getUser(uid), db.doc(`users/${uid}`).get()]);
  if (administratorRole(profile.data()?.role)) throw new RequestError(400, 'Choose a student account.');
  return { uid, email: user.email || '', name: user.displayName || '', active: !user.disabled && activeProfile(profile.data()) };
}

async function adminAction(action, body) {
  if (action === 'students') {
    const result = await auth.listUsers(100, body.pageToken || undefined);
    const profiles = result.users.length ? await db.getAll(...result.users.map((user) => db.doc(`users/${user.uid}`))) : [];
    const students = result.users.flatMap((user, index) => {
      const profile = profiles[index].data();
      if (administratorRole(profile?.role)) return [];
      return [{ uid: user.uid, email: user.email || '', name: user.displayName || '', active: !user.disabled && activeProfile(profile) }];
    });
    return { students, nextPage: result.pageToken || null };
  }

  const uid = id(body.uid);
  const selected = await student(uid);
  const enrollments = db.collection(`users/${uid}/enrollments`);
  if (action === 'studentDetails') {
    const [assigned, progress] = await Promise.all([enrollments.get(), db.collection(`users/${uid}/progress`).get()]);
    const courses = assigned.empty ? [] : await db.getAll(...assigned.docs.map((doc) => db.doc(`courses/${doc.id}`)));
    return {
      student: selected,
      enrollments: assigned.docs.map((doc, index) => ({
        courseId: doc.id,
        title: courses[index].data()?.title || doc.id,
        expiresAt: doc.data().expiresAt?.toMillis?.() ?? null,
        invalidExpiry: doc.data().expiresAt != null && typeof doc.data().expiresAt.toMillis !== 'function',
      })),
      progress: progress.docs.map((doc) => doc.data()),
    };
  }
  if (action === 'setStudentActive') {
    if (typeof body.active !== 'boolean') throw new RequestError(400, 'Choose an access status.');
    // Keep each step retryable. The Firestore flag closes access before an account is disabled.
    if (!body.active) await db.doc(`users/${uid}`).set({ active: false }, { merge: true });
    await auth.updateUser(uid, { disabled: !body.active });
    if (body.active) await db.doc(`users/${uid}`).set({ active: true }, { merge: true });
    else await auth.revokeRefreshTokens(uid);
    return {};
  }
  if (action === 'setEnrollment') {
    const courseId = id(body.courseId);
    if (body.remove === true) {
      await enrollments.doc(courseId).delete();
      return {};
    }
    const course = await db.doc(`courses/${courseId}`).get();
    if (!course.exists || course.data().deleted === true) throw new RequestError(404, 'Course not found.');
    const expiry = body.expiresAt;
    if (expiry != null && (!Number.isSafeInteger(expiry) || expiry <= Date.now() || expiry > 253402300799999)) {
      throw new RequestError(400, 'Choose a future expiry date.');
    }
    await enrollments.doc(courseId).set({ expiresAt: expiry == null ? null : Timestamp.fromMillis(expiry), updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    return {};
  }
  throw new RequestError(400, 'Unknown administrator operation.');
}

async function studentAction(action, body, uid, isAdmin) {
  const enrollments = db.collection(`users/${uid}/enrollments`);
  const progress = db.collection(`users/${uid}/progress`);
  if (action === 'library') {
    if (isAdmin) {
      const [catalogue, watched] = await Promise.all([
        db.collection('courses').get(), progress.orderBy('updatedAt', 'desc').limit(50).get(),
      ]);
      return { courses: catalogue.docs.filter(doc => doc.data().deleted !== true).map(courseData),
        progress: watched.docs.map(doc => doc.data()) };
    }
    const [assigned, watched] = await Promise.all([enrollments.get(), progress.orderBy('updatedAt', 'desc').limit(50).get()]);
    const refs = assigned.docs.filter((doc) => current(doc.data())).map((doc) => db.doc(`courses/${doc.id}`));
    const courses = refs.length ? (await db.getAll(...refs)).filter((doc) => visible(doc.data())).map(courseData) : [];
    const allowed = new Set(courses.map((course) => course.id));
    return { courses, progress: watched.docs.map((doc) => doc.data()).filter((item) => allowed.has(item.courseId)) };
  }

  const courseId = id(body.courseId);
  const course = db.doc(`courses/${courseId}`);
  const [record, enrollment] = await Promise.all([course.get(), enrollments.doc(courseId).get()]);
  if (!record.exists || record.data().deleted === true || (!isAdmin && !visible(record.data()))) throw new RequestError(404, 'Course unavailable.');
  const enrolled = isAdmin || current(enrollment.data());
  if (action === 'courseContent') {
    const lessonsRef = course.collection('lessons');
    const [lessons, notes, watched] = await Promise.all([
      (isAdmin ? lessonsRef : lessonsRef.where('published', '==', true)).get(),
      enrolled ? course.collection('notes').get() : null,
      enrolled ? progress.where('courseId', '==', courseId).get() : null,
    ]);
    const lessonIds = new Set(lessons.docs.map((doc) => doc.id));
    return {
      enrolled: !!enrolled,
      lessons: lessons.docs.filter((doc) => enrolled || doc.data().preview === true).map(contentData),
      notes: notes?.docs.filter((doc) => !doc.data().lessonId || lessonIds.has(doc.data().lessonId)).map(contentData) || [],
      progress: watched?.docs.map((doc) => doc.data()) || [],
    };
  }
  if (!['video', 'pdf', 'saveProgress'].includes(action)) throw new RequestError(400, 'Unknown content operation.');
  if (action !== 'video' && !enrolled) throw new RequestError(403, 'Course access required.');
  const itemId = id(body.itemId);
  const item = await course.collection(action === 'pdf' ? 'notes' : 'lessons').doc(itemId).get();
  if (!item.exists) throw new RequestError(404, 'Content unavailable.');
  const data = item.data();
  if (action === 'pdf') {
    if (data.lessonId && !isAdmin) {
      const lesson = await course.collection('lessons').doc(id(data.lessonId)).get();
      if (lesson.data()?.published !== true) throw new RequestError(404, 'Note unavailable.');
    }
  } else if (!canPlay(data, { isAdmin, enrolled })) {
    throw new RequestError(404, 'Content unavailable.');
  }
  if (action === 'saveProgress') {
    if (!Number.isSafeInteger(body.seconds) || body.seconds < 0 || body.seconds > 86400 || typeof body.completed !== 'boolean') {
      throw new RequestError(400, 'Invalid learning progress.');
    }
    const key = Buffer.from(JSON.stringify([courseId, itemId])).toString('base64url');
    const ref = progress.doc(key);
    await db.runTransaction(async (transaction) => {
      const previous = await transaction.get(ref);
      transaction.set(ref, {
        courseId, lessonId: itemId, seconds: body.seconds,
        title: data.title || 'Lesson', courseTitle: record.data().title || 'Course',
        completed: body.completed || previous.data()?.completed === true,
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
    return {};
  }
  const folder = action === 'pdf' ? 'notes' : 'videos';
  const key = data.mediaKey;
  if (!validMediaKey(key, folder)) {
    throw new RequestError(404, 'Protected media is unavailable.');
  }
  const minutes = action === 'pdf' ? 2 : 10;
  const enrollmentExpiry = !isAdmin && enrolled ? enrollment.data().expiresAt : undefined;
  const expiresAt = linkExpiry(enrollmentExpiry, minutes * 60_000);
  if (expiresAt <= Date.now()) throw new RequestError(403, 'Course access has expired.');
  if (action === 'video' && process.env.VIDEO_SIGNER_URL) {
    const signer = new URL(process.env.VIDEO_SIGNER_URL);
    const videoHost = process.env.VIDEO_PLAYBACK_HOST;
    if (signer.protocol !== 'https:' || !videoHost || !process.env.VIDEO_SIGNER_TOKEN) throw new RequestError(503, 'Video hosting is unavailable.');
    const response = await fetch(signer, {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(8000),
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${process.env.VIDEO_SIGNER_TOKEN}` },
      body: JSON.stringify({ key, expiresAt }),
    });
    if (!response.ok) throw new RequestError(503, 'Video hosting is unavailable.');
    const result = await response.json();
    if (!Number.isSafeInteger(result.expiresAt) || result.expiresAt > expiresAt || result.expiresAt <= Date.now()) {
      throw new RequestError(503, 'Video hosting is unavailable.');
    }
    const playback = new URL(result.url);
    if (playback.protocol !== 'https:' || playback.host !== videoHost || playback.username || playback.password) throw new RequestError(503, 'Video hosting is unavailable.');
    return { url: playback.toString(), expiresAt: result.expiresAt };
  }
  const bucketName = process.env.PRIVATE_MEDIA_BUCKET;
  if (!bucketName) throw new RequestError(503, 'Protected media storage is unavailable.');
  const [url] = await getStorage().bucket(bucketName).file(key).getSignedUrl({ version: 'v4', action: 'read', expires: expiresAt });
  return { url, expiresAt };
}

exports.academy = onRequest({ region: 'us-central1', invoker: 'public' }, async (request, response) => {
  response.set('Cache-Control', 'no-store');
  try {
    if (request.method !== 'POST' || !request.is('application/json')) throw new RequestError(405, 'Use a JSON POST request.');
    const token = /^Bearer (\S+)$/.exec(request.get('Authorization') || '')?.[1];
    if (!token) throw new RequestError(401, 'Sign in to continue.');
    let session;
    try {
      session = await auth.verifyIdToken(token, true);
      if (process.env.REQUIRE_APP_CHECK === 'true') {
        await getAppCheck().verifyToken(request.get('X-Firebase-AppCheck') || '');
      }
    } catch {
      throw new RequestError(401, 'Your session could not be verified.');
    }
    const profile = (await db.doc(`users/${session.uid}`).get()).data();
    const isAdmin = administratorRole(profile?.role);
    if (!activeProfile(profile)) throw new RequestError(403, 'Your account access is inactive.');
    const { action, ...body } = request.body || {};
    const adminActions = ['students', 'studentDetails', 'setStudentActive', 'setEnrollment'];
    if (adminActions.includes(action) && !isAdmin) throw new RequestError(403, 'Administrator access required.');
    const result = await (adminActions.includes(action) ? adminAction(action, body) : studentAction(action, body, session.uid, isAdmin));
    response.json(result);
  } catch (error) {
    if (!(error instanceof RequestError)) console.error('Academy request failed.', { code: error.code });
    response.status(error instanceof RequestError ? error.status : 500).json({
      error: error instanceof RequestError ? error.message : 'The service is temporarily unavailable.',
    });
  }
});
