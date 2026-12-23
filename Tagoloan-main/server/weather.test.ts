import assert from 'node:assert/strict';
import test from 'node:test';
import { classifyTagoloanWeather } from './weather';

test('Tagoloan weather classifier produces sunny, rainy, clear midnight, and rainy midnight advisories', () => {
  // 1. Sunny Afternoon (14:00 Manila = 06:00 UTC)
  const sunny = classifyTagoloanWeather({
    temperatureC: 31.5,
    feelsLikeC: 34.2,
    humidityPct: 68,
    windKmh: 10.2,
    precipitationMm: 0,
    weatherCode: 0,
    isDay: true,
    now: new Date('2026-12-08T06:00:00Z'),
    source: 'open-meteo',
  });
  assert.equal(sunny.condition, 'sunny');
  assert.equal(sunny.timePeriod, 'afternoon');
  assert.equal(sunny.isRaining, false);
  assert.equal(sunny.isMidnight, false);
  assert.match(sunny.headline, /Sunny/i);
  assert.match(sunny.advisoryMessage, /sunny/i);

  // 2. Rainy Daytime (15:00 Manila = 07:00 UTC)
  const rainy = classifyTagoloanWeather({
    temperatureC: 26.8,
    feelsLikeC: 29.0,
    humidityPct: 91,
    windKmh: 14.5,
    precipitationMm: 3.4,
    weatherCode: 63,
    isDay: true,
    now: new Date('2026-12-08T07:00:00Z'),
    source: 'open-meteo',
  });
  assert.equal(rainy.condition, 'rainy');
  assert.equal(rainy.isRaining, true);
  assert.equal(rainy.isMidnight, false);
  assert.match(rainy.headline, /Raining/i);
  assert.match(rainy.passengerTip, /Pa-Sugo/i);

  // 3. Rainy Midnight (00:30 Manila = 16:30 UTC)
  const rainyMidnight = classifyTagoloanWeather({
    temperatureC: 24.2,
    feelsLikeC: 26.1,
    humidityPct: 95,
    windKmh: 12.0,
    precipitationMm: 2.1,
    weatherCode: 61,
    isDay: false,
    now: new Date('2026-12-08T16:30:00Z'),
    source: 'open-meteo',
  });
  assert.equal(rainyMidnight.condition, 'rainy_midnight');
  assert.equal(rainyMidnight.timePeriod, 'midnight');
  assert.equal(rainyMidnight.isRaining, true);
  assert.equal(rainyMidnight.isMidnight, true);
  assert.match(rainyMidnight.headline, /Rainy Midnight/i);
  assert.match(rainyMidnight.advisoryMessage, /midnight/i);

  // 4. Clear Midnight (01:00 Manila = 17:00 UTC)
  const clearMidnight = classifyTagoloanWeather({
    temperatureC: 25.1,
    feelsLikeC: 26.8,
    humidityPct: 82,
    windKmh: 6.0,
    precipitationMm: 0,
    weatherCode: 0,
    isDay: false,
    now: new Date('2026-12-08T17:00:00Z'),
    source: 'open-meteo',
  });
  assert.equal(clearMidnight.condition, 'clear_midnight');
  assert.equal(clearMidnight.isMidnight, true);
  assert.equal(clearMidnight.isRaining, false);
  assert.match(clearMidnight.headline, /Clear Midnight/i);
});
