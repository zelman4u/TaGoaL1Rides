import { motion } from 'motion/react';
import { APP_EASE } from '../lib/motionPresets';

interface MotorcycleSplashLoaderProps {
  title?: string;
  subtitle?: string;
}

export function MotorcycleSplashLoader({
  title = 'Tagoloan Ride',
  subtitle = 'Starting your mobile ride experience...',
}: MotorcycleSplashLoaderProps) {
  return (
    <motion.div
      data-testid="motorcycle-loader"
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.28, ease: APP_EASE }}
      className="fixed inset-0 z-50 bg-[#F5F6FA] dark:bg-slate-950 flex flex-col items-center justify-center p-6 select-none"
    >
      <div className="w-full max-w-xs flex flex-col items-center text-center">
        {/* Animated Motorcycle & Highway Stage */}
        <div className="relative w-64 h-40 rounded-3xl bg-white dark:bg-slate-900 border border-slate-200/80 dark:border-slate-800 shadow-[0_20px_50px_-18px_rgba(11,26,91,0.18)] flex items-center justify-center overflow-hidden mb-6">
          {/* Subtle sky radial glow */}
          <div
            aria-hidden="true"
            className="absolute inset-x-0 top-0 h-24 bg-gradient-to-b from-[#EFF4FF] via-[#EFF4FF]/40 to-transparent dark:from-[#0F2CD8]/20 dark:via-transparent"
          />

          <svg
            viewBox="0 0 240 130"
            className="relative w-60 h-32 overflow-visible"
            role="img"
            aria-label="Animated Tagoloan Ride motorcycle"
          >
            <defs>
              <linearGradient id="motoBodyGrad" x1="0%" y1="0%" x2="100%" y2="100%">
                <stop offset="0%" stopColor="#1D4ED8" />
                <stop offset="55%" stopColor="#0F2CD8" />
                <stop offset="100%" stopColor="#0B1A5B" />
              </linearGradient>
              <linearGradient id="headlightCone" x1="0%" y1="50%" x2="100%" y2="50%">
                <stop offset="0%" stopColor="#FBBF24" stopOpacity="0.48" />
                <stop offset="100%" stopColor="#FBBF24" stopOpacity="0" />
              </linearGradient>
            </defs>

            {/* Speed / Wind Streaks */}
            <g className="moto-wind-streak-1">
              <line
                x1="28"
                y1="38"
                x2="62"
                y2="38"
                stroke="#93C5FD"
                strokeWidth="2.4"
                strokeLinecap="round"
              />
              <line
                x1="14"
                y1="52"
                x2="42"
                y2="52"
                stroke="#BFDBFE"
                strokeWidth="2"
                strokeLinecap="round"
              />
            </g>
            <g className="moto-wind-streak-2">
              <line
                x1="44"
                y1="66"
                x2="74"
                y2="66"
                stroke="#93C5FD"
                strokeWidth="2"
                strokeLinecap="round"
              />
              <line
                x1="176"
                y1="34"
                x2="204"
                y2="34"
                stroke="#CBD5E1"
                strokeWidth="1.8"
                strokeLinecap="round"
              />
            </g>

            {/* Scrolling Road & Highway Dashes */}
            <line
              x1="12"
              y1="106"
              x2="228"
              y2="106"
              stroke="#CBD5E1"
              strokeWidth="3"
              strokeLinecap="round"
              className="dark:stroke-slate-700"
            />
            <line
              x1="12"
              y1="114"
              x2="228"
              y2="114"
              stroke="#0F2CD8"
              strokeOpacity="0.35"
              strokeWidth="2.5"
              strokeDasharray="12 12"
              strokeLinecap="round"
              className="moto-road-scroll"
            />

            {/* Animated Motorcycle + Rider */}
            <g className="moto-chassis-bounce">
              {/* Headlight Beam */}
              <polygon points="175,65 232,53 232,79" fill="url(#headlightCone)" />

              {/* Rear Wheel */}
              <g className="moto-wheel-spin">
                <circle
                  cx="76"
                  cy="90"
                  r="15"
                  fill="#0F172A"
                  stroke="#334155"
                  strokeWidth="2.5"
                />
                <circle cx="76" cy="90" r="9.5" fill="none" stroke="#94A3B8" strokeWidth="1.6" />
                <line x1="76" y1="80" x2="76" y2="100" stroke="#CBD5E1" strokeWidth="1.5" />
                <line x1="66" y1="90" x2="86" y2="90" stroke="#CBD5E1" strokeWidth="1.5" />
                <circle cx="76" cy="90" r="3" fill="#0F2CD8" />
              </g>

              {/* Front Wheel */}
              <g className="moto-wheel-spin">
                <circle
                  cx="166"
                  cy="90"
                  r="15"
                  fill="#0F172A"
                  stroke="#334155"
                  strokeWidth="2.5"
                />
                <circle cx="166" cy="90" r="9.5" fill="none" stroke="#94A3B8" strokeWidth="1.6" />
                <line x1="166" y1="80" x2="166" y2="100" stroke="#CBD5E1" strokeWidth="1.5" />
                <line x1="156" y1="90" x2="176" y2="90" stroke="#CBD5E1" strokeWidth="1.5" />
                <circle cx="166" cy="90" r="3" fill="#0F2CD8" />
              </g>

              {/* Exhaust Pipe */}
              <path
                d="M54 84 L96 86 L102 80 L58 78 Z"
                fill="#64748B"
                stroke="#475569"
                strokeWidth="1"
              />

              {/* Front Fork */}
              <line
                x1="146"
                y1="52"
                x2="166"
                y2="90"
                stroke="#94A3B8"
                strokeWidth="4.5"
                strokeLinecap="round"
              />

              {/* Swingarm */}
              <line
                x1="76"
                y1="90"
                x2="112"
                y2="82"
                stroke="#64748B"
                strokeWidth="4.5"
                strokeLinecap="round"
              />

              {/* Motorcycle Body & Fuel Tank */}
              <path
                d="M64 70 Q84 62 110 64 L132 54 Q150 51 164 62 L156 76 L124 84 L96 82 L68 76 Z"
                fill="url(#motoBodyGrad)"
              />

              {/* Engine Block Detail */}
              <rect x="104" y="72" width="20" height="12" rx="3" fill="#334155" />
              <circle cx="114" cy="78" r="3.5" fill="#94A3B8" />

              {/* Windshield & Headlight */}
              <path
                d="M145 53 L156 41 L161 44 L152 56 Z"
                fill="#38BDF8"
                fillOpacity="0.65"
              />
              <circle cx="166" cy="65" r="4.5" fill="#FDE047" stroke="#F59E0B" strokeWidth="1.2" />

              {/* Seat */}
              <path d="M80 65 Q96 68 112 63 L106 59 L76 61 Z" fill="#0F172A" />

              {/* Rider Torso, Jacket, Leg & Helmet */}
              <path
                d="M95 62 L106 42 Q111 36 119 40 L132 50 L144 52"
                fill="none"
                stroke="#0B1A5B"
                strokeWidth="8"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
              <path
                d="M104 62 L117 72 L114 84"
                fill="none"
                stroke="#1E293B"
                strokeWidth="7"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
              {/* Rider Helmet */}
              <circle cx="116" cy="31" r="10.5" fill="#0F2CD8" stroke="#FFFFFF" strokeWidth="1.5" />
              {/* Visor */}
              <path d="M117 26 L126 28 L125 34 L116 33 Z" fill="#38BDF8" />
            </g>
          </svg>
        </div>

        {/* Brand Wordmark & Smooth Progress Bar */}
        <motion.div
          initial={{ opacity: 0, y: 8 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.3, delay: 0.05, ease: APP_EASE }}
          className="space-y-2 w-full"
        >
          <p className="font-display text-2xl font-extrabold tracking-tight text-[#0B1A5B] dark:text-white">
            {title}
          </p>
          <p className="text-xs font-medium text-slate-500 dark:text-slate-400">{subtitle}</p>
          <div className="mx-auto mt-3 w-44 h-1.5 rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
            <div className="h-full w-1/2 rounded-full bg-[#0F2CD8] moto-progress-bar" />
          </div>
        </motion.div>
      </div>
    </motion.div>
  );
}
