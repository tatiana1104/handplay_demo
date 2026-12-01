const {
  onDocumentCreated,
  onDocumentUpdated,
} = require('firebase-functions/v2/firestore');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const logger = require('firebase-functions/logger');

const db = getFirestore();
const messaging = getMessaging();
const publicTopic = 'all_users';
const deviceBatchSize = 500;

function text(value) {
  return value == null ? '' : String(value).trim();
}

function teamIds(match) {
  return [
    match.homeTeam,
    match.homeTeamId,
    match.local,
    match.awayTeam,
    match.awayTeamId,
    match.visitante,
  ].map(text).filter(Boolean);
}

function matchLabel(match) {
  const home = text(match.homeTeamName || match.homeTeam || match.local) || 'Equipo local';
  const away = text(match.awayTeamName || match.awayTeam || match.visitante) || 'Equipo visitante';
  return `${home} vs ${away}`;
}

function matchDetails(match) {
  const parts = [];
  const rawDate = match.date;
  const date = rawDate && typeof rawDate.toDate === 'function'
    ? rawDate.toDate()
    : (rawDate ? new Date(rawDate) : null);
  if (date && !Number.isNaN(date.getTime())) {
    parts.push(date.toLocaleString('es-CO', {
      dateStyle: 'medium',
      timeStyle: 'short',
      timeZone: 'America/Bogota',
    }));
  }
  if (text(match.venue)) parts.push(text(match.venue));
  if (match.jornada != null || match.round != null) {
    parts.push(`Jornada ${text(match.jornada ?? match.round)}`);
  }
  return parts.join(' · ');
}

function stringIds(values) {
  const ids = new Set();
  for (const value of values) {
    if (Array.isArray(value)) {
      for (const item of value) if (text(item)) ids.add(text(item));
    } else if (text(value)) {
      ids.add(text(value));
    }
  }
  return [...ids];
}

async function findTeamRecipients(tournamentId, match) {
  const ids = [...new Set(teamIds(match))];
  if (ids.length === 0) return new Set();

  const tournament = db.collection('tournaments').doc(tournamentId);
  const snapshots = await Promise.all(ids.flatMap((id) => [
    tournament.collection('registrations').doc(id).get(),
    tournament.collection('teams').doc(id).get(),
  ]));
  const recipients = new Set();
  const playerDocuments = new Set();

  for (const snapshot of snapshots) {
    if (!snapshot.exists) continue;
    const team = snapshot.data();
    if (text(team.coachUid)) recipients.add(text(team.coachUid));
    for (const player of Array.isArray(team.players) ? team.players : []) {
      if (!player || typeof player !== 'object') continue;
      const uid = text(player.uid || player.userId || player.playerId);
      const document = text(player.document || player.documentNumber);
      if (uid) recipients.add(uid);
      if (document) playerDocuments.add(document);
    }
  }

  const documents = [...playerDocuments];
  for (let offset = 0; offset < documents.length; offset += 30) {
    const batch = documents.slice(offset, offset + 30);
    for (const collectionName of ['users', 'profile_directory']) {
      for (const field of ['document', 'documentNumber']) {
        const matches = await db.collection(collectionName)
          .where(field, 'in', batch)
          .get();
        for (const profile of matches.docs) {
          const uid = text(profile.data().uid) || profile.id;
          if (uid) recipients.add(uid);
        }
      }
    }
  }
  return recipients;
}

async function resolveUserIds(identifiers) {
  const ids = [...new Set(identifiers.map(text).filter(Boolean))];
  const recipients = new Set(ids);
  for (let offset = 0; offset < ids.length; offset += 30) {
    const batch = ids.slice(offset, offset + 30);
    const profiles = await db.collection('users')
      .where('uid', 'in', batch)
      .get();
    for (const profile of profiles.docs) {
      recipients.add(text(profile.data().uid) || profile.id);
    }
  }
  return recipients;
}

async function sendToUsers(userIds, notification, data) {
  const uniqueIds = [...new Set([...userIds].map(text).filter(Boolean))];
  const tokenSnapshots = await Promise.all(uniqueIds.map((uid) =>
    db.collection('users').doc(uid).collection('devices').get()));
  const tokenDocuments = tokenSnapshots.flatMap((snapshot) => snapshot.docs);
  const tokenToDocuments = new Map();
  for (const document of tokenDocuments) {
    const token = text(document.data().token);
    if (!token) continue;
    const references = tokenToDocuments.get(token) || [];
    references.push(document.ref);
    tokenToDocuments.set(token, references);
  }

  const tokens = [...tokenToDocuments.keys()];
  for (let offset = 0; offset < tokens.length; offset += deviceBatchSize) {
    const batchTokens = tokens.slice(offset, offset + deviceBatchSize);
    const response = await messaging.sendEachForMulticast({
      tokens: batchTokens,
      notification,
      data,
    });
    const staleReferences = [];
    response.responses.forEach((result, index) => {
      if (result.success) return;
      const code = result.error?.code || '';
      if (code === 'messaging/registration-token-not-registered'
        || code === 'messaging/invalid-registration-token') {
        staleReferences.push(...(tokenToDocuments.get(batchTokens[index]) || []));
      } else {
        logger.warn('Failed to send a targeted notification', { code });
      }
    });
    for (let start = 0; start < staleReferences.length; start += 500) {
      const writeBatch = db.batch();
      staleReferences.slice(start, start + 500).forEach((reference) => writeBatch.delete(reference));
      await writeBatch.commit();
    }
  }
}

async function broadcast(notification, data) {
  await messaging.send({
    topic: publicTopic,
    notification,
    data,
  });
}

async function runOnce(event, kind, callback) {
  const reference = db.collection('notification_dispatches')
    .doc(`${kind}_${event.id}`);
  const claimed = await db.runTransaction(async (transaction) => {
    const current = await transaction.get(reference);
    if (current.exists && current.data().status === 'sent') return false;
    const lease = current.data()?.leaseUntil?.toMillis?.() || 0;
    if (current.exists && current.data().status === 'sending' && lease > Date.now()) return false;
    transaction.set(reference, {
      status: 'sending',
      leaseUntil: new Date(Date.now() + 60_000),
      updatedAt: new Date(),
    });
    return true;
  });
  if (!claimed) return;

  try {
    await callback();
    await reference.update({ status: 'sent', updatedAt: new Date() });
  } catch (error) {
    await reference.update({ status: 'failed', updatedAt: new Date() });
    throw error;
  }
}

function officialAssignments(match) {
  const assignments = [];
  const fields = [
    ['refereeOne', 'Árbitro de campo 1'],
    ['refereeTwo', 'Árbitro de campo 2'],
    ['timekeeper', 'Cronometrador de mesa'],
    ['scorer', 'Anotador de mesa'],
  ];
  for (const [field, role] of fields) {
    const ids = stringIds([match[field], match[`${field}Ids`]]);
    if (ids.length) assignments.push({ field, role, ids });
  }
  return assignments;
}

async function notifyAssignedOfficials(tournamentId, match, event, previous = {}) {
  const priorByField = new Map(
    officialAssignments(previous).map((assignment) => [assignment.field, new Set(assignment.ids)]),
  );
  const newlyAssigned = officialAssignments(match).filter((assignment) => {
    const previousIds = priorByField.get(assignment.field) || new Set();
    assignment.ids = assignment.ids.filter((id) => !previousIds.has(id));
    return assignment.ids.length > 0;
  });
  if (newlyAssigned.length === 0) return;

  const identifiers = newlyAssigned.flatMap((assignment) => assignment.ids);
  const recipients = await resolveUserIds(identifiers);
  const detail = matchDetails(match);
  await sendToUsers(recipients, {
    title: 'Asignación para un próximo partido',
    body: `${matchLabel(match)}${detail ? ` · ${detail}` : ''}`,
  }, {
    type: 'official_assignment',
    tournamentId,
    matchId: event.params.matchId,
  });
}

function scheduleChanged(before, after) {
  const fields = [
    'date', 'venue', 'jornada', 'round', 'homeTeam', 'homeTeamId',
    'awayTeam', 'awayTeamId', 'leg',
  ];
  return fields.some((field) => {
    const first = before[field];
    const second = after[field];
    if (first && second && typeof first.isEqual === 'function') {
      return !first.isEqual(second);
    }
    return JSON.stringify(first ?? null) !== JSON.stringify(second ?? null);
  });
}

exports.notifyMatchCreated = onDocumentCreated(
  {
    document: 'tournaments/{tournamentId}/matches/{matchId}',
    retry: true,
  },
  async (event) => {
    const match = event.data?.data();
    if (!match) return;

    await runOnce(event, 'match_created', async () => {
      const tournamentId = event.params.tournamentId;
      const recipients = await findTeamRecipients(tournamentId, match);
      const detail = matchDetails(match);
      await sendToUsers(recipients, {
        title: 'Nuevo partido programado',
        body: `${matchLabel(match)}${detail ? ` · ${detail}` : ''}`,
      }, {
        type: 'match_scheduled',
        tournamentId,
        matchId: event.params.matchId,
      });
      await notifyAssignedOfficials(tournamentId, match, event);
    });
  },
);

exports.notifyMatchUpdates = onDocumentUpdated(
  {
    document: 'tournaments/{tournamentId}/matches/{matchId}',
    retry: true,
  },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;

    await runOnce(event, 'match_updated', async () => {
      const tournamentId = event.params.tournamentId;
      if (scheduleChanged(before, after)) {
        const recipients = await findTeamRecipients(tournamentId, after);
        const detail = matchDetails(after);
        await sendToUsers(recipients, {
          title: 'Partido actualizado',
          body: `${matchLabel(after)}${detail ? ` · ${detail}` : ''}`,
        }, {
          type: 'match_updated',
          tournamentId,
          matchId: event.params.matchId,
        });
      }
      await notifyAssignedOfficials(tournamentId, after, event, before);
    });
  },
);

exports.notifyMatchFinished = onDocumentUpdated(
  {
    document: 'tournaments/{tournamentId}/matches/{matchId}',
    retry: true,
  },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || before.status === 'finished' || after.status !== 'finished') {
      return;
    }
    await runOnce(event, 'match_finished', async () => {
      const home = text(after.homeTeamName || after.homeTeam || after.local) || 'Local';
      const away = text(after.awayTeamName || after.awayTeam || after.visitante) || 'Visitante';
      const homeScore = Number(after.finalHomeScore ?? after.homeScore ?? 0);
      const awayScore = Number(after.finalAwayScore ?? after.awayScore ?? 0);
      await broadcast({
        title: 'Partido finalizado',
        body: `${home} ${homeScore} - ${awayScore} ${away}. Resultado y goleadores actualizados.`,
      }, {
        type: 'match_finished',
        tournamentId: event.params.tournamentId,
        matchId: event.params.matchId,
      });
    });
  },
);

exports.notifyStandingsUpdated = onDocumentUpdated(
  {
    document: 'tournaments/{tournamentId}/matches/{matchId}',
    retry: true,
  },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after
      || before.standingsUpdateStatus === 'updated'
      || after.standingsUpdateStatus !== 'updated') {
      return;
    }
    await runOnce(event, 'standings_updated', async () => {
      await broadcast({
        title: 'Tabla de posiciones actualizada',
        body: 'Se actualizaron las posiciones del torneo tras finalizar un partido.',
      }, {
        type: 'standings_updated',
        tournamentId: event.params.tournamentId,
        matchId: event.params.matchId,
      });
    });
  },
);
