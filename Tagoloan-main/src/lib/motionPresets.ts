import type { Transition, Variants } from 'motion/react';

export const APP_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

export const FAST_TRANSITION: Transition = {
  duration: 0.24,
  ease: APP_EASE,
};

export const SPRING_PILL: Transition = {
  type: 'spring',
  stiffness: 420,
  damping: 32,
  mass: 0.85,
};

export const tabContentVariants: Variants = {
  initial: { opacity: 0, y: 10 },
  animate: {
    opacity: 1,
    y: 0,
    transition: { duration: 0.26, ease: APP_EASE },
  },
  exit: {
    opacity: 0,
    y: -8,
    transition: { duration: 0.16, ease: APP_EASE },
  },
};

export const authViewVariants: Variants = {
  initial: { opacity: 0, x: 14 },
  animate: {
    opacity: 1,
    x: 0,
    transition: { duration: 0.24, ease: APP_EASE },
  },
  exit: {
    opacity: 0,
    x: -14,
    transition: { duration: 0.16, ease: APP_EASE },
  },
};

export const modalBackdropVariants: Variants = {
  initial: { opacity: 0 },
  animate: { opacity: 1, transition: { duration: 0.2, ease: APP_EASE } },
  exit: { opacity: 0, transition: { duration: 0.16, ease: APP_EASE } },
};

export const modalSheetVariants: Variants = {
  initial: { opacity: 0, y: 20, scale: 0.98 },
  animate: {
    opacity: 1,
    y: 0,
    scale: 1,
    transition: { duration: 0.26, ease: APP_EASE },
  },
  exit: {
    opacity: 0,
    y: 16,
    scale: 0.98,
    transition: { duration: 0.18, ease: APP_EASE },
  },
};
