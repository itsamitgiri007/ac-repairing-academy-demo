'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const { visible, current, canPlay, linkExpiry, validMediaKey } = require('./access');
test('only an explicit administrator role qualifies', () => {
  const { administratorRole } = require('./access');
  assert.equal(administratorRole(' ADMIN '), true);
  for (const role of [undefined, true, 'student', 'administrator', ['admin']]) {
    assert.equal(administratorRole(role), false);
  }
});
test('missing expiry is optional and malformed expiry denies access', () => {
  assert.equal(current({}), true);
  for (const expiresAt of [0, false, 'yesterday', {}]) assert.equal(current({ expiresAt }), false);
});
const timestamp = (value) => ({ toMillis: () => value });

test('student catalogue includes only explicitly active, published, non-archived courses', () => {
  assert.equal(visible({ published: true, active: true }), true);
  assert.equal(visible({ published: true }), false);
  assert.equal(visible({ published: true, active: false }), false);
  assert.equal(visible({ published: true, active: true, deleted: true }), false);
});

test('enrolment expires at the exact timestamp', () => {
  assert.equal(current(undefined, 1000), false);
  assert.equal(current({ expiresAt: null }, 1000), true);
  assert.equal(current({ expiresAt: timestamp(1000) }, 1000), false);
  assert.equal(current({ expiresAt: timestamp(1001) }, 1000), true);
});

test('a student without an enrolment has access only to published previews', () => {
  const student = { isAdmin: false, enrolled: false };
  assert.equal(canPlay({ published: true }, student), false);
  assert.equal(canPlay({ published: false, preview: true }, student), false);
  assert.equal(canPlay({ published: true, preview: true }, student), true);
  assert.equal(canPlay({ published: true }, { ...student, enrolled: true }), true);
  assert.equal(canPlay({ published: false }, { ...student, enrolled: true }), false);
  assert.equal(canPlay({ published: false }, { ...student, isAdmin: true }), true);
});

test('temporary links cannot outlive the enrolment', () => {
  assert.equal(linkExpiry(timestamp(1500), 1000, 1000), 1500);
  assert.equal(linkExpiry(timestamp(3000), 1000, 1000), 2000);
  assert.equal(linkExpiry(undefined, 1000, 1000), 2000);
});

test('media keys are bound to the expected private folder', () => {
  assert.equal(validMediaKey('notes/course/intro.pdf', 'notes'), true);
  assert.equal(validMediaKey('videos/course/intro.mp4', 'notes'), false);
  assert.equal(validMediaKey('notes/../videos/intro.mp4', 'notes'), false);
  assert.equal(validMediaKey('https://sample.test/note.pdf', 'notes'), false);
});
