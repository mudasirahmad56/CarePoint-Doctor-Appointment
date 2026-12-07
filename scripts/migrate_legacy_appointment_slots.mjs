import { applicationDefault, deleteApp, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export async function removeLegacySlotPatientIds(db, { apply = false } = {}) {
  const legacySlots = await db
    .collection('appointment_slots')
    .where('patientId', '!=', null)
    .get();

  if (apply) {
    for (let offset = 0; offset < legacySlots.docs.length; offset += 450) {
      const batch = db.batch();
      for (const slot of legacySlots.docs.slice(offset, offset + 450)) {
        batch.update(slot.ref, { patientId: FieldValue.delete() });
      }
      await batch.commit();
    }
  }

  return legacySlots.size;
}

async function runCli() {
  const projectArg = process.argv.find((arg) => arg.startsWith('--project='));
  const projectId = projectArg?.slice('--project='.length);
  const apply = process.argv.includes('--apply');
  const confirmationArg = process.argv.find((arg) =>
    arg.startsWith('--confirm-project='),
  );
  const confirmedProjectId = confirmationArg?.slice('--confirm-project='.length);

  if (!projectId) {
    throw new Error(
      'Specify the project explicitly with --project=<project-id>.',
    );
  }
  if (apply && confirmedProjectId !== projectId) {
    throw new Error(
      'Writes require --apply and --confirm-project=<same-project-id>.',
    );
  }

  const isEmulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
  const app = initializeApp(
    {
      projectId,
      ...(isEmulator ? {} : { credential: applicationDefault() }),
    },
    `legacy-slot-migration-${Date.now()}`,
  );

  try {
    const matched = await removeLegacySlotPatientIds(getFirestore(app), {
      apply,
    });
    console.log(
      `${apply ? 'Removed patientId from' : 'Found'} ${matched} legacy appointment slot(s).`,
    );
    if (!apply) {
      console.log('Dry run only; no documents were changed.');
    }
  } finally {
    await deleteApp(app);
  }
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(resolve(process.argv[1])).href
) {
  runCli().catch((error) => {
    console.error(error);
    process.exitCode = 1;
  });
}
