import assert from 'node:assert/strict';
import { test } from 'node:test';

const host = process.env.FIRESTORE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT || 'demo-songie';
const root = `projects/${project}/databases/(default)/documents`;
const baseUrl = `http://${host}/v1/${root}`;

function token(uid) {
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    sub: uid,
    user_id: uid,
    aud: project,
    iss: `https://securetoken.google.com/${project}`,
    iat: 1700000000,
    exp: 4102444800,
  })}.`;
}

async function commit(uid, writes) {
  const response = await fetch(`${baseUrl}:commit`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${uid === 'admin-bypass' ? 'owner' : token(uid)}`,
    },
    body: JSON.stringify({ writes }),
  });
  return { status: response.status, body: await response.text() };
}

function seedDocument(path, values) {
  const fields = Object.fromEntries(Object.entries(values).map(([key, value]) => {
    if (typeof value === 'string') return [key, { stringValue: value }];
    if (typeof value === 'boolean') return [key, { booleanValue: value }];
    throw new Error(`Unsupported seed field ${key}`);
  }));
  return { update: { name: `${root}/${path}`, fields } };
}

function preferenceWrite(memberUid, songId, rating, hidden, exists = false) {
  return {
    update: {
      name: `${root}/members/${memberUid}/songPreferences/${songId}`,
      fields: {
        rating: rating === null ? { nullValue: null } : { integerValue: String(rating) },
        hidden: { booleanValue: hidden },
      },
    },
    updateTransforms: [
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
    currentDocument: { exists },
  };
}

test('song preferences are private to the owning member and validate ratings', { skip: !host }, async () => {
  const seeded = await commit('admin-bypass', [
    seedDocument('members/alice', { role: 'none', active: false }),
    seedDocument('members/bob', { role: 'none', active: false }),
    seedDocument('songs/song-one', { title: 'Song One', published: true, visibility: 'public' }),
    seedDocument('songs/secret-song', { title: 'Secret Song', published: true, visibility: 'private' }),
  ]);
  assert.equal(seeded.status, 200, seeded.body);

  let result = await commit('alice', [
    preferenceWrite('alice', 'song-one', 5, true, false),
  ]);
  assert.equal(result.status, 200, result.body);

  result = await commit('bob', [
    preferenceWrite('alice', 'song-one', 4, false, true),
  ]);
  assert.equal(result.status, 403, result.body);

  result = await commit('alice', [
    preferenceWrite('alice', 'song-one', 6, false, true),
  ]);
  assert.equal(result.status, 403, result.body);

  result = await commit('alice', [
    preferenceWrite('alice', 'secret-song', 5, false, false),
  ]);
  assert.equal(result.status, 403, result.body);

  result = await commit('alice', [
    { delete: `${root}/members/alice/songPreferences/song-one` },
  ]);
  assert.equal(result.status, 200, result.body);
});
