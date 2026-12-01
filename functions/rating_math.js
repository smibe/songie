function normalizeRating(value) {
  return Number.isInteger(value) && value >= 1 && value <= 5 ? value : null;
}

function applyRatingChange({
  ratingCount,
  ratingSum,
  previousRating,
  nextRating,
}) {
  const count = Number.isInteger(ratingCount) && ratingCount >= 0
    ? ratingCount
    : 0;
  const sum = Number.isInteger(ratingSum) && ratingSum >= 0
    ? ratingSum
    : 0;
  const previous = normalizeRating(previousRating);
  const next = normalizeRating(nextRating);

  if (previous === next) {
    return { changed: false, ratingCount: count, ratingSum: sum };
  }

  return {
    changed: true,
    ratingCount: Math.max(
      0,
      count + Number(next !== null) - Number(previous !== null),
    ),
    ratingSum: Math.max(0, sum + (next ?? 0) - (previous ?? 0)),
  };
}

module.exports = { applyRatingChange, normalizeRating };
