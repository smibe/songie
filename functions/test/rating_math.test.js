const assert = require("node:assert/strict");
const test = require("node:test");

const { applyRatingChange, normalizeRating } = require("../rating_math");

test("normalizeRating accepts only whole stars from one to five", () => {
  assert.equal(normalizeRating(1), 1);
  assert.equal(normalizeRating(5), 5);
  assert.equal(normalizeRating(0), null);
  assert.equal(normalizeRating(6), null);
  assert.equal(normalizeRating(3.5), null);
  assert.equal(normalizeRating("5"), null);
});

test("adds the first rating", () => {
  assert.deepEqual(
    applyRatingChange({
      ratingCount: 0,
      ratingSum: 0,
      previousRating: null,
      nextRating: 4,
    }),
    { changed: true, ratingCount: 1, ratingSum: 4 },
  );
});

test("changes one user's existing rating without changing the count", () => {
  assert.deepEqual(
    applyRatingChange({
      ratingCount: 3,
      ratingSum: 12,
      previousRating: 5,
      nextRating: 2,
    }),
    { changed: true, ratingCount: 3, ratingSum: 9 },
  );
});

test("removes a rating when the user clears it", () => {
  assert.deepEqual(
    applyRatingChange({
      ratingCount: 2,
      ratingSum: 7,
      previousRating: 4,
      nextRating: null,
    }),
    { changed: true, ratingCount: 1, ratingSum: 3 },
  );
});

test("ignores duplicate or preference-only events", () => {
  assert.deepEqual(
    applyRatingChange({
      ratingCount: 2,
      ratingSum: 8,
      previousRating: 4,
      nextRating: 4,
    }),
    { changed: false, ratingCount: 2, ratingSum: 8 },
  );
});
