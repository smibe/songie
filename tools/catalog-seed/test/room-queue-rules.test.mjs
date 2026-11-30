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

function fields(values) {
  return Object.fromEntries(Object.entries(values).map(([key, value]) => {
    if (typeof value === 'string') return [key, { stringValue: value }];
    if (typeof value === 'boolean') return [key, { booleanValue: value }];
    if (Array.isArray(value)) {
      return [key, { arrayValue: { values: value.map((item) => ({ stringValue: item })) } }];
    }
    throw new Error(`Unsupported field ${key}`);
  }));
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

function update(path, values, fieldPaths) {
  return {
    update: { name: `${root}/${path}`, fields: fields(values) },
    ...(fieldPaths ? { updateMask: { fieldPaths } } : {}),
  };
}

test('room queue rules enforce participant votes and owner controls', { skip: !host }, async () => {
  const room = 'TEST2345';
  const queue = `rooms/${room}/queue/song-one`;
  const seeded = await commit('admin-bypass', [
    update('members/owner-user', { active: true, role: 'admin', displayName: 'Owner' }),
    update('members/member-user', { active: true, role: 'friend', displayName: 'Member' }),
    update('members/other-user', { active: true, role: 'friend', displayName: 'Other' }),
    update(`rooms/${room}`, { status: 'active', ownerUid: 'owner-user', participantUids: ['owner-user', 'member-user'] }),
    update('songs/song-one', { published: true, visibility: 'friends', title: 'Song One', artist: 'Artist' }),
    update('songs/private-song', { published: true, visibility: 'private' }),
  ]);
  assert.equal(seeded.status, 200, seeded.body);

  function createEntry(path, uid, name) {
    return {
      ...update(path, { requestedByUid: uid, requestedByName: name, voterUids: [] }),
      currentDocument: { exists: false },
      updateTransforms: [
        { fieldPath: 'requestedAt', setToServerValue: 'REQUEST_TIME' },
        { fieldPath: 'position', setToServerValue: 'REQUEST_TIME' },
      ],
    };
  }

  let result = await commit('member-user', [createEntry(queue, 'member-user', 'Member')]);
  assert.equal(result.status, 200, result.body);
  result = await commit('other-user', [createEntry(`rooms/${room}/queue/private-song`, 'other-user', 'Other')]);
  assert.equal(result.status, 403, result.body);
  result = await commit('member-user', [createEntry(`rooms/${room}/queue/private-song`, 'member-user', 'Member')]);
  assert.equal(result.status, 403, result.body);

  result = await commit('member-user', [update(queue, { voterUids: ['member-user'] }, ['voterUids'])]);
  assert.equal(result.status, 200, result.body);
  result = await commit('member-user', [update(queue, { voterUids: ['member-user', 'owner-user'] }, ['voterUids'])]);
  assert.equal(result.status, 403, result.body);
  result = await commit('member-user', [update(queue, { voterUids: ['member-user', 'member-user'] }, ['voterUids'])]);
  assert.equal(result.status, 403, result.body);
  result = await commit('member-user', [update(queue, { voterUids: [] }, ['voterUids'])]);
  assert.equal(result.status, 200, result.body);

  const position = {
    update: { name: `${root}/${queue}`, fields: { position: { timestampValue: '2026-11-27T12:00:00Z' } } },
    updateMask: { fieldPaths: ['position'] },
  };
  result = await commit('member-user', [position]);
  assert.equal(result.status, 403, result.body);
  result = await commit('owner-user', [position]);
  assert.equal(result.status, 200, result.body);
  result = await commit('member-user', [{ delete: `${root}/${queue}` }]);
  assert.equal(result.status, 403, result.body);

  const selectSong = {
    ...update(`rooms/${room}`, {
      currentSongId: 'song-one',
      currentSongTitle: 'Song One',
      currentSongArtist: 'Artist',
      selectedByUid: 'owner-user',
      selectedByName: 'Owner',
    }, ['currentSongId', 'currentSongTitle', 'currentSongArtist', 'selectedByUid', 'selectedByName']),
    updateTransforms: [
      { fieldPath: 'selectedAt', setToServerValue: 'REQUEST_TIME' },
      { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
    ],
  };
  result = await commit('owner-user', [selectSong, { delete: `${root}/${queue}` }]);
  assert.equal(result.status, 200, result.body);
});