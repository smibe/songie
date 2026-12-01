const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");

const { applyRatingChange, normalizeRating } = require("./rating_math");

initializeApp();

const db = getFirestore();

exports.updateSongRatingStats = onDocumentWritten(
  "members/{memberUid}/songPreferences/{songId}",
  async (event) => {
    const { memberUid, songId } = event.params;
    const preferenceRef = db.doc(
      `members/${memberUid}/songPreferences/${songId}`,
    );
    const songRef = db.doc(`songs/${songId}`);
    const contributionRef = songRef
      .collection("_ratingContributions")
      .doc(memberUid);

    // Re-read the current preference inside the transaction rather than
    // applying the event payload. This makes retries and out-of-order events
    // idempotent: the private preference is reconciled with its last
    // server-recorded contribution.
    await db.runTransaction(async (transaction) => {
      const [preferenceSnapshot, contributionSnapshot, songSnapshot] =
        await Promise.all([
          transaction.get(preferenceRef),
          transaction.get(contributionRef),
          transaction.get(songRef),
        ]);

      if (!songSnapshot.exists) {
        if (contributionSnapshot.exists) {
          transaction.delete(contributionRef);
        }
        return;
      }

      const nextRating = preferenceSnapshot.exists
        ? normalizeRating(preferenceSnapshot.get("rating"))
        : null;
      const songCreatedAt = songSnapshot.get("createdAt");
      const contributionCreatedAt = contributionSnapshot.exists
        ? contributionSnapshot.get("songCreatedAt")
        : null;
      const contributionMatchesSong =
        contributionCreatedAt?.isEqual?.(songCreatedAt) === true;
      const previousRating = contributionMatchesSong
        ? normalizeRating(contributionSnapshot.get("rating"))
        : null;

      const nextStats = applyRatingChange({
        ratingCount: songSnapshot.get("ratingCount"),
        ratingSum: songSnapshot.get("ratingSum"),
        previousRating,
        nextRating,
      });

      if (!nextStats.changed) {
        if (
          contributionSnapshot.exists &&
          (nextRating === null || !contributionMatchesSong)
        ) {
          transaction.delete(contributionRef);
        }
        return;
      }

      transaction.update(songRef, {
        ratingCount: nextStats.ratingCount,
        ratingSum: nextStats.ratingSum,
      });

      if (nextRating === null) {
        if (contributionSnapshot.exists) {
          transaction.delete(contributionRef);
        }
      } else {
        transaction.set(contributionRef, {
          rating: nextRating,
          songCreatedAt,
        });
      }
    });
  },
);
