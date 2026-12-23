import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

export type WeatherCondition =
  | 'sunny'
  | 'cloudy'
  | 'rainy'
  | 'stormy'
  | 'clear_night'
  | 'clear_midnight'
  | 'rainy_midnight';

export type WeatherTimePeriod = 'morning' | 'afternoon' | 'evening' | 'midnight';

export interface WeatherUpdatePayload {
  location: string;
  lat: number;
  lng: number;
  temperatureC: number;
  feelsLikeC: number;
  humidityPct: number;
  windKmh: number;
  precipitationMm: number;
  weatherCode: number;
  condition: WeatherCondition;
  timePeriod: WeatherTimePeriod;
  isDay: boolean;
  isRaining: boolean;
  isMidnight: boolean;
  headline: string;
  advisoryMessage: string;
  riderTip: string;
  passengerTip: string;
  alertKey: string;
  source: 'open-meteo' | 'fallback';
  updatedAt: string;
}

const TAGOLOAN_LAT = 8.5394;
const TAGOLOAN_LNG = 124.7538;

export function getManilaDateParts(now = new Date()): {
  dateKey: string;
  hour: number;
} {
  // Asia/Manila is UTC+8 year-round (no DST)
  const manilaMs = now.getTime() + 8 * 60 * 60 * 1000;
  const d = new Date(manilaMs);
  const yyyy = d.getUTCFullYear();
  const mm = String(d.getUTCMonth() + 1).padStart(2, '0');
  const dd = String(d.getUTCDate()).padStart(2, '0');
  return {
    dateKey: `${yyyy}-${mm}-${dd}`,
    hour: d.getUTCHours(),
  };
}

export function resolveTimePeriod(manilaHour: number): WeatherTimePeriod {
  if (manilaHour >= 22 || manilaHour < 5) return 'midnight';
  if (manilaHour >= 5 && manilaHour < 12) return 'morning';
  if (manilaHour >= 12 && manilaHour < 18) return 'afternoon';
  return 'evening';
}

/**
 * Classifies live Tagoloan weather telemetry into rider- and passenger-ready advisories
 * covering Sunny, Cloudy, Raining, Thunderstorm, Calm Evening, Clear Midnight, and Rainy Midnight.
 */
export function classifyTagoloanWeather(input: {
  temperatureC: number;
  feelsLikeC: number;
  humidityPct: number;
  windKmh: number;
  precipitationMm: number;
  weatherCode: number;
  isDay: boolean;
  now?: Date;
  source: 'open-meteo' | 'fallback';
}): WeatherUpdatePayload {
  const now = input.now ?? new Date();
  const { dateKey, hour } = getManilaDateParts(now);
  const timePeriod = resolveTimePeriod(hour);
  const isMidnight = timePeriod === 'midnight';
  const isStorm = input.weatherCode >= 95;
  const isRaining =
    isStorm ||
    (input.weatherCode >= 51 && input.weatherCode <= 86) ||
    input.precipitationMm > 0.1;

  let condition: WeatherCondition;
  let headline: string;
  let advisoryMessage: string;
  let riderTip: string;
  let passengerTip: string;

  if (isRaining && isMidnight) {
    condition = 'rainy_midnight';
    headline = isStorm
      ? 'Stormy Midnight in Tagoloan'
      : 'Rainy Midnight in Tagoloan';
    advisoryMessage =
      'It is raining this midnight in Tagoloan. Roads are wet and visibility is low — please stay dry and take extra care!';
    riderTip =
      'Wear high-visibility rain gear, keep headlights on, and reduce speed along wet National Highway curves.';
    passengerTip =
      'Stay dry indoors! Expect slightly longer rider arrival times or use Pa-Sugo Buy & Deliver for midnight food & essentials.';
  } else if (isRaining) {
    condition = isStorm ? 'stormy' : 'rainy';
    headline = isStorm
      ? 'Thunderstorm Alert in Tagoloan'
      : 'It is Raining in Tagoloan';
    advisoryMessage = isStorm
      ? 'Heavy rain and thunder detected in Tagoloan. Wait under safe shelter if lightning is nearby.'
      : 'Rain showers are active across Tagoloan. Slippery roads ahead — ride carefully and stay dry!';
    riderTip =
      'Put on waterproof gear, protect Pa-Sugo bags with rain covers, and keep safe braking distance.';
    passengerTip =
      'It is raining outside! Book an enclosed Sedan or order via Pa-Sugo so a rider can shop and deliver to your door.';
  } else if (isMidnight) {
    condition = 'clear_midnight';
    headline = 'Clear Midnight Skies in Tagoloan';
    advisoryMessage =
      'Calm, dry midnight weather in Tagoloan right now. Late-night roads are clear — stay alert and travel safely!';
    riderTip =
      'Keep headlights on high clarity, stay alert at intersections, and keep live GPS sharing active.';
    passengerTip =
      'Clear midnight weather for safe late-night rides or midnight cravings via Pa-Sugo. Share your live trip status with family.';
  } else if (input.isDay && input.weatherCode <= 2) {
    condition = 'sunny';
    headline =
      timePeriod === 'morning'
        ? 'Sunny Morning in Tagoloan'
        : 'Sunny & Bright in Tagoloan';
    advisoryMessage =
      timePeriod === 'morning'
        ? 'Bright sunny morning in Tagoloan! Clear skies and smooth roads for your morning commute and errands.'
        : 'It is sunny and warm in Tagoloan right now! Great dry road conditions — stay hydrated under the sun.';
    riderTip =
      'Clear sunny roads! Wear sun sleeves/visor and stay hydrated between Tagoloan trips.';
    passengerTip =
      'Sunny skies in Tagoloan! Fast Express Motorcycle rides and quick Pa-Sugo deliveries are ready nearby.';
  } else if (!input.isDay || timePeriod === 'evening') {
    condition = 'clear_night';
    headline = 'Calm Evening in Tagoloan';
    advisoryMessage =
      'Pleasant dry evening weather in Tagoloan. Ideal conditions for evening commutes and Pa-Sugo dinner deliveries.';
    riderTip =
      'Turn on evening running lights and watch for pedestrian crossings around Poblacion and Sta. Cruz.';
    passengerTip =
      'Smooth evening conditions in Tagoloan — book your ride home or schedule a Pa-Sugo dinner delivery.';
  } else {
    condition = 'cloudy';
    headline = 'Cloudy & Mild in Tagoloan';
    advisoryMessage =
      'Overcast skies over Tagoloan with cooler temperatures. Carry a light umbrella just in case of passing showers.';
    riderTip =
      'Comfortable cloudy riding weather — keep rain gear handy in case clouds turn into rain.';
    passengerTip =
      'Cool cloudy weather in Tagoloan — great time to book a motorcycle ride or send a Pa-Sugo errand.';
  }

  const tempRounded = Math.round(input.temperatureC * 10) / 10;
  const feelsRounded = Math.round(input.feelsLikeC * 10) / 10;
  const windRounded = Math.round(input.windKmh * 10) / 10;
  const precipRounded = Math.round(input.precipitationMm * 10) / 10;

  return {
    location: 'Tagoloan, Misamis Oriental',
    lat: TAGOLOAN_LAT,
    lng: TAGOLOAN_LNG,
    temperatureC: tempRounded,
    feelsLikeC: feelsRounded,
    humidityPct: Math.round(input.humidityPct),
    windKmh: windRounded,
    precipitationMm: precipRounded,
    weatherCode: input.weatherCode,
    condition,
    timePeriod,
    isDay: input.isDay,
    isRaining,
    isMidnight,
    headline,
    advisoryMessage,
    riderTip,
    passengerTip,
    alertKey: `${dateKey}_${timePeriod}_${condition}`,
    source: input.source,
    updatedAt: now.toISOString(),
  };
}

export class WeatherService {
  private cached: WeatherUpdatePayload | null = null;
  private cachedAtMs = 0;
  private lastBroadcastAlertKey = '';
  private readonly cacheTtlMs = 3 * 60 * 1000;

  constructor(
    private store?: RiderStore,
    private hub?: RealtimeHub,
  ) {}

  async getCurrentWeather(forceRefresh = false): Promise<WeatherUpdatePayload> {
    const nowMs = Date.now();
    if (
      !forceRefresh &&
      this.cached &&
      nowMs - this.cachedAtMs < this.cacheTtlMs
    ) {
      return this.cached;
    }

    let payload: WeatherUpdatePayload;
    try {
      const url =
        `https://api.open-meteo.com/v1/forecast?latitude=${TAGOLOAN_LAT}&longitude=${TAGOLOAN_LNG}` +
        `&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,rain,weather_code,wind_speed_10m` +
        `&timezone=Asia%2FManila`;
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 5000);
      const res = await fetch(url, { signal: controller.signal });
      clearTimeout(timeout);
      if (!res.ok) {
        throw new Error(`Open-Meteo HTTP ${res.status}`);
      }
      const data = (await res.json()) as {
        current?: {
          temperature_2m?: number;
          relative_humidity_2m?: number;
          apparent_temperature?: number;
          is_day?: number;
          precipitation?: number;
          rain?: number;
          weather_code?: number;
          wind_speed_10m?: number;
        };
      };
      const cur = data.current ?? {};
      const temp = Number(cur.temperature_2m ?? 28.5);
      const feels = Number(cur.apparent_temperature ?? temp + 2.2);
      const hum = Number(cur.relative_humidity_2m ?? 76);
      const wind = Number(cur.wind_speed_10m ?? 9.0);
      const precip = Math.max(Number(cur.precipitation ?? 0), Number(cur.rain ?? 0));
      const code = Number(cur.weather_code ?? 1);
      const isDay = Number(cur.is_day ?? 1) === 1;

      payload = classifyTagoloanWeather({
        temperatureC: temp,
        feelsLikeC: feels,
        humidityPct: hum,
        windKmh: wind,
        precipitationMm: precip,
        weatherCode: code,
        isDay,
        source: 'open-meteo',
      });
    } catch {
      // Offline / network-restricted graceful Tagoloan baseline
      const { hour } = getManilaDateParts();
      const isDay = hour >= 6 && hour < 18;
      const baselineTemp = isDay ? 30.2 : hour >= 22 || hour < 5 ? 25.4 : 27.1;
      payload = classifyTagoloanWeather({
        temperatureC: baselineTemp,
        feelsLikeC: baselineTemp + 2.0,
        humidityPct: isDay ? 72 : 84,
        windKmh: 8.4,
        precipitationMm: 0,
        weatherCode: isDay ? 1 : 0,
        isDay,
        source: 'fallback',
      });
    }

    this.cached = payload;
    this.cachedAtMs = nowMs;

    // Broadcast live weather updates & store deduplicated notifications on condition/time shift
    if (this.hub) {
      this.hub.broadcastAll('weather:updated', payload);
    }
    if (
      this.store &&
      payload.alertKey !== this.lastBroadcastAlertKey
    ) {
      this.lastBroadcastAlertKey = payload.alertKey;
      const state = this.store.getState();
      const dedupKey = `weather_alert_${payload.alertKey}`;
      if (!state.notificationDedupKeys.includes(dedupKey)) {
        state.notificationDedupKeys.push(dedupKey);
        if (state.notificationDedupKeys.length > 3000) {
          state.notificationDedupKeys.splice(
            0,
            state.notificationDedupKeys.length - 3000,
          );
        }
        const activeMobileUsers = state.users.filter(
          (u) =>
            u.status === 'active' &&
            (u.role === 'passenger' || u.role === 'rider'),
        );
        for (const u of activeMobileUsers) {
          this.store.addNotification({
            userId: u.id,
            title: `${payload.headline} (${payload.temperatureC.toFixed(0)}°C)`,
            message:
              u.role === 'rider' ? payload.riderTip : payload.passengerTip,
            kind: 'system',
          });
        }
      }
    }

    return payload;
  }
}
