import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buildRouteTrailPoints,
  computeHeadingDegrees,
  computeLatLngHeadingDegrees,
  evaluateLatLngPathPose,
  evaluateRouteBezierPose,
  projectTagoloanLatLngToPercent,
} from './mapTracker';

const p1 = { mapX: 20, mapY: 70 };
const p2 = { mapX: 80, mapY: 20 };

test('evaluateRouteBezierPose starts at pickup and ends at destination', () => {
  const start = evaluateRouteBezierPose(p1, p2, 0);
  assert.equal(Math.round(start.x), 20);
  assert.equal(Math.round(start.y), 70);

  const end = evaluateRouteBezierPose(p1, p2, 1);
  assert.equal(Math.round(end.x), 80);
  assert.equal(Math.round(end.y), 20);
});

test('evaluateRouteBezierPose clamps out-of-range progress and computes finite heading', () => {
  const clampedLow = evaluateRouteBezierPose(p1, p2, -0.5);
  assert.equal(clampedLow.x, p1.mapX);
  assert.equal(clampedLow.y, p1.mapY);

  const mid = evaluateRouteBezierPose(p1, p2, 0.5);
  assert.ok(mid.x > p1.mapX && mid.x < p2.mapX);
  assert.ok(Number.isFinite(mid.angleDeg));
});

test('buildRouteTrailPoints returns valid SVG polyline point pairs', () => {
  const trail = buildRouteTrailPoints(p1, p2, 0.5, 10);
  const points = trail.split(' ');
  assert.ok(points.length >= 2);
  assert.ok(points[0].includes(','));
});

test('computeHeadingDegrees computes cardinal directions and preserves fallback when stationary', () => {
  assert.equal(computeHeadingDegrees({ mapX: 50, mapY: 50 }, { mapX: 50, mapY: 30 }), 0);
  assert.equal(computeHeadingDegrees({ mapX: 50, mapY: 50 }, { mapX: 70, mapY: 50 }), 90);
  assert.equal(computeHeadingDegrees({ mapX: 50, mapY: 50 }, { mapX: 50, mapY: 50 }, 42), 42);
});

test('projectTagoloanLatLngToPercent projects Tagoloan Municipal Hall cleanly inside canvas', () => {
  const pt = projectTagoloanLatLngToPercent(8.5394, 124.7538);
  assert.ok(pt.mapX > 10 && pt.mapX < 40);
  assert.ok(pt.mapY > 30 && pt.mapY < 60);
});

test('computeLatLngHeadingDegrees and evaluateLatLngPathPose compute valid bearings along Tagoloan path', () => {
  const headingNorth = computeLatLngHeadingDegrees(
    { lat: 8.53, lng: 124.75 },
    { lat: 8.54, lng: 124.75 },
  );
  assert.equal(Math.round(headingNorth), 0);

  const headingEast = computeLatLngHeadingDegrees(
    { lat: 8.53, lng: 124.75 },
    { lat: 8.53, lng: 124.76 },
  );
  assert.equal(Math.round(headingEast), 90);

  const pose = evaluateLatLngPathPose(
    [
      { lat: 8.5394, lng: 124.7538 },
      { lat: 8.5504, lng: 124.7659 },
    ],
    0.5,
  );
  assert.ok(pose !== null);
  assert.ok(pose.lat > 8.54 && pose.lat < 8.55);
  assert.ok(Number.isFinite(pose.angleDeg));
});

