const {
  onDocumentCreated,
  onDocumentUpdated,
} = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const {
  getFirestore,
  FieldValue,
} = require('firebase-admin/firestore');
const logger = require('firebase-functions/logger');

initializeApp();

const db = getFirestore();

Object.assign(exports, require('./notifications'));

const leagueRoles = new Set(['jugador', 'entrenador', 'arbitro']);
const leagueRoleAliases = new Map([
  ['player', 'jugador'],
  ['coach', 'entrenador'],
  ['referee', 'arbitro'],
  ['árbitro', 'arbitro'],
]);
const linkedProfileFields = [
  'document',
  'documentNumber',
  'email',
  'displayName',
  'phone',
  'accreditation',
  'category',
  'nivel',
  'shirtNumber',
  'position',
  'teamName',
  'clubName',
  'coachName',
  'coachDocument',
  'coachEmail',
  'assistantName',
  'assistantDocument',
  'assistantEmail',
  'representativeName',
  'representativeDocument',
  'representativeEmail',
  'experience',
  'specialty',
  'certifications',
];

function normalizeLeagueRole(role) {
  const normalized = String(role).trim().toLowerCase();
  return leagueRoleAliases.get(normalized) || normalized;
}

function firstNonEmptyText(...values) {
  for (const value of values) {
    const text = value == null ? '' : String(value).trim();
    if (text) return text;
  }
  return '';
}

function profileDocument(profile) {
  return firstNonEmptyText(
    profile.document,
    profile.documentNumber,
    profile.numeroDocumento,
    profile.cedula,
  );
}

function isLeagueProfile(profile) {
  const roles = [
    ...(Array.isArray(profile.roles) ? profile.roles : []),
    profile.role,
    profile.rol,
  ];
  return profile.leagueReferee === true
    || profile.coachRegistrations != null
    || profile.playerRegistrations != null
    || roles.some((role) => leagueRoles.has(normalizeLeagueRole(role)));
}

async function applyLeagueProfiles(uid, profiles, { syncRoles = true } = {}) {
  if (profiles.length === 0) return;

  const userRef = db.collection('users').doc(uid);
  const userSnapshot = await userRef.get();
  if (!userSnapshot.exists) return;

  const userData = userSnapshot.data() || {};
  const roles = new Set(
    (Array.isArray(userData.roles) ? userData.roles : [])
      .map((role) => String(role).trim().toLowerCase())
      .filter(Boolean),
  );
  const updates = {};

  for (const profile of profiles) {
    if (syncRoles) {
      for (const role of [
        ...(Array.isArray(profile.roles) ? profile.roles : []),
        profile.role,
        profile.rol,
      ]) {
        if (role == null) continue;
        const normalizedRole = normalizeLeagueRole(role);
        if (leagueRoles.has(normalizedRole)) roles.add(normalizedRole);
      }
    }

    for (const field of linkedProfileFields) {
      const value = field === 'displayName'
        ? firstNonEmptyText(profile.displayName, profile.name, profile.nombre)
        : field === 'phone'
          ? firstNonEmptyText(profile.phone, profile.telefono)
          : field === 'email'
            ? firstNonEmptyText(profile.email, profile.correo)
            : field === 'document'
              ? firstNonEmptyText(profile.document, profile.documentNumber)
              : field === 'documentNumber'
                ? firstNonEmptyText(profile.documentNumber, profile.document)
                : profile[field];
      if (field === 'certifications' && Array.isArray(value)) {
        const currentValue = updates[field] ?? userData[field];
        updates[field] = Array.from(new Set([
          ...(Array.isArray(currentValue) ? currentValue : []),
          ...value,
        ]));
        continue;
      }
      if (
        value == null
        || (typeof value === 'string' && value.trim().length === 0)
      ) {
        continue;
      }

      const currentValue = updates[field] ?? userData[field];
      const leagueOwnedField = field === 'accreditation' || field === 'nivel';
      if (
        leagueOwnedField
        || currentValue == null
        || (typeof currentValue === 'string' && currentValue.trim().length === 0)
      ) {
        updates[field] = value;
      }
    }

    for (const field of ['coachRegistrations', 'playerRegistrations']) {
      if (profile[field] == null) continue;
      updates[field] = {
        ...(userData[field] || {}),
        ...(updates[field] || {}),
        ...profile[field],
      };
    }
    if (syncRoles && profile.profileCompletedByRole != null) {
      updates.profileCompletedByRole = {
        ...(userData.profileCompletedByRole || {}),
        ...(updates.profileCompletedByRole || {}),
        ...profile.profileCompletedByRole,
      };
    }
  }

  if (syncRoles && roles.size > 0) updates.roles = Array.from(roles).sort();
  if (Object.keys(updates).length === 0) return;

  await userRef.set({
    ...updates,
    uid,
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
}

async function findLeagueProfiles(document) {
  const directory = db.collection('profile_directory');
  const results = await Promise.all([
    directory.where('document', '==', document).get(),
    directory.where('documentNumber', '==', document).get(),
    directory.where('numeroDocumento', '==', document).get(),
    directory.where('cedula', '==', document).get(),
    directory.doc(`document_${document.replaceAll('/', '_')}`).get(),
  ]);
  const profiles = new Map();
  for (const result of results) {
    if (result.docs) {
      for (const profile of result.docs) {
        profiles.set(profile.id, { id: profile.id, data: profile.data() });
      }
    } else if (result.exists) {
      profiles.set(result.id, { id: result.id, data: result.data() });
    }
  }
  return Array.from(profiles.values()).filter(({ data }) =>
    isLeagueProfile(data));
}

async function syncLeagueProfilesToAccount(uid, document) {
  if (!document) return;
  const profiles = await findLeagueProfiles(document);
  const eligible = profiles.filter(({ data }) => {
    const approvedUid = firstNonEmptyText(data.approvedUid);
    return !approvedUid || approvedUid === uid;
  });
  const pendingApproval = eligible.filter(
    ({ data }) => !firstNonEmptyText(data.approvedUid),
  );
  const approved = eligible.filter(({ data }) => data.approvedUid === uid);

  await applyLeagueProfiles(
    uid,
    pendingApproval.map(({ data }) => data),
    { syncRoles: false },
  );
  await syncLinkedAccount(uid, approved);
}

const matchOfficialFields = [
  'refereeId',
  'refereeOne',
  'refereeTwo',
  'timekeeper',
  'scorer',
];

async function syncAssignedMatchAliases(uid, aliases) {
  const legacyAliases = Array.from(new Set(aliases.filter(Boolean)));
  if (legacyAliases.length === 0) return;

  const matches = db.collectionGroup('matches');
  const snapshots = await Promise.all(
    legacyAliases.flatMap((alias) => [
      matches.where('officialIds', 'array-contains', alias).get(),
      ...matchOfficialFields.flatMap((field) => [
        matches.where(field, '==', alias).get(),
        matches.where(`${field}Ids`, 'array-contains', alias).get(),
      ]),
    ]),
  );
  const matchingMatches = new Map();
  for (const snapshot of snapshots) {
    for (const match of snapshot.docs) matchingMatches.set(match.ref.path, match);
  }

  const updates = [];
  for (const match of matchingMatches.values()) {
    const data = match.data();
    const assignedFields = matchOfficialFields.filter((field) => {
      const ids = Array.isArray(data[`${field}Ids`])
        ? data[`${field}Ids`].map(String)
        : [];
      return legacyAliases.includes(String(data[field] || ''))
        || ids.some((id) => legacyAliases.includes(id));
    });
    const officialIds = Array.isArray(data.officialIds)
      ? data.officialIds.map(String)
      : [];
    const update = {};
    for (const field of assignedFields) {
      update[`${field}Ids`] = FieldValue.arrayUnion(uid);
    }
    if (
      assignedFields.length > 0
      || officialIds.some((id) => legacyAliases.includes(id))
    ) {
      update.officialIds = FieldValue.arrayUnion(uid);
    }
    if (Object.keys(update).length > 0) updates.push({ ref: match.ref, update });
  }

  for (let offset = 0; offset < updates.length; offset += 450) {
    const batch = db.batch();
    for (const item of updates.slice(offset, offset + 450)) {
      batch.update(item.ref, item.update);
    }
    await batch.commit();
  }
}

async function syncLinkedAccount(uid, profiles) {
  if (profiles.length === 0) return;
  const profileData = profiles.map(({ data }) => data);
  await applyLeagueProfiles(uid, profileData);
  const aliases = [uid];
  for (const profile of profiles) {
    aliases.push(profile.id, profile.data.uid, profile.data.userId);
    if (profile.data.uid !== uid) {
      await db.collection('profile_directory').doc(profile.id).set({
        uid,
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    }
  }
  await syncAssignedMatchAliases(uid, aliases);
}

exports.syncLeagueProfilesOnAccountCreated = onDocumentCreated(
  'users/{uid}',
  async (event) => {
    const user = event.data?.data();
    const document = profileDocument(user || {});
    if (document) {
      await syncLeagueProfilesToAccount(event.params.uid, document);
    }
  },
);

exports.syncLeagueProfilesOnAccountDocumentAdded = onDocumentUpdated(
  'users/{uid}',
  async (event) => {
    const before = profileDocument(event.data?.before.data() || {});
    const after = profileDocument(event.data?.after.data() || {});
    if (!after || after === before) return;
    await syncLeagueProfilesToAccount(event.params.uid, after);
  },
);

async function syncLeagueProfileDirectoryEntry(profile, profileId) {
  if (!profile || !isLeagueProfile(profile)) return;
  const document = profileDocument(profile);
  const uid = firstNonEmptyText(profile.approvedUid);
  if (!document || !uid) return;

  try {
    await getAuth().getUser(uid);
  } catch (error) {
    if (error.code === 'auth/user-not-found') return;
    throw error;
  }

  const account = await db.collection('users').doc(uid).get();
  if (!account.exists || profileDocument(account.data() || {}) !== document) return;

  await syncLinkedAccount(uid, [{
    id: profileId,
    data: profile,
  }]);
}

exports.syncLeagueProfileOnDirectoryCreated = onDocumentCreated(
  'profile_directory/{profileId}',
  async (event) => syncLeagueProfileDirectoryEntry(
    event.data?.data(),
    event.params.profileId,
  ),
);

exports.syncLeagueProfileOnDirectoryUpdated = onDocumentUpdated(
  'profile_directory/{profileId}',
  async (event) => syncLeagueProfileDirectoryEntry(
    event.data?.after.data(),
    event.params.profileId,
  ),
);

function makePublicTeamSummary(registration, registrationId) {
  const players = Array.isArray(registration.players) ? registration.players : [];
  return {
    registrationId,
    teamName: String(registration.teamName || ''),
    clubName: String(registration.clubName || ''),
    clubs: Array.isArray(registration.clubs) ? registration.clubs : [],
    category: registration.category || null,
    uniformColor: registration.uniformColor || null,
    playerCount: players.length,
    players: players.map((player) => ({
      ...(player.name != null ? { name: player.name } : {}),
      ...(player.number != null ? { number: player.number } : {}),
      ...(player.position != null ? { position: player.position } : {}),
      ...(player.gender != null ? { gender: player.gender } : {}),
      ...(player.club != null ? { club: player.club } : {}),
    })),
    status: 'approved',
    updatedAt: FieldValue.serverTimestamp(),
  };
}

/**
 * Creates the coach account after a public team registration and queues the
 * password setup email for the Firebase Trigger Email extension.
 */
exports.createCoachFromRegistration = onDocumentCreated(
  'tournaments/{tournamentId}/registrations/{registrationId}',
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const registration = snapshot.data();
    const email = String(registration.coachEmail || '').trim().toLowerCase();
    const coachName = String(registration.coachName || '').trim();

    if (!email || !coachName) {
      await snapshot.ref.update({
        accountStatus: 'error',
        accountError: 'coachEmail y coachName son obligatorios',
      });
      return;
    }

    const auth = getAuth();
    let user;
    let createdCoachAccount = false;
    try {
      user = await auth.getUserByEmail(email);
    } catch (error) {
      if (error.code !== 'auth/user-not-found') throw error;
      user = await auth.createUser({ email, displayName: coachName });
      createdCoachAccount = true;
    }

    const currentClaims = (await auth.getUser(user.uid)).customClaims || {};
    const currentRoles = new Set([
      ...(Array.isArray(currentClaims.roles) ? currentClaims.roles : []),
      ...(typeof currentClaims.rol === 'string' ? [currentClaims.rol] : []),
    ].map((role) => String(role).trim().toLowerCase()));
    const isCoachAccount = createdCoachAccount || currentRoles.has('entrenador') || currentRoles.has('coach');
    let accountStatus = isCoachAccount ? 'created' : 'needs_admin_review';

    if (createdCoachAccount) {
      const roles = Array.from(new Set([...currentRoles, 'entrenador']));
      await auth.setCustomUserClaims(user.uid, { ...currentClaims, roles, rol: 'entrenador' });
      await db.collection('users').doc(user.uid).set({
        uid: user.uid,
        email,
        displayName: coachName,
        nombre: coachName,
        roles,
        rol: 'entrenador',
        estado: 'activo',
        updatedAt: FieldValue.serverTimestamp(),
      }, { merge: true });

      const actionCodeSettings = {
        url: 'https://handplaydemo.web.app/login',
        handleCodeInApp: false,
      };
      const resetLink = await auth.generatePasswordResetLink(email, actionCodeSettings);
      const mailRef = db.collection('mail').doc(`coach-${snapshot.id}`);
      await mailRef.set({
        to: email,
        message: {
          subject: 'Activa tu cuenta de entrenador en HandPlay',
          text: `Hola ${coachName}, configura tu contraseña en este enlace: ${resetLink}`,
          html: `<p>Hola ${coachName},</p><p>Configura tu contraseña para acceder a HandPlay:</p><p><a href="${resetLink}">Configurar contraseña</a></p>`,
        },
        createdAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    } else if (isCoachAccount) {
      accountStatus = 'linked_existing_coach';
    }

    const teamRef = db
      .collection('tournaments')
      .doc(event.params.tournamentId)
      .collection('teams')
      .doc(snapshot.id);

    await teamRef.set({
      id: snapshot.id,
      tournamentId: event.params.tournamentId,
      registrationId: snapshot.id,
      name: String(registration.teamName || '').trim(),
      clubName: String(registration.clubName || '').trim(),
      category: registration.category || null,
      uniformColor: registration.uniformColor || null,
      ...(isCoachAccount ? { coachUid: user.uid } : {}),
      coachName,
      coachEmail: email,
      players: Array.isArray(registration.players) ? registration.players : [],
      playerCount: Array.isArray(registration.players) ? registration.players.length : 0,
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });

    await snapshot.ref.update({
      ...(isCoachAccount ? { coachUid: user.uid } : {}),
      teamId: snapshot.id,
      accountStatus,
      accountUpdatedAt: FieldValue.serverTimestamp(),
    });
  },
);

exports.syncPublicTeamSummary = onDocumentUpdated(
  'tournaments/{tournamentId}/registrations/{registrationId}',
  async (event) => {
    const registration = event.data?.after.data();
    if (!registration) return;

    const publicTeamRef = db
      .collection('tournaments')
      .doc(event.params.tournamentId)
      .collection('public_teams')
      .doc(event.params.registrationId);

    if (registration.status !== 'approved') {
      if (event.data.before.data()?.status === 'approved') {
        await publicTeamRef.delete();
      }
      return;
    }

    await publicTeamRef.set(
      makePublicTeamSummary(registration, event.params.registrationId),
      { merge: true },
    );
  },
);

exports.activateTournamentWhenMatchFinishes = onDocumentUpdated(
  'tournaments/{tournamentId}/matches/{matchId}',
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || before.status === 'finished' || after.status !== 'finished') {
      return;
    }
    const matchRef = event.data.after.ref;
    const tournamentRef = db.collection('tournaments').doc(event.params.tournamentId);
    await db.runTransaction(async (transaction) => {
      const currentMatch = await transaction.get(matchRef);
      const match = currentMatch.data();
      if (!match || match.status !== 'finished' || match.standingsAppliedAt) return;

      const tournament = await transaction.get(tournamentRef);
      const homeId = String(match.homeTeam || match.homeTeamId || match.local || '').trim();
      const awayId = String(match.awayTeam || match.awayTeamId || match.visitante || '').trim();
      const homeRef = tournamentRef.collection('registrations').doc(homeId);
      const awayRef = tournamentRef.collection('registrations').doc(awayId);
      const canUpdateStandings = homeId && awayId && homeId !== awayId;
      const homeSnapshot = canUpdateStandings ? await transaction.get(homeRef) : null;
      const awaySnapshot = canUpdateStandings ? await transaction.get(awayRef) : null;

      if (homeSnapshot?.exists && awaySnapshot?.exists
        && homeSnapshot.data().status === 'approved'
        && awaySnapshot.data().status === 'approved') {
        const home = homeSnapshot.data();
        const away = awaySnapshot.data();
        const homeScore = Number(match.finalHomeScore ?? match.homeScore ?? 0);
        const awayScore = Number(match.finalAwayScore ?? match.awayScore ?? 0);
        const draw = homeScore === awayScore;
        const makeStats = (current, scoreFor, scoreAgainst, win) => {
          const points = (Number(current.points) || 0) + (win ? 3 : draw ? 1 : 0);
          const played = (Number(current.played) || 0) + 1;
          const wins = (Number(current.wins) || 0) + (win ? 1 : 0);
          const draws = (Number(current.draws) || 0) + (draw ? 1 : 0);
          const losses = (Number(current.losses) || 0) + (!win && !draw ? 1 : 0);
          const goalsFor = (Number(current.goalsFor) || 0) + scoreFor;
          const goalsAgainst = (Number(current.goalsAgainst) || 0) + scoreAgainst;
          return {
            points, played, wins, draws, losses, goalsFor, goalsAgainst,
            pts: points, pj: played, pg: wins, pe: draws, pp: losses,
            gf: goalsFor, gc: goalsAgainst,
          };
        };
        const homeStats = makeStats(home, homeScore, awayScore, homeScore > awayScore);
        const awayStats = makeStats(away, awayScore, homeScore, awayScore > homeScore);
        const publicHomeRef = tournamentRef.collection('public_teams').doc(homeId);
        const publicAwayRef = tournamentRef.collection('public_teams').doc(awayId);
        const publicHome = await transaction.get(publicHomeRef);
        const publicAway = await transaction.get(publicAwayRef);

        const publicFields = (registration, registrationId, stats) => ({
          registrationId,
          teamName: String(registration.teamName || ''),
          clubName: String(registration.clubName || ''),
          clubs: Array.isArray(registration.clubs) ? registration.clubs : [],
          category: registration.category || null,
          uniformColor: registration.uniformColor || null,
          playerCount: Array.isArray(registration.players) ? registration.players.length : 0,
          players: (Array.isArray(registration.players) ? registration.players : []).map((player) => ({
            ...(player.name != null ? { name: player.name } : {}),
            ...(player.number != null ? { number: player.number } : {}),
            ...(player.position != null ? { position: player.position } : {}),
            ...(player.gender != null ? { gender: player.gender } : {}),
            ...(player.club != null ? { club: player.club } : {}),
          })),
          status: 'approved',
          ...stats,
          updatedAt: FieldValue.serverTimestamp(),
        });

        transaction.update(homeRef, homeStats);
        transaction.update(awayRef, awayStats);
        transaction.set(publicHomeRef, publicFields(home, homeId, homeStats), { merge: true });
        transaction.set(publicAwayRef, publicFields(away, awayId, awayStats), { merge: true });
        if (!publicHome.exists || !publicAway.exists) {
          logger.info('Created missing public team summaries while finalizing match', {
            tournamentId: event.params.tournamentId,
            matchId: event.params.matchId,
          });
        }
      } else {
        logger.warn('Standings skipped because approved team registrations were not found', {
          tournamentId: event.params.tournamentId,
          matchId: event.params.matchId,
        });
      }

      if (tournament.exists) {
        transaction.update(tournamentRef, {
          status: 'active',
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      transaction.update(matchRef, {
        standingsAppliedAt: FieldValue.serverTimestamp(),
        standingsUpdateStatus: homeSnapshot?.exists && awaySnapshot?.exists
          ? 'updated'
          : 'skipped',
      });
    });
  },
);
