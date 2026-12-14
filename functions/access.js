'use strict';

function activeProfile(profile) {
  return !profile || !('active' in profile) || profile.active === true;
}

function visible(course) {
  return course?.published === true && course?.active === true && course.deleted !== true;
}

function administratorRole(role) {
  return typeof role === 'string' && role.trim().toLowerCase() === 'admin';
}

function current(enrollment, now = Date.now()) {
  return !!enrollment && (enrollment.expiresAt == null || (typeof enrollment.expiresAt.toMillis === 'function' && enrollment.expiresAt.toMillis() > now));
}

function canPlay(lesson, { isAdmin, enrolled }) {
  return isAdmin || (lesson.published === true && (enrolled || lesson.preview === true));
}

function linkExpiry(expiresAt, lifetimeMs, now = Date.now()) {
  return Math.min(now + lifetimeMs, expiresAt?.toMillis() ?? Infinity);
}

function validMediaKey(key, folder) {
  return typeof key === 'string' && key.startsWith(`${folder}/`) &&
    !key.includes('\\') && !key.split('/').some((part) => !part || part === '.' || part === '..');
}

module.exports = { activeProfile, administratorRole, visible, current, canPlay, linkExpiry, validMediaKey };
